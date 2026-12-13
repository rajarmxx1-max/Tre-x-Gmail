-- Final auth guard (idempotent). Pastikan anon/publishable key tidak bisa baca/tulis data.
-- Jalankan manual di SQL Editor Supabase.

-- 1) Default setting room Generate bila belum ada
update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object('roomGenerateOpen', true)
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'roomGenerateOpen');

update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object('generatePrice', coalesce((data->>'gmailPrice')::int, 1500))
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'generatePrice');

-- 2) Force RLS + deny anon + no client insert on semua tabel publik relevan
do $cg$
declare t text;
begin
  foreach t in array array[
    'profiles','admins','app_settings','storage_passwords','submissions','withdrawals',
    'reports','referrals','referral_payouts','balance_ledger','admin_activity','rate_sync_logs',
    'gmail_name_stock','member_notifications','member_notification_reads'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('alter table public.%I force row level security', t);
      execute format('revoke all on table public.%I from anon, public', t);
      execute format('drop policy if exists deny_anon on public.%I', t);
      execute format(
        'create policy deny_anon on public.%I as restrictive for all to anon using (false) with check (false)',
        t
      );
    end if;
  end loop;
end;
$cg$;

-- 3) Fungsi: anon/public tidak boleh execute; authenticated saja
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;

-- 4) Verifikasi cepat (opsional, di SQL sebagai role yang sesuai):
-- select has_table_privilege('anon', 'public.profiles', 'select'); -- false
-- select has_function_privilege('anon', 'public.save_settings(jsonb)', 'execute'); -- false
