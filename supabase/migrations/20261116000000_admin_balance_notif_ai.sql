-- Admin adjust balance, notification read helpers, optional AI error log table.
-- Idempotent.

-- 1) Admin adjust member balance (manual top-up / deduction)
create or replace function public.cg_admin_adjust_balance(
  p_user_id uuid,
  p_amount bigint,
  p_note text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_prof public.profiles%rowtype;
  v_note text;
  v_new bigint;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  if p_user_id is null then
    raise exception 'user_id wajib';
  end if;
  if p_amount is null or p_amount = 0 then
    raise exception 'nominal tidak boleh 0';
  end if;
  if abs(p_amount) > 50000000 then
    raise exception 'nominal terlalu besar (maks Rp50.000.000 per aksi)';
  end if;

  select * into v_prof from public.profiles where id = p_user_id for update;
  if not found then
    raise exception 'profil tidak ditemukan';
  end if;

  v_new := coalesce(v_prof.balance, 0) + p_amount;
  if v_new < 0 then
    raise exception 'saldo tidak cukup untuk dipotong (saldo saat ini %)', v_prof.balance;
  end if;

  v_note := left(trim(coalesce(p_note, '')), 200);
  if v_note = '' then
    v_note := case when p_amount > 0 then 'Top-up manual admin' else 'Potongan manual admin' end;
  end if;

  update public.profiles
  set balance = v_new, updated_at = now()
  where id = p_user_id;

  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
  values (p_user_id, coalesce(v_prof.email, ''), 'adjustment', p_amount, v_new, v_note);

  insert into public.admin_activity (type, detail, actor_uid, actor_email)
  values (
    'saldo_manual',
    left(coalesce(v_prof.email, p_user_id::text) || ' ' || p_amount::text || ' · ' || v_note, 300),
    auth.uid(),
    lower(coalesce((select auth.jwt() ->> 'email'), ''))
  );

  return jsonb_build_object(
    'ok', true,
    'user_id', p_user_id,
    'email', v_prof.email,
    'amount', p_amount,
    'balance', v_new,
    'note', v_note
  );
end;
$cg$;

revoke all on function public.cg_admin_adjust_balance(uuid, bigint, text) from public, anon;
grant execute on function public.cg_admin_adjust_balance(uuid, bigint, text) to authenticated;

-- 2) Mark notification as read
create or replace function public.cg_mark_notification_read(p_id bigint)
returns boolean
language plpgsql
security definer
set search_path = public
as $cg$
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if p_id is null then
    return false;
  end if;
  insert into public.member_notification_reads (notification_id, user_id)
  values (p_id, auth.uid())
  on conflict do nothing;
  return true;
end;
$cg$;

revoke all on function public.cg_mark_notification_read(bigint) from public, anon;
grant execute on function public.cg_mark_notification_read(bigint) to authenticated;

-- 3) List notifications with read flag
create or replace function public.cg_my_notifications_v2(p_limit int default 30)
returns table (
  id bigint,
  title text,
  body text,
  created_at timestamptz,
  is_read boolean
)
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_lim int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  v_lim := greatest(1, least(coalesce(p_limit, 30), 50));
  return query
    select
      n.id,
      n.title,
      n.body,
      n.created_at,
      exists (
        select 1 from public.member_notification_reads r
        where r.notification_id = n.id and r.user_id = auth.uid()
      ) as is_read
    from public.member_notifications n
    order by n.created_at desc
    limit v_lim;
end;
$cg$;

revoke all on function public.cg_my_notifications_v2(int) from public, anon;
grant execute on function public.cg_my_notifications_v2(int) to authenticated;

-- 4) Lightweight error log for AI auto-fix (admin only read)
create table if not exists public.app_error_logs (
  id bigserial primary key,
  user_id uuid null references auth.users(id) on delete set null,
  source text not null default 'client',
  message text not null,
  stack text null,
  context jsonb null,
  ai_suggestion text null,
  fixed boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists app_error_logs_created_idx on public.app_error_logs (created_at desc);
alter table public.app_error_logs enable row level security;
revoke all on table public.app_error_logs from anon, authenticated;

create or replace function public.cg_log_client_error(
  p_message text,
  p_stack text default null,
  p_context jsonb default null
)
returns bigint
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_id bigint;
begin
  insert into public.app_error_logs (user_id, source, message, stack, context)
  values (
    auth.uid(),
    'client',
    left(coalesce(p_message, 'unknown'), 500),
    left(coalesce(p_stack, ''), 4000),
    p_context
  )
  returning id into v_id;
  return v_id;
end;
$cg$;

revoke all on function public.cg_log_client_error(text, text, jsonb) from public, anon;
grant execute on function public.cg_log_client_error(text, text, jsonb) to authenticated;

create or replace function public.cg_admin_list_errors(p_limit int default 30)
returns setof public.app_error_logs
language plpgsql
security definer
set search_path = public
as $cg$
begin
  if auth.uid() is null or not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  return query
    select * from public.app_error_logs
    order by created_at desc
    limit greatest(1, least(coalesce(p_limit, 30), 100));
end;
$cg$;

revoke all on function public.cg_admin_list_errors(int) from public, anon;
grant execute on function public.cg_admin_list_errors(int) to authenticated;

create or replace function public.cg_admin_save_error_suggestion(p_id bigint, p_suggestion text)
returns boolean
language plpgsql
security definer
set search_path = public
as $cg$
begin
  if auth.uid() is null or not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  update public.app_error_logs
  set ai_suggestion = left(coalesce(p_suggestion, ''), 4000)
  where id = p_id;
  return found;
end;
$cg$;

revoke all on function public.cg_admin_save_error_suggestion(bigint, text) from public, anon;
grant execute on function public.cg_admin_save_error_suggestion(bigint, text) to authenticated;
