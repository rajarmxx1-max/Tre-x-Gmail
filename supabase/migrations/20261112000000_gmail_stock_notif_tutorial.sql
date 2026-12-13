-- Idempotent migration: gmail name stock, member notifications.
-- Run the ENTIRE file in one go (Supabase SQL Editor: paste all, then Run).
-- Do not run partial functions; that causes "unterminated dollar-quoted string".

-- 1) Tables
create table if not exists public.gmail_name_stock (
  id bigserial primary key,
  local_part text not null unique check (local_part ~ '^[a-z0-9]{6,30}$'),
  status text not null default 'available' check (status in ('available', 'taken', 'retired')),
  taken_by uuid null references auth.users(id) on delete set null,
  taken_at timestamptz null,
  created_at timestamptz not null default now()
);

create index if not exists gmail_name_stock_status_idx on public.gmail_name_stock (status);
create index if not exists gmail_name_stock_taken_by_idx on public.gmail_name_stock (taken_by);

alter table public.gmail_name_stock enable row level security;
revoke all on table public.gmail_name_stock from anon, authenticated;

create table if not exists public.member_notifications (
  id bigserial primary key,
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 1000),
  created_by uuid null references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

alter table public.member_notifications enable row level security;
revoke all on table public.member_notifications from anon, authenticated;

create table if not exists public.member_notification_reads (
  notification_id bigint not null references public.member_notifications(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (notification_id, user_id)
);

alter table public.member_notification_reads enable row level security;
revoke all on table public.member_notification_reads from anon, authenticated;

-- 2) Helper: active admin?
create or replace function public.cg_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $cg$
  select exists (
    select 1 from public.admins a
    where a.uid = auth.uid() and coalesce(a.is_active, true) = true
  )
  or auth.uid() = public.primary_super_admin_uid();
$cg$;

revoke all on function public.cg_is_admin() from public;
grant execute on function public.cg_is_admin() to authenticated;

-- 3) Stock stats (admin)
create or replace function public.cg_gmail_stock_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_available int;
  v_taken int;
  v_total int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  select
    count(*) filter (where status = 'available'),
    count(*) filter (where status = 'taken'),
    count(*)
  into v_available, v_taken, v_total
  from public.gmail_name_stock;
  return jsonb_build_object(
    'available', coalesce(v_available, 0),
    'taken', coalesce(v_taken, 0),
    'total', coalesce(v_total, 0),
    'capacity', 100000
  );
end;
$cg$;

revoke all on function public.cg_gmail_stock_stats() from public;
grant execute on function public.cg_gmail_stock_stats() to authenticated;

-- 4) Member claims N names (max 100)
create or replace function public.cg_claim_gmail_names(p_qty int)
returns text[]
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_qty int;
  v_ids bigint[];
  v_names text[];
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;

  v_qty := greatest(1, least(coalesce(p_qty, 1), 100));

  select array_agg(id) into v_ids
  from (
    select id
    from public.gmail_name_stock
    where status = 'available'
    order by id
    limit v_qty
    for update skip locked
  ) s;

  if v_ids is null or array_length(v_ids, 1) is null then
    return array[]::text[];
  end if;

  update public.gmail_name_stock
  set status = 'taken',
      taken_by = auth.uid(),
      taken_at = now()
  where id = any (v_ids);

  select array_agg(local_part || '@gmail.com') into v_names
  from public.gmail_name_stock
  where id = any (v_ids);

  return coalesce(v_names, array[]::text[]);
end;
$cg$;

revoke all on function public.cg_claim_gmail_names(int) from public;
grant execute on function public.cg_claim_gmail_names(int) to authenticated;

-- 5) Admin seed local-parts (duplicates skipped)
create or replace function public.cg_admin_seed_gmail_names(p_locals text[])
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_inserted int := 0;
  v_skipped int := 0;
  v_local text;
  v_clean text;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;

  if p_locals is null then
    return jsonb_build_object('inserted', 0, 'skipped', 0);
  end if;

  foreach v_local in array p_locals loop
    v_clean := lower(regexp_replace(coalesce(v_local, ''), '[^a-z0-9]', '', 'g'));
    if char_length(v_clean) < 6 or char_length(v_clean) > 30 then
      v_skipped := v_skipped + 1;
      continue;
    end if;
    begin
      insert into public.gmail_name_stock (local_part, status)
      values (v_clean, 'available');
      v_inserted := v_inserted + 1;
    exception
      when unique_violation then
        v_skipped := v_skipped + 1;
    end;
  end loop;

  return jsonb_build_object('inserted', v_inserted, 'skipped', v_skipped);
end;
$cg$;

revoke all on function public.cg_admin_seed_gmail_names(text[]) from public;
grant execute on function public.cg_admin_seed_gmail_names(text[]) to authenticated;

-- 6) Admin recall available names only
create or replace function public.cg_admin_recall_available_names(p_limit int default 1000)
returns int
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_n int;
  v_lim int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;

  v_lim := greatest(1, least(coalesce(p_limit, 1000), 10000));

  with del as (
    delete from public.gmail_name_stock
    where id in (
      select id
      from public.gmail_name_stock
      where status = 'available'
      order by id desc
      limit v_lim
    )
    returning 1
  )
  select count(*) into v_n from del;

  return coalesce(v_n, 0);
end;
$cg$;

revoke all on function public.cg_admin_recall_available_names(int) from public;
grant execute on function public.cg_admin_recall_available_names(int) to authenticated;

-- 7) Admin broadcast notification
create or replace function public.cg_admin_send_notification(p_title text, p_body text)
returns bigint
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_id bigint;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;

  insert into public.member_notifications (title, body, created_by)
  values (trim(p_title), trim(p_body), auth.uid())
  returning id into v_id;

  return v_id;
end;
$cg$;

revoke all on function public.cg_admin_send_notification(text, text) from public;
grant execute on function public.cg_admin_send_notification(text, text) to authenticated;

-- 8) Member list notifications
create or replace function public.cg_my_notifications(p_limit int default 20)
returns setof public.member_notifications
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

  v_lim := greatest(1, least(coalesce(p_limit, 20), 50));

  return query
    select n.*
    from public.member_notifications n
    order by n.created_at desc
    limit v_lim;
end;
$cg$;

revoke all on function public.cg_my_notifications(int) from public;
grant execute on function public.cg_my_notifications(int) to authenticated;

-- Verification (run after success, while logged in as admin via SQL role that maps to your user, or via RPC from app):
-- select public.cg_gmail_stock_stats();
-- select public.cg_admin_seed_gmail_names(array['bimapratama01','rakasaputra02']);
-- select public.cg_gmail_stock_stats();
