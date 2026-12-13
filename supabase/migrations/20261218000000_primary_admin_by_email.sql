-- =============================================================================
-- Perbaiki deteksi admin utama: UID dicari dari email di auth.users, bukan UID tetap.
-- Penyebab: UID tetap di migrasi awal tidak cocok dengan akun admin di project Supabase ini,
-- sehingga is_admin() selalu false. Fallback ke UID lama bila akunnya belum terdaftar.
-- Syarat: akun dengan email primary_super_admin_email() sudah terdaftar di Auth. Idempotent.
-- =============================================================================
create or replace function public.primary_super_admin_uid()
returns uuid language sql stable security definer set search_path = public, auth
as $$
  select coalesce(
    (select u.id from auth.users u where lower(u.email) = lower(public.primary_super_admin_email()) limit 1),
    'ffd547e1-a1a2-4e66-a895-2a27ddbcdae6'::uuid
  )
$$;

insert into public.admins (uid, email, role, is_active)
values (public.primary_super_admin_uid(), public.primary_super_admin_email(), 'super_admin', true)
on conflict (uid) do update set role = 'super_admin', is_active = true, email = excluded.email;
