-- =============================================================================
-- Migrasi 20261111: reset progres Gmail (real-time), default teks welcome,
-- dan URL saluran WhatsApp baru.
--
-- Aman dijalankan ulang (idempotent). Tidak menghapus satu pun setoran.
-- Reset bekerja dengan menyimpan waktu reset (settings.gmailResetAt, ms epoch);
-- hitungan target hanya memakai setoran dengan ts >= waktu reset.
-- =============================================================================

-- 1. Hitungan Gmail: hanya setoran sesudah waktu reset yang dihitung.
create or replace function public.gmail_total()
returns integer language sql stable security definer set search_path = public
as $$
  select count(*)::integer
  from public.submissions s
  where s.status <> 'ditolak'
    and s.ts >= coalesce(
      (select nullif(
                case when (a.data ->> 'gmailResetAt') ~ '^[0-9]+$'
                     then (a.data ->> 'gmailResetAt')::bigint
                end, 0)
         from public.app_settings a
        where a.id = 'global'),
      0);
$$;

-- 2. Reset progres Gmail (khusus admin). Dipanggil dari dashboard admin.
create or replace function public.reset_gmail_counter()
returns bigint language plpgsql security definer set search_path = public
as $$
declare
  v_now bigint := floor(extract(epoch from clock_timestamp()) * 1000)::bigint;
begin
  perform public.require_admin();
  insert into public.app_settings (id, data, updated_by)
  values ('global', jsonb_build_object('gmailResetAt', v_now), auth.uid())
  on conflict (id) do update
    set data = public.app_settings.data || excluded.data,
        updated_at = now(),
        updated_by = auth.uid();
  perform public.log_admin_activity('reset_gmail', 'Reset progres Gmail');
  return v_now;
end $$;

revoke execute on function public.reset_gmail_counter() from public, anon;
grant  execute on function public.reset_gmail_counter() to authenticated;

-- 3. Default teks welcome. Nilai yang sudah diatur admin tidak ditimpa
--    (defaults || data: sisi kanan menang).
insert into public.app_settings (id, data)
values ('global', '{}'::jsonb)
on conflict (id) do nothing;

update public.app_settings
set data = jsonb_build_object(
      'welcomeEnabled',  true,
      'welcomeEyebrow',  'Selamat Datang',
      'welcomeTitle',    'Hai, {name}!',
      'welcomeBody',     'Terima kasih sudah bergabung di {web}. Setoran kamu akan diproses oleh admin. Pantau statusnya di menu Riwayat.',
      'welcomeCta',      'Mulai sekarang',
      'gmailResetAt',    0
    ) || data
where id = 'global';

-- 4. URL saluran WhatsApp resmi yang baru.
update public.app_settings
set data = jsonb_set(
      data,
      '{waChannelUrl}',
      to_jsonb('https://whatsapp.com/channel/0029VbE1FDwBVJl4NlEtCp1L'::text),
      true)
where id = 'global';

-- Verifikasi manual setelah dijalankan:
--   select data ->> 'waChannelUrl' from public.app_settings where id = 'global';
--   select public.gmail_total();
