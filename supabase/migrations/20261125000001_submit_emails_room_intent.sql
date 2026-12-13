-- Setoran Generate salah dikenali sebagai room Good saat password-nya terpetakan ke Good
-- (pesan "Room Good sedang ditutup" dan validasi Generate terlewati).
-- Fix: klien mengirim p_room = 'generate'; fungsi memakai niat itu untuk validasi Generate.
-- Idempotent. Jalankan manual di SQL Editor. Badan fungsi identik dengan
-- 20261118020000_generated_gmail_cache.sql kecuali tiga perubahan di atas.

drop function if exists public.submit_emails(text, text, text[], text, integer);

create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0, p_room text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Niat room dari klien (p_room='generate') dipakai juga, sehingga setoran Generate
  -- selalu divalidasi sebagai Generate meskipun password-nya terpetakan ke room Good.
  v_is_generate := (p_type = 'gmail' and (
      lower(btrim(coalesce(p_room, ''))) = 'generate'
      or lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when dom in ('@comcast.net', '@yahoo.com', '@aol.com', '@att.net') then 'blocked'
             when dom in ('@gmail.com', '@googlemail.com') and position('.' in loc) > 0 then 'dot'
             when dom in ('@gmail.com', '@googlemail.com') and position('+' in loc) > 0 then 'plus'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when exists (select 1 from public.submissions s
                           where public.normalize_gmail(s.email) = c3.norm
                             and (v_admin or s.user_id = v_uid))
                                  then 'rej:Duplikat: email sudah pernah disetor sebelumnya'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning id, email, status
  )
  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'ditolak')
    into v_ok, v_rej from ins;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer, text) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer, text) to authenticated;

