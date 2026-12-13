-- =============================================================================
-- Perbaiki akurasi banned device (kurangi false positive)
-- =============================================================================
-- Masalah sebelumnya:
-- 1. Fingerprint hanya dari User-Agent → banyak orang share FP yang sama
-- 2. Auto-ban multi-akun dari client mem-ban FP global (korban orang lain)
-- 3. Saat admin tolak setoran, FP admin ikut ter-ban
-- 4. ban_device bisa dipanggil sembarang authenticated user
--
-- Perbaikan:
-- - Simpan device member di profiles (last_device_*)
-- - Auto-ban HANYA memakai FP yang tersimpan di profil member
-- - ban_device hanya admin (kecuali internal auto-ban via security definer)
-- - Multi-akun client TIDAK lagi menulis ke banned_devices global
-- =============================================================================

-- 1) Kolom device di profiles
alter table public.profiles
  add column if not exists last_device_fp    text,
  add column if not exists last_device_ua    text,
  add column if not exists last_device_label text,
  add column if not exists last_device_at    timestamptz;

create index if not exists profiles_last_device_fp_idx
  on public.profiles (last_device_fp)
  where last_device_fp is not null;

-- 2) Member menyimpan device sendiri (hanya miliknya)
create or replace function public.report_my_device(
  p_fp text,
  p_ua text default '',
  p_label text default ''
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_fp  text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
begin
  if v_uid is null or v_fp = '' then
    return false;
  end if;
  -- Jangan update device admin (supaya tidak tercampur)
  if exists (select 1 from public.admins a where a.uid = v_uid and a.is_active) then
    return false;
  end if;
  update public.profiles
     set last_device_fp    = v_fp,
         last_device_ua    = left(coalesce(p_ua, ''), 400),
         last_device_label = left(coalesce(p_label, ''), 80),
         last_device_at    = now(),
         updated_at        = now()
   where id = v_uid;
  return found;
end $$;

grant execute on function public.report_my_device(text, text, text) to authenticated;

-- 3) ban_device: HANYA admin (hapus celah member bisa ban device orang lain)
create or replace function public.ban_device(
  p_fp text,
  p_ua text default '',
  p_label text default '',
  p_reason text default 'Banned device',
  p_email text default null
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_fp text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
begin
  perform public.require_admin();
  if v_fp = '' then
    return false;
  end if;
  -- Tolak fingerprint generik yang terlalu umum
  if v_fp in ('fallback', 'unknown', '') then
    return false;
  end if;
  insert into public.banned_devices (fp, ua, label, reason, related_email, banned_by)
  values (
    v_fp,
    left(coalesce(p_ua, ''), 400),
    left(coalesce(p_label, ''), 80),
    left(coalesce(p_reason, 'Banned device'), 300),
    lower(nullif(btrim(p_email), '')),
    auth.uid()
  )
  on conflict (fp) do update
    set ua = excluded.ua,
        label = excluded.label,
        reason = excluded.reason,
        related_email = coalesce(excluded.related_email, banned_devices.related_email),
        banned_at = now(),
        banned_by = coalesce(auth.uid(), banned_devices.banned_by);
  return true;
end $$;

-- 4) Auto-ban saat limit penolakan: PAKAI FP YANG TERSIMPAN DI PROFIL MEMBER
--    (bukan FP yang dikirim client/admin)
drop function if exists public.auto_ban_device_on_reject_limit(uuid, text, text, text);
create or replace function public.auto_ban_device_on_reject_limit(
  p_user_id uuid,
  p_fp text default null,
  p_ua text default null,
  p_label text default null
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_prof  public.profiles;
  v_limit integer := 1000;
  v_fp    text;
  v_ua    text;
  v_label text;
begin
  -- Hanya admin atau sistem (security definer) — tetap require admin jika dipanggil dari client
  perform public.require_admin();

  select * into v_prof from public.profiles where id = p_user_id;
  if not found then
    return false;
  end if;

  -- Hanya jika benar-benar mentok limit ATAU sudah diblokir karena reject
  if coalesce(v_prof.rejected_count, 0) < v_limit and not coalesce(v_prof.blocked, false) then
    return false;
  end if;

  -- Jangan ban admin
  if exists (select 1 from public.admins a where a.uid = p_user_id and a.is_active) then
    return false;
  end if;
  if p_user_id = public.primary_super_admin_uid() then
    return false;
  end if;

  -- PRIORITAS: fingerprint yang tersimpan di profil member
  v_fp    := nullif(btrim(coalesce(v_prof.last_device_fp, '')), '');
  v_ua    := coalesce(v_prof.last_device_ua, '');
  v_label := coalesce(v_prof.last_device_label, '');

  -- Fallback ke argumen HANYA jika profil belum punya device tersimpan
  if v_fp is null then
    v_fp := nullif(btrim(coalesce(p_fp, '')), '');
    v_ua := coalesce(p_ua, '');
    v_label := coalesce(p_label, '');
  end if;

  if v_fp is null or v_fp in ('fallback', 'unknown', '') then
    -- Tidak ada FP akurat → cukup blokir akun, JANGAN ban device generik
    update public.profiles
       set blocked = true,
           admin_notes = left(coalesce(admin_notes, '') || ' | Auto-blokir akun (limit penolakan ' || v_limit || ', device tidak diketahui)', 500),
           updated_at = now()
     where id = p_user_id;
    return false;
  end if;

  -- Insert langsung (melewati require_admin di ban_device yang sudah kita panggil di atas)
  insert into public.banned_devices (fp, ua, label, reason, related_email, banned_by)
  values (
    left(v_fp, 128),
    left(v_ua, 400),
    left(v_label, 80),
    'Auto-ban: mencapai ' || v_limit || ' penolakan Gmail',
    lower(v_prof.email),
    auth.uid()
  )
  on conflict (fp) do update
    set reason = excluded.reason,
        related_email = coalesce(excluded.related_email, banned_devices.related_email),
        banned_at = now(),
        banned_by = coalesce(auth.uid(), banned_devices.banned_by);

  update public.profiles
     set blocked = true,
         admin_notes = left(coalesce(admin_notes, '') || ' | Auto-ban device + akun (limit penolakan ' || v_limit || ')', 500),
         updated_at = now()
   where id = p_user_id;

  return true;
end $$;

-- 5) check_device_access: tetap, tapi tolak FP kosong/generik
create or replace function public.check_device_access(p_fp text)
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare
  v_fp text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
  v_row public.banned_devices;
begin
  if v_fp = '' or v_fp in ('fallback', 'unknown') then
    return jsonb_build_object('banned', false);
  end if;
  select * into v_row from public.banned_devices where fp = v_fp;
  if found then
    return jsonb_build_object(
      'banned', true,
      'reason', v_row.reason,
      'label', v_row.label,
      'banned_at', v_row.banned_at
    );
  end if;
  return jsonb_build_object('banned', false);
end $$;

-- 6) Bersihkan ban yang kemungkinan false positive (FP generik)
delete from public.banned_devices
 where fp in ('fallback', 'unknown', '')
    or length(coalesce(fp, '')) < 8;

grant execute on function public.auto_ban_device_on_reject_limit(uuid, text, text, text) to authenticated;
grant execute on function public.ban_device(text, text, text, text, text) to authenticated;
grant execute on function public.check_device_access(text) to anon, authenticated;
grant execute on function public.is_device_banned(text) to anon, authenticated;
