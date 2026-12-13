-- =============================================================================
-- generated_gmail_cache — LENGKAP (claim + submit validasi + backfill)
-- Kompatibel: reg_gmail_stock / gmail_stock (deteksi kolom email)
-- Aman diulang. Paste SEMUA file ini di Supabase SQL Editor → Run and enable RLS
-- =============================================================================

-- 1) Tabel cache
create table if not exists public.generated_gmail_cache (
  email_norm     text primary key,
  email_raw      text not null,
  first_at       timestamptz not null default now(),
  last_at        timestamptz not null default now(),
  source         text not null default 'claim'
                 check (source in ('claim', 'submit', 'backfill', 'admin')),
  claimed_by     uuid,
  submitted      boolean not null default false,
  submission_id  text
);

create index if not exists generated_gmail_cache_submitted_idx
  on public.generated_gmail_cache (submitted);
create index if not exists generated_gmail_cache_claimed_by_idx
  on public.generated_gmail_cache (claimed_by)
  where claimed_by is not null;

alter table public.generated_gmail_cache enable row level security;
alter table public.generated_gmail_cache force row level security;

drop policy if exists deny_anon on public.generated_gmail_cache;
create policy deny_anon on public.generated_gmail_cache
  as restrictive for all to anon using (false) with check (false);

drop policy if exists generated_gmail_cache_select_own on public.generated_gmail_cache;
create policy generated_gmail_cache_select_own on public.generated_gmail_cache
  for select to authenticated
  using (claimed_by = auth.uid() or public.is_admin());

revoke all on public.generated_gmail_cache from anon;
revoke insert, update, delete, truncate, references, trigger
  on public.generated_gmail_cache from authenticated;
grant select on public.generated_gmail_cache to authenticated;

-- 2) Nama tabel stok aktif
create or replace function public.cg_stock_table_name()
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if to_regclass('public.reg_gmail_stock') is not null
     and exists (
       select 1 from information_schema.columns
        where table_schema = 'public' and table_name = 'reg_gmail_stock' and column_name = 'email'
     ) then
    return 'reg_gmail_stock';
  end if;
  if to_regclass('public.gmail_stock') is not null
     and exists (
       select 1 from information_schema.columns
        where table_schema = 'public' and table_name = 'gmail_stock' and column_name = 'email'
     ) then
    return 'gmail_stock';
  end if;
  return null;
end;
$$;

revoke all on function public.cg_stock_table_name() from public, anon, authenticated;

-- 3) Password room generate?
create or replace function public.is_generate_room_password(p_password text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    position(
      'generate' in lower(coalesce(
        (select data #>> array['passwordRooms', p_password]
           from public.app_settings where id = 'global'),
        ''
      ))
    ) > 0,
    false
  );
$$;

revoke all on function public.is_generate_room_password(text) from public, anon;
grant execute on function public.is_generate_room_password(text) to authenticated;

-- 4) Upsert cache
create or replace function public.upsert_generated_gmail_cache(
  p_email text,
  p_source text default 'claim',
  p_claimed_by uuid default null,
  p_submitted boolean default false,
  p_submission_id text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_raw text := lower(btrim(coalesce(p_email, '')));
  v_norm text;
begin
  if v_raw = '' or position('@' in v_raw) = 0 then return; end if;
  v_norm := public.normalize_gmail(v_raw);
  insert into public.generated_gmail_cache as c
    (email_norm, email_raw, first_at, last_at, source, claimed_by, submitted, submission_id)
  values (
    v_norm, v_raw, now(), now(),
    coalesce(nullif(p_source, ''), 'claim'),
    p_claimed_by,
    coalesce(p_submitted, false),
    p_submission_id
  )
  on conflict (email_norm) do update set
    email_raw = excluded.email_raw,
    last_at = now(),
    claimed_by = coalesce(excluded.claimed_by, c.claimed_by),
    submitted = c.submitted or excluded.submitted,
    submission_id = coalesce(excluded.submission_id, c.submission_id),
    source = case
      when c.source = 'backfill' and excluded.source <> 'backfill' then excluded.source
      else c.source
    end;
end;
$$;

revoke all on function public.upsert_generated_gmail_cache(text, text, uuid, boolean, text)
  from public, anon, authenticated;

-- 5) Claim stok (skip yang sudah di cache)
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
  em text;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then
    raise exception 'Akun Anda diblokir!';
  end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;
  if v_tbl is null then
    raise exception 'Tabel stok Gmail belum tersedia. Hubungi admin.';
  end if;
  perform public.cg_stock_release_own();

  v_sql := format($q$
    with picked as (
      select g.email
        from public.%I g
       where g.status = 'available'
         and not exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             )
         and not exists (
               select 1 from public.submissions s
                where public.normalize_gmail(s.email) = public.normalize_gmail(g.email)
             )
       order by random()
       limit %s
         for update of g skip locked
    ), upd as (
      update public.%I g
         set status = 'claimed', claimed_by = $1, claimed_at = now(),
             check_status = null, checked_at = null
        from picked p
       where g.email = p.email
      returning g.email
    )
    select coalesce(array_agg(email), array[]::text[]) from upd
  $q$, v_tbl, v_qty, v_tbl);

  execute v_sql into v_emails using v_uid;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis atau semua sisa stok sudah pernah di-generate. Coba lagi nanti / minta admin isi stok baru.';
  end if;

  foreach em in array v_emails loop
    perform public.upsert_generated_gmail_cache(em, 'claim', v_uid, false, null);
  end loop;

  return to_jsonb(v_emails);
end;
$$;

revoke all on function public.cg_stock_claim(integer) from public, anon;
grant execute on function public.cg_stock_claim(integer) to authenticated;

-- 6) Mark submitted
create or replace function public.cg_stock_mark_submitted(p_emails text[])
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n integer := 0;
  em text;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if auth.uid() is null then return 0; end if;
  if v_tbl is not null then
    v_sql := format($q$
      update public.%I
         set status = 'submitted'
       where claimed_by = $1 and status in ('claimed', 'submitted')
         and public.normalize_gmail(email) in (
               select public.normalize_gmail(lower(btrim(e)))
                 from unnest(coalesce($2, array[]::text[])) e
             )
    $q$, v_tbl);
    execute v_sql using auth.uid(), p_emails;
    get diagnostics v_n = row_count;
  end if;

  foreach em in array coalesce(p_emails, array[]::text[]) loop
    perform public.upsert_generated_gmail_cache(em, 'submit', auth.uid(), true, null);
  end loop;

  return v_n;
end;
$$;

revoke all on function public.cg_stock_mark_submitted(text[]) from public, anon;
grant execute on function public.cg_stock_mark_submitted(text[]) to authenticated;

-- 7) Release own (cache = tidak kembali available)
create or replace function public.cg_stock_release_own()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer := 0;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if auth.uid() is null then return 0; end if;
  if v_tbl is null then return 0; end if;

  v_sql := format($q$
    insert into public.generated_gmail_cache (email_norm, email_raw, source, claimed_by)
    select public.normalize_gmail(email), lower(email), 'claim', claimed_by
      from public.%I
     where claimed_by = $1 and status = 'claimed'
    on conflict (email_norm) do update set
      last_at = now(),
      claimed_by = coalesce(excluded.claimed_by, public.generated_gmail_cache.claimed_by)
  $q$, v_tbl);
  execute v_sql using auth.uid();

  v_sql := format($q$
    update public.%I g
       set status = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then 'submitted'
             else 'available'
           end,
           claimed_by = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then g.claimed_by
             else null
           end,
           claimed_at = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then g.claimed_at
             else null
           end,
           check_status = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then coalesce(g.check_status, 'burned')
             else null
           end,
           checked_at = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then coalesce(g.checked_at, now())
             else null
           end
     where g.claimed_by = $1
       and g.status = 'claimed'
       and g.check_status is distinct from 'live'
       and g.claimed_at <= now() - make_interval(mins => $2)
  $q$, v_tbl);
  execute v_sql using auth.uid(), v_min;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

revoke all on function public.cg_stock_release_own() from public, anon;
grant execute on function public.cg_stock_release_own() to authenticated;

-- 8) submit_emails + validasi generate ketat
create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  v_is_generate := (p_type = 'gmail' and (
      lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when dom in ('@comcast.net', '@yahoo.com', '@aol.com', '@att.net') then 'blocked'
             when dom in ('@gmail.com', '@googlemail.com') and position('.' in loc) > 0 then 'dot'
             when dom in ('@gmail.com', '@googlemail.com') and position('+' in loc) > 0 then 'plus'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when exists (select 1 from public.submissions s
                           where public.normalize_gmail(s.email) = c3.norm
                             and (v_admin or s.user_id = v_uid))
                                  then 'rej:Duplikat: email sudah pernah disetor sebelumnya'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning id, email, status
  )
  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'ditolak')
    into v_ok, v_rej from ins;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer) to authenticated;

-- 9) Backfill (dedupe)
do $$
declare
  n1 integer := 0;
  n2 integer := 0;
  v_stock text;
  v_sql text;
begin
  v_stock := public.cg_stock_table_name();
  raise notice 'Using stock table: %', coalesce(v_stock, '(none)');

  if v_stock is not null then
    v_sql := format($q$
      insert into public.generated_gmail_cache (email_norm, email_raw, source, claimed_by, submitted)
      select distinct on (public.normalize_gmail(email))
             public.normalize_gmail(email),
             lower(email),
             'backfill',
             claimed_by,
             (status = 'submitted')
        from public.%I
       where status in ('claimed', 'submitted')
       order by public.normalize_gmail(email),
                case when status = 'submitted' then 0 else 1 end,
                claimed_by nulls last
      on conflict (email_norm) do update set
        submitted = public.generated_gmail_cache.submitted or excluded.submitted,
        claimed_by = coalesce(public.generated_gmail_cache.claimed_by, excluded.claimed_by),
        last_at = now()
    $q$, v_stock);
    execute v_sql;
    get diagnostics n1 = row_count;
  end if;

  insert into public.generated_gmail_cache (
    email_norm, email_raw, source, claimed_by, submitted, submission_id
  )
  select distinct on (public.normalize_gmail(s.email))
         public.normalize_gmail(s.email),
         lower(s.email),
         'backfill',
         s.user_id,
         true,
         s.id
    from public.submissions s
   where public.is_generate_room_password(coalesce(s.password_used, ''))
     and coalesce(s.email, '') <> ''
   order by public.normalize_gmail(s.email), s.ts desc nulls last
  on conflict (email_norm) do update set
    submitted = true,
    claimed_by = coalesce(public.generated_gmail_cache.claimed_by, excluded.claimed_by),
    submission_id = coalesce(excluded.submission_id, public.generated_gmail_cache.submission_id),
    last_at = now();
  get diagnostics n2 = row_count;

  raise notice 'backfill done: stock_rows=% submission_rows=% total_cache=%',
    n1, n2, (select count(*) from public.generated_gmail_cache);
end;
$$;

-- 10) Stats admin
create or replace function public.cg_generated_cache_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_admin();
  return jsonb_build_object(
    'total', (select count(*) from public.generated_gmail_cache),
    'submitted', (select count(*) from public.generated_gmail_cache where submitted),
    'claimed_only', (select count(*) from public.generated_gmail_cache where not submitted),
    'stock_table', public.cg_stock_table_name()
  );
end;
$$;

revoke all on function public.cg_generated_cache_stats() from public, anon;
grant execute on function public.cg_generated_cache_stats() to authenticated;
