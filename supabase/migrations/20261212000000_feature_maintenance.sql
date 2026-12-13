-- Per-feature maintenance (message + optional end time).
-- Idempotent. Does not edit older migrations.
-- Keys live inside app_settings.data (jsonb), same as maintenanceMode / withdrawOpen.

-- Helper: read a boolean feature-maint flag (true = under maintenance).
create or replace function public.feature_maint_on(p_key text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
  v_on boolean;
  v_end text;
  v_end_ts timestamptz;
begin
  select coalesce(data, '{}'::jsonb) into v from public.app_settings where id = 'global';
  v := coalesce(v, '{}'::jsonb);
  -- Prefer nested object: featureMaint.<key>.on
  v_on := coalesce((v #>> array['featureMaint', p_key, 'on']) = 'true', false);
  if not v_on then
    -- Flat fallback: fm_<key>_on
    v_on := coalesce((v ->> ('fm_' || p_key || '_on')) = 'true', false);
  end if;
  if not v_on then
    return false;
  end if;
  -- Optional end time: if past, treat as off
  v_end := coalesce(v #>> array['featureMaint', p_key, 'endAt'], v ->> ('fm_' || p_key || '_endAt'), '');
  if v_end is not null and length(btrim(v_end)) > 0 then
    begin
      v_end_ts := v_end::timestamptz;
      if v_end_ts is not null and clock_timestamp() >= v_end_ts then
        return false;
      end if;
    exception when others then
      null;
    end;
  end if;
  return true;
end;
$$;

revoke all on function public.feature_maint_on(text) from public, anon;
grant execute on function public.feature_maint_on(text) to authenticated, anon;

-- Message helper for client / raise exception text
create or replace function public.feature_maint_message(p_key text)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
  msg text;
  v_end text;
begin
  select coalesce(data, '{}'::jsonb) into v from public.app_settings where id = 'global';
  v := coalesce(v, '{}'::jsonb);
  msg := coalesce(nullif(v #>> array['featureMaint', p_key, 'message'], ''), nullif(v ->> ('fm_' || p_key || '_message'), ''), '');
  v_end := coalesce(nullif(v #>> array['featureMaint', p_key, 'endAt'], ''), nullif(v ->> ('fm_' || p_key || '_endAt'), ''), '');
  if msg = '' then
    msg := 'Fitur sedang dalam perbaikan.';
  end if;
  if v_end <> '' then
    msg := msg || ' Estimasi selesai: ' || v_end;
  end if;
  return msg;
end;
$$;

revoke all on function public.feature_maint_message(text) from public, anon;
grant execute on function public.feature_maint_message(text) to authenticated, anon;

-- Enforce on request_withdrawal (penarikan)
create or replace function public.request_withdrawal(
  p_method text, p_destination text, p_amount bigint, p_date_label text default '', p_account_name text default '')
returns text language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_id text := 'wd_' || (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_bank boolean := p_method in ('SeaBank');
  v_dest text := regexp_replace(coalesce(p_destination, ''), '[\s-]', '', 'g');
  v_name text := regexp_replace(btrim(coalesce(p_account_name, '')), '\s+', ' ', 'g');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not public.setting_not_false('withdrawOpen') then raise exception 'Penarikan sedang ditutup oleh admin.'; end if;
  if public.feature_maint_on('penarikan') and not public.is_admin() then
    raise exception '%', public.feature_maint_message('penarikan');
  end if;
  if p_method is null or p_method not in ('DANA', 'GoPay', 'SeaBank') then
    raise exception 'Metode penarikan tidak valid. Pilih DANA, GoPay, atau SeaBank.';
  end if;
  if v_dest !~ '^[0-9]+$' then raise exception 'Nomor hanya boleh angka.'; end if;
  if not v_bank and left(v_dest, 2) <> '08' then
    raise exception 'Nomor e-wallet wajib diawali 08.';
  end if;
  if char_length(v_dest) < (case when v_bank then 8 else 10 end)
     or char_length(v_dest) > (case when v_bank then 16 else 13 end) then
    raise exception '%', case when v_bank then 'Nomor rekening SeaBank harus 8-16 digit.' else 'Nomor e-wallet harus 10-13 digit, diawali 08.' end;
  end if;
  if v_bank and char_length(v_name) not between 3 and 60 then raise exception 'Nama pemilik rekening wajib diisi (3-60 karakter).'; end if;
  if p_amount is null or p_amount < 10000 then raise exception 'Minimal penarikan Rp10.000.'; end if;
  if p_amount > v_prof.balance then raise exception 'Saldo tidak mencukupi.'; end if;

  insert into public.withdrawals(id, user_id, method, destination, amount, status, created_at, date_label, account_name)
  values (v_id, v_uid, p_method, v_dest, p_amount, 'Diproses Admin', v_now, coalesce(p_date_label, ''), case when v_bank then v_name else null end);

  update public.profiles set balance = balance - p_amount where id = v_uid;

  insert into public.balance_logs(id, user_id, email, kind, amount, balance_after, ref_id, note, created_at)
  values (
    'bl_' || v_now || '_' || substr(md5(random()::text), 1, 6),
    v_uid, v_prof.email, 'withdrawal', -p_amount, v_prof.balance - p_amount, v_id,
    'Penarikan ' || p_method, v_now
  );

  return v_id;
end;
$$;

revoke all on function public.request_withdrawal(text, text, bigint, text, text) from public, anon;
grant execute on function public.request_withdrawal(text, text, bigint, text, text) to authenticated;

-- Note: submit_emails already checks roomGmailOpen / roomCaptchaOpen / roomGenerateOpen / communityOpen.
-- We add feature_maint_on checks via a small guard function callers can use; full submit_emails
-- body is large and versioned across migrations. Add a trigger-style guard using the latest pattern.

create or replace function public.assert_feature_open(p_key text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.is_admin() then return; end if;
  if public.feature_maint_on(p_key) then
    raise exception '%', public.feature_maint_message(p_key);
  end if;
end;
$$;

revoke all on function public.assert_feature_open(text) from public, anon;
grant execute on function public.assert_feature_open(text) to authenticated;

comment on function public.feature_maint_on(text) is 'True when feature key is under maintenance and endAt not passed.';
comment on function public.assert_feature_open(text) is 'Raises if feature is under maintenance (admins bypass).';
