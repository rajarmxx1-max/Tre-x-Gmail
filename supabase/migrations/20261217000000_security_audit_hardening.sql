-- =============================================================================
-- AUDIT KEAMANAN (kebocoran data member & admin) — pengerasan RLS & grant.
-- Butuh: 20261216 sudah dijalankan. Idempotent. Jalankan di Supabase SQL Editor.
--
-- Temuan yang diperbaiki (semua sudah dibuktikan dengan query sebagai role authenticated):
--  1. email_check_cache: policy `using (true)` membuat SEMUA member bisa membaca email
--     Gmail milik member lain beserta status cek-nya. Sekarang hanya admin.
--  2. banned_devices: policy SELECT memiliki `OR true` (selalu benar). Tabel tidak di-grant
--     ke authenticated saat ini, tetapi policy-nya salah; sekarang hanya admin.
--  3. profiles.admin_notes: catatan internal admin terbaca oleh pemilik profil (member).
--     Grant SELECT kolom dicabut untuk admin_notes; kolom lain tetap bisa dibaca seperti sebelumnya.
--     Catatan: admin_notes tidak ditampilkan di UI mana pun; hanya ditulis oleh auto-ban.
-- =============================================================================

-- 1) email_check_cache hanya untuk admin. Server (checker) memakai RPC security definer.
drop policy if exists email_check_cache_select on public.email_check_cache;
create policy email_check_cache_select on public.email_check_cache
  for select to authenticated
  using (public.is_admin());

-- 2) banned_devices: hapus `OR true`, hanya admin aktif.
drop policy if exists banned_devices_select on public.banned_devices;
create policy banned_devices_select on public.banned_devices
  for select to authenticated
  using (public.is_admin());

-- 3) profiles: cabut SELECT pada admin_notes; kolom lain dikembalikan.
revoke select on public.profiles from authenticated;
grant select (id, email, username, dana, balance, blocked, rejected_count, photo,
              created_at, updated_at, last_device_fp, last_device_ua, last_device_label, last_device_at)
  on public.profiles to authenticated;
