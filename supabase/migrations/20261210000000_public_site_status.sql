-- =============================================================================
-- Status publik (maintenance) untuk pengunjung yang belum login.
-- app_settings hanya bisa dibaca role authenticated (RLS), sehingga layar login
-- tidak tahu website sedang maintenance. Fungsi ini hanya membuka 3 field
-- non-sensitif dan tidak membuka tabel apa pun.
-- =============================================================================
create or replace function public.public_site_status()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'maintenanceMode',    coalesce((select (data ->> 'maintenanceMode') = 'true' from public.app_settings where id = 'global'), false),
    'maintenanceMessage', coalesce((select data ->> 'maintenanceMessage' from public.app_settings where id = 'global'), ''),
    'webName',            coalesce((select nullif(data ->> 'webName', '') from public.app_settings where id = 'global'), 'Tre-x Gmail')
  );
$$;

revoke all on function public.public_site_status() from public;
grant execute on function public.public_site_status() to anon, authenticated;
