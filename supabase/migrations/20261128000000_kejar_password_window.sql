-- Room Kejar Bonus: password room & masa berlaku (maks 2 hari) bisa diatur admin; target khusus per email.
-- Idempotent. Jalankan manual di SQL Editor Supabase SETELAH 20261127000000_kejar_bonus_room.sql.
--
-- Tidak mengubah tabel, RLS, atau fungsi setoran selain kejar_config & kejar_my_status
-- (submit_kejar_emails memakai kejar_config, jadi masa berlaku ikut berlaku di sana).

-- Konfigurasi publik room kejar: + password, + batas waktu (endsAt).
-- 'open' = dibuka admin DAN belum melewati masa berlaku.
create or replace function public.kejar_config()
returns jsonb language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
    'target',   greatest(1, public.kejar_setting_int('kejarTarget', 100)),
    'price',    greatest(0, public.kejar_setting_int('kejarPrice', public.kejar_setting_int('gmailPrice', 1500))),
    'bonusPct', least(100, greatest(0, public.kejar_setting_int('kejarBonusPct', 10))),
    'password', coalesce((select data ->> 'kejarPassword' from public.app_settings where id = 'global'), ''),
    'endsAt',   (select data ->> 'kejarEndsAt' from public.app_settings where id = 'global'),
    'open',     coalesce((select case when (data ->> 'kejarOpen') in ('true','false') then (data ->> 'kejarOpen')::boolean end
                            from public.app_settings where id = 'global'), true)
                and coalesce((select case when nullif(data ->> 'kejarEndsAt', '') is not null
                                          then (data ->> 'kejarEndsAt')::timestamptz > now() end
                            from public.app_settings where id = 'global'), true));
$$;

-- Status member: sekarang juga membawa password dan endsAt untuk ditampilkan di room.
create or replace function public.kejar_my_status()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_claimed boolean;
  v_claim_amt bigint;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and s.status in ('diterima', 'selesai');
  select true, c.amount into v_claimed, v_claim_amt from public.kejar_bonus_claims c where c.user_id = v_uid;
  return jsonb_build_object(
    'target', v_target,
    'accepted', v_acc,
    'baseAmount', v_base,
    'bonusPct', (v_cfg ->> 'bonusPct')::integer,
    'bonusEstimate', floor(v_base * (v_cfg ->> 'bonusPct')::integer / 100.0)::bigint,
    'reached', v_acc >= v_target,
    'claimed', coalesce(v_claimed, false),
    'claimedAmount', coalesce(v_claim_amt, 0),
    'open', (v_cfg ->> 'open')::boolean,
    'price', (v_cfg ->> 'price')::integer,
    'password', coalesce(v_cfg ->> 'password', ''),
    'endsAt', v_cfg ->> 'endsAt');
end $$;

-- ADMIN: atur password room Kejar Bonus (kosongkan untuk menghapus).
create or replace function public.admin_set_kejar_password(p_password text)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_pw text := btrim(coalesce(p_password, ''));
begin
  perform public.require_admin();
  if length(v_pw) > 64 then raise exception 'Password maksimal 64 karakter.'; end if;
  update public.app_settings
     set data = data || jsonb_build_object('kejarPassword', v_pw),
         updated_at = now()
   where id = 'global';
  return public.kejar_config();
end $$;

-- ADMIN: buka room kejar untuk 1–2 hari dari sekarang. Setelah itu room otomatis tutup.
create or replace function public.admin_set_kejar_window(p_days integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  if p_days is null or p_days < 1 or p_days > 2 then
    raise exception 'Masa berlaku room Kejar Bonus hanya 1 sampai 2 hari.';
  end if;
  update public.app_settings
     set data = data || jsonb_build_object(
           'kejarEndsAt', to_char((now() + make_interval(days => p_days)) at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
           'kejarOpen', true),
         updated_at = now()
   where id = 'global';
  return public.kejar_config();
end $$;

-- ADMIN: target khusus untuk satu member berdasarkan email (member boleh belum punya setoran kejar).
create or replace function public.admin_set_kejar_target_by_email(p_email text, p_target integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid;
begin
  perform public.require_admin();
  select p.id into v_uid from public.profiles p
   where lower(p.email) = lower(btrim(coalesce(p_email, '')))
   limit 1;
  if v_uid is null then raise exception 'Member dengan email tersebut tidak ditemukan.'; end if;
  return public.admin_set_kejar_target(v_uid, p_target);
end $$;

revoke all on function public.kejar_config() from public, anon, authenticated;
revoke all on function public.kejar_my_status() from public, anon;
revoke all on function public.admin_set_kejar_password(text) from public, anon;
revoke all on function public.admin_set_kejar_window(integer) from public, anon;
revoke all on function public.admin_set_kejar_target_by_email(text, integer) from public, anon;
grant execute on function public.kejar_my_status() to authenticated;
grant execute on function public.admin_set_kejar_password(text) to authenticated;
grant execute on function public.admin_set_kejar_window(integer) to authenticated;
grant execute on function public.admin_set_kejar_target_by_email(text, integer) to authenticated;
