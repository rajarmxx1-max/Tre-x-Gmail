-- =============================================================================
-- Integrasi database hasil cek email (cache) + RPC lookup/upsert
-- Digunakan API /api/checker agar batch besar tidak selalu hit upstream.
-- =============================================================================

create table if not exists public.email_check_cache (
  email_norm   text primary key,                 -- local+domain ternormalisasi (dot/plus digabung utk gmail)
  email_raw    text not null,                    -- contoh email mentah terakhir
  status       text not null
               check (status in ('live','verify','unregistered','disabled','failed','unknown')),
  source       text not null default 'api',
  checked_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  hits         integer not null default 0,
  created_at   timestamptz not null default now()
);

create index if not exists email_check_cache_status_idx on public.email_check_cache (status);
create index if not exists email_check_cache_expires_idx on public.email_check_cache (expires_at);

alter table public.email_check_cache enable row level security;
alter table public.email_check_cache force row level security;

drop policy if exists deny_anon on public.email_check_cache;
create policy deny_anon on public.email_check_cache
  as restrictive for all to anon using (false) with check (false);

drop policy if exists email_check_cache_select on public.email_check_cache;
create policy email_check_cache_select on public.email_check_cache
  for select to authenticated using (true);

-- Tidak ada write langsung dari klien; hanya lewat RPC security definer.
revoke all on public.email_check_cache from anon;
revoke insert, update, delete, truncate, references, trigger on public.email_check_cache from authenticated;
grant select on public.email_check_cache to authenticated;

-- Normalisasi Gmail: hapus titik & plus di local part
create or replace function public.email_norm_key(p_email text)
returns text
language plpgsql
immutable
as $f$
declare
  e text := lower(trim(coalesce(p_email, '')));
  at int;
  local text;
  domain text;
begin
  at := position('@' in e);
  if at <= 1 then return e; end if;
  local := left(e, at - 1);
  domain := substr(e, at);
  if domain in ('@gmail.com', '@googlemail.com') then
    local := split_part(local, '+', 1);
    local := replace(local, '.', '');
    return local || '@gmail.com';
  end if;
  return e;
end;
$f$;

-- Lookup cache (hanya yang belum expired)
create or replace function public.lookup_email_check_cache(p_emails text[])
returns jsonb
language plpgsql
security definer
set search_path = public
as $f$
declare
  v_uid uuid := auth.uid();
  item text;
  keys text[] := array[]::text[];
  out jsonb := '[]'::jsonb;
begin
  if v_uid is null then
    raise exception 'Unauthorized';
  end if;
  if p_emails is null or coalesce(array_length(p_emails, 1), 0) = 0 then
    return out;
  end if;

  foreach item in array p_emails loop
    keys := array_append(keys, public.email_norm_key(item));
  end loop;

  select coalesce(jsonb_agg(jsonb_build_object(
           'email', c.email_raw,
           'email_norm', c.email_norm,
           'status', c.status,
           'checked_at', c.checked_at,
           'expires_at', c.expires_at,
           'source', c.source
         ) order by c.email_norm), '[]'::jsonb)
    into out
    from public.email_check_cache c
   where c.email_norm = any (keys)
     and c.expires_at > now()
     and c.status is distinct from 'failed';

  -- hit counter (best effort)
  update public.email_check_cache
     set hits = hits + 1
   where email_norm = any (keys)
     and expires_at > now();

  return coalesce(out, '[]'::jsonb);
end;
$f$;

revoke all on function public.lookup_email_check_cache(text[]) from public, anon;
grant execute on function public.lookup_email_check_cache(text[]) to authenticated;

-- Upsert hasil cek (TTL: live 7 hari, lain 24 jam, failed tidak disimpan)
create or replace function public.save_email_check_cache(p_items jsonb)
returns integer
language plpgsql
security definer
set search_path = public
as $f$
declare
  v_uid uuid := auth.uid();
  el jsonb;
  v_email text;
  v_status text;
  v_norm text;
  v_ttl interval;
  n integer := 0;
begin
  if v_uid is null then
    raise exception 'Unauthorized';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    return 0;
  end if;

  for el in select * from jsonb_array_elements(p_items)
  loop
    v_email := lower(trim(coalesce(el ->> 'email', el ->> 'mail', '')));
    v_status := lower(trim(coalesce(el ->> 'status', '')));
    if v_email = '' or position('@' in v_email) = 0 then continue; end if;
    if v_status not in ('live', 'verify', 'unregistered', 'disabled') then continue; end if;

    v_norm := public.email_norm_key(v_email);
    v_ttl := case when v_status = 'live' then interval '7 days' else interval '24 hours' end;

    insert into public.email_check_cache as c (email_norm, email_raw, status, source, checked_at, expires_at, hits)
    values (v_norm, v_email, v_status, coalesce(el ->> 'source', 'api'), now(), now() + v_ttl, 0)
    on conflict (email_norm) do update
      set email_raw = excluded.email_raw,
          status = excluded.status,
          source = excluded.source,
          checked_at = now(),
          expires_at = now() + v_ttl
    where c.expires_at < now()
       or c.status is distinct from excluded.status
       or c.checked_at < now() - interval '1 hour';

    n := n + 1;
  end loop;

  return n;
end;
$f$;

revoke all on function public.save_email_check_cache(jsonb) from public, anon;
grant execute on function public.save_email_check_cache(jsonb) to authenticated;

-- Realtime opsional (tidak wajib)
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'email_check_cache'
    ) then
      execute 'alter publication supabase_realtime add table public.email_check_cache';
    end if;
  end if;
end $$;
