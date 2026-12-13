-- Security hardening: force RLS on new tables, deny anon, revoke public execute.
-- Idempotent. Run manually in SQL Editor.

-- Force RLS + deny anon on stock / notification tables
do $cg$
declare t text;
begin
  foreach t in array array[
    'gmail_name_stock',
    'member_notifications',
    'member_notification_reads'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('alter table public.%I force row level security', t);
      execute format('drop policy if exists deny_anon on public.%I', t);
      execute format(
        'create policy deny_anon on public.%I as restrictive for all to anon using (false) with check (false)',
        t
      );
      execute format('drop policy if exists deny_client_write on public.%I', t);
      execute format(
        'create policy deny_client_write on public.%I as restrictive for insert to authenticated with check (false)',
        t
      );
      execute format('revoke all on table public.%I from anon, authenticated, public', t);
    end if;
  end loop;
end;
$cg$;

-- No direct SELECT policies on stock/notifications for clients.
-- Access only via security definer RPCs that check auth.uid() / cg_is_admin().

-- Revoke function execute from anon/public; keep authenticated only
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;

-- Explicit revoke on new RPCs if present
do $cg$
begin
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_gmail_stock_stats') then
    revoke all on function public.cg_gmail_stock_stats() from public, anon;
    grant execute on function public.cg_gmail_stock_stats() to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_claim_gmail_names') then
    revoke all on function public.cg_claim_gmail_names(int) from public, anon;
    grant execute on function public.cg_claim_gmail_names(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_fill_gmail_stock') then
    revoke all on function public.cg_admin_fill_gmail_stock(int) from public, anon;
    grant execute on function public.cg_admin_fill_gmail_stock(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_seed_gmail_names') then
    revoke all on function public.cg_admin_seed_gmail_names(text[]) from public, anon;
    grant execute on function public.cg_admin_seed_gmail_names(text[]) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_recall_available_names') then
    revoke all on function public.cg_admin_recall_available_names(int) from public, anon;
    grant execute on function public.cg_admin_recall_available_names(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_send_notification') then
    revoke all on function public.cg_admin_send_notification(text, text) from public, anon;
    grant execute on function public.cg_admin_send_notification(text, text) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_my_notifications') then
    revoke all on function public.cg_my_notifications(int) from public, anon;
    grant execute on function public.cg_my_notifications(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_is_admin') then
    revoke all on function public.cg_is_admin() from public, anon;
    grant execute on function public.cg_is_admin() to authenticated;
  end if;
end;
$cg$;

-- Verification (expect empty / false for anon paths; run from SQL as needed):
-- select has_table_privilege('anon', 'public.profiles', 'select');  -- should be false
-- select has_function_privilege('anon', 'public.reply_report(text,text,text)', 'execute'); -- false
