-- Perbaikan RPC terkait Room Generate (idempotent).
-- Jalankan manual di Supabase SQL Editor.
--
-- Masalah yang diperbaiki:
-- 1) submit_emails hanya cek roomGmailOpen → setor Generate gagal saat Good ditutup.
-- 2) Harga selalu gmailPrice → Generate tidak memakai generatePrice.
-- 3) save_settings tidak memvalidasi generatePrice / roomGenerateOpen.
-- 4) Bentuk return harus { total, success, disable, unregistered } (bukan ok/rejected).
--
-- Aturan room + harga (berdasarkan passwordRooms di app_settings):
--   passwordRooms[label] = 'generate' → roomGenerateOpen + generatePrice
--   passwordRooms[label] = 'captcha'  → roomCaptchaOpen + captchaPrice
--   default / 'gmail'                  → roomGmailOpen + gmailPrice

-- ---------------------------------------------------------------------------
-- 1) save_settings: validasi generatePrice + roomGenerateOpen
-- ---------------------------------------------------------------------------
create or replace function public.save_settings(p_patch jsonb)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_patch jsonb := coalesce(p_patch, '{}'::jsonb) - 'passwords';
  k text;
  v_out jsonb;
begin
  perform public.require_admin();
  if jsonb_typeof(v_patch) <> 'object' then raise exception 'Format pengaturan tidak valid.'; end if;

  foreach k in array array['gmailPrice', 'captchaPrice', 'generatePrice'] loop
    if v_patch ? k and (jsonb_typeof(v_patch -> k) <> 'number'
        or (v_patch ->> k)::numeric < 0
        or (v_patch ->> k)::numeric > 100000) then
      raise exception 'Nilai % harus berupa angka 0 - 100000.', k;
    end if;
  end loop;

  foreach k in array array['roomGmailOpen', 'roomCaptchaOpen', 'roomGenerateOpen', 'withdrawOpen', 'communityOpen'] loop
    if v_patch ? k and jsonb_typeof(v_patch -> k) <> 'boolean' then
      raise exception 'Nilai % harus true/false.', k;
    end if;
  end loop;

  insert into public.app_settings (id, data, updated_by) values ('global', v_patch, auth.uid())
  on conflict (id) do update
    set data = public.app_settings.data || excluded.data,
        updated_at = now(),
        updated_by = auth.uid()
  returning data into v_out;
  return v_out;
end $$;

revoke all on function public.save_settings(jsonb) from public, anon;
grant execute on function public.save_settings(jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- 2) submit_emails: room Generate + harga generatePrice + return shape asli
-- ---------------------------------------------------------------------------
create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = public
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

  -- passwordRooms boleh multi-room: 'gmail,captcha' atau 'generate'.
  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Tentukan jalur efektif berdasarkan p_type + assignment label.
  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif position('generate' in v_room_key) > 0 and p_type = 'gmail' then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  elsif position('gmail' in v_room_key) > 0 or v_room_key in ('gmail', 'generate', 'captcha') then
    -- label multi-room atau single: untuk p_type gmail
    if position('generate' in v_room_key) > 0 and position('gmail' in v_room_key) = 0 then
      if not public.setting_not_false('roomGenerateOpen') then
        raise exception 'Room Generate sedang ditutup oleh admin.';
      end if;
      v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
    else
      if not (
        public.setting_not_false('roomGmailOpen')
        or (position('generate' in v_room_key) > 0 and public.setting_not_false('roomGenerateOpen'))
      ) then
        raise exception 'Room Good/Generate sedang ditutup oleh admin.';
      end if;
      if position('generate' in v_room_key) > 0 and not public.setting_not_false('roomGmailOpen') then
        v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
      else
        v_price := public.setting_num('gmailPrice', 1500);
      end if;
    end if;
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
    select ord, em,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan (comcast.net, yahoo.com, aol.com, att.net)'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen (dot/plus-alias) sudah ada di batch ini'
             when exists (select 1 from public.submissions s
                           where public.normalize_gmail(s.email) = c3.norm
                             and (v_admin or s.user_id = v_uid))
                                  then 'rej:Duplikat: email sudah pernah disetor sebelumnya'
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
    returning status
  )
  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'ditolak')
    into v_ok, v_rej from ins;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end $$;

revoke all on function public.submit_emails(text, text, text[], text, integer) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer) to authenticated;

-- Pastikan flag default ada (no-op jika sudah ada).
update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object('roomGenerateOpen', true)
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'roomGenerateOpen');

update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object(
     'generatePrice', coalesce((data->>'gmailPrice')::int, 1500)
   )
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'generatePrice');
