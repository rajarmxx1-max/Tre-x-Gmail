-- Stok Gmail Terdaftar (Generate) — tabel diberi nama reg_gmail_stock agar tidak bentrok
-- dengan tabel lama bernama gmail_stock di database. Tidak menyentuh tabel lain.
-- Modul "Stok Gmail Terdaftar (Generate)" — ditambahkan dari proyek lain.
-- Tabel & fungsi baru saja (nama cg_stock_* / reg_gmail_stock). Tidak mengubah objek database yang sudah ada.
-- =============================================================================
-- Generate Gmail = STOK GMAIL YANG SUDAH TERDAFTAR (logika proyek lain):
--  * Admin mengisi stok berisi email yang sudah dibuat/terdaftar.
--  * Member menekan Generate -> mengambil (claim) N email dari stok (acak, tidak pernah dibagi dua kali).
--  * Email yang tidak terdeteksi Live setelah `stockReturnMinutes` menit otomatis kembali ke stok.
--  * Setelah disetor (pending) status stok menjadi 'submitted'.
-- Semua akses lewat RPC; tabel tertutup untuk anon/authenticated.
-- =============================================================================
create table if not exists public.reg_gmail_stock (
  email        text primary key,
  status       text not null default 'available' check (status in ('available', 'claimed', 'submitted')),
  claimed_by   uuid,
  claimed_at   timestamptz,
  check_status text,
  checked_at   timestamptz,
  created_at   timestamptz not null default now()
);
create index if not exists reg_gmail_stock_status_idx on public.reg_gmail_stock (status);
create index if not exists reg_gmail_stock_claimed_by_idx on public.reg_gmail_stock (claimed_by) where claimed_by is not null;
alter table public.reg_gmail_stock enable row level security;      -- tanpa policy = tertutup
revoke all on public.reg_gmail_stock from public, anon, authenticated;

-- Pengaturan generator (dari app_settings.data)
create or replace function public.cg_stock_cfg(p_key text, p_default text)
returns text language sql stable security definer set search_path = public
as $$ select coalesce((select data ->> p_key from public.app_settings where id = 'global'), p_default) $$;
revoke all on function public.cg_stock_cfg(text, text) from public, anon, authenticated;

-- Kembalikan stok milik sendiri yang kadaluarsa (belum Live setelah N menit).
create or replace function public.cg_stock_release_own()
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  update public.reg_gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where claimed_by = auth.uid() and status = 'claimed'
     and check_status is distinct from 'live'
     and claimed_at <= now() - make_interval(mins => v_min);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Ambil stok (Generate)
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then raise exception 'Akun Anda diblokir!'; end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;
  perform public.cg_stock_release_own();

  with picked as (
    select email from public.reg_gmail_stock
     where status = 'available'
       and not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(reg_gmail_stock.email))
     order by random()
     limit v_qty
       for update skip locked
  ), upd as (
    update public.reg_gmail_stock g
       set status = 'claimed', claimed_by = v_uid, claimed_at = now(), check_status = null, checked_at = null
      from picked p where g.email = p.email
    returning g.email
  )
  select coalesce(array_agg(email), array[]::text[]) into v_emails from upd;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis. Coba lagi nanti.';
  end if;
  return to_jsonb(v_emails);
end $$;

-- Daftar stok milik saya
create or replace function public.cg_my_stock()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  perform public.cg_stock_release_own();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', email, 'status', status,
             'claimedAt', (extract(epoch from claimed_at) * 1000)::bigint,
             'checkStatus', check_status) order by claimed_at desc nulls last)
      from (select * from public.reg_gmail_stock
             where claimed_by = auth.uid() and status in ('claimed', 'submitted')
             order by claimed_at desc nulls last limit 500) t
  ), '[]'::jsonb);
end $$;

-- Simpan hasil cek live: [{email, status}]
create or replace function public.cg_stock_set_check(p_items jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  with i as (
    select lower(btrim(x ->> 'email')) as email, lower(btrim(x ->> 'status')) as st
      from jsonb_array_elements(case when jsonb_typeof(p_items) = 'array' then p_items else '[]'::jsonb end) x
  )
  update public.reg_gmail_stock g
     set check_status = i.st, checked_at = now()
    from i
   where g.email = i.email and g.claimed_by = auth.uid() and g.status = 'claimed'
     and i.st in ('live', 'verify', 'disabled', 'unregistered', 'bad');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Kembalikan satu ke stok
create or replace function public.cg_stock_release(p_email text)
returns boolean language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return false; end if;
  update public.reg_gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where email = lower(btrim(coalesce(p_email, ''))) and claimed_by = auth.uid() and status = 'claimed';
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;

-- Tandai sudah disetor
create or replace function public.cg_stock_mark_submitted(p_emails text[])
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  update public.reg_gmail_stock
     set status = 'submitted'
   where claimed_by = auth.uid() and status = 'claimed'
     and email = any (select lower(btrim(e)) from unnest(coalesce(p_emails, array[]::text[])) e);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- ------------------------------- ADMIN ---------------------------------------
create or replace function public.cg_admin_stock_stats()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  return (select jsonb_build_object(
    'available', count(*) filter (where status = 'available'),
    'claimed',   count(*) filter (where status = 'claimed'),
    'submitted', count(*) filter (where status = 'submitted'),
    'total',     count(*)) from public.reg_gmail_stock);
end $$;

create or replace function public.cg_admin_stock_add(p_emails text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_in integer := coalesce(array_length(p_emails, 1), 0);
  v_added integer := 0;
  v_valid integer := 0;
begin
  perform public.require_admin();
  if v_in > 20000 then raise exception 'Maksimal 20.000 email per permintaan.'; end if;
  with c as (
    select distinct lower(btrim(e)) as email
      from unnest(coalesce(p_emails, array[]::text[])) e
     where lower(btrim(e)) ~ '^[a-z0-9]{6,30}@gmail\.com$'
  ), ins as (
    insert into public.reg_gmail_stock (email)
    select c.email from c
     where not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(c.email))
    on conflict (email) do nothing
    returning 1
  )
  select (select count(*) from c), (select count(*) from ins) into v_valid, v_added;
  return jsonb_build_object('input', v_in, 'valid', v_valid, 'added', v_added,
                            'invalid', v_in - v_valid, 'skipped', v_valid - v_added);
end $$;

create or replace function public.cg_admin_stock_remove(p_emails text[])
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  perform public.require_admin();
  delete from public.reg_gmail_stock
   where email = any (select lower(btrim(e)) from unnest(coalesce(p_emails, array[]::text[])) e);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.cg_admin_stock_release_expired()
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer;
begin
  perform public.require_admin();
  update public.reg_gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where status = 'claimed' and check_status is distinct from 'live'
     and claimed_at <= now() - make_interval(mins => v_min);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.cg_admin_stock_claimed()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', g.email, 'username', coalesce(p.username, ''),
             'claimedAt', (extract(epoch from g.claimed_at) * 1000)::bigint,
             'checkStatus', g.check_status) order by g.claimed_at desc nulls last)
      from (select * from public.reg_gmail_stock where status = 'claimed' order by claimed_at desc nulls last limit 300) g
      left join public.profiles p on p.id = g.claimed_by
  ), '[]'::jsonb);
end $$;

revoke all on function public.cg_stock_release_own(), public.cg_stock_claim(integer), public.cg_my_stock(),
  public.cg_stock_set_check(jsonb), public.cg_stock_release(text), public.cg_stock_mark_submitted(text[]),
  public.cg_admin_stock_stats(), public.cg_admin_stock_add(text[]), public.cg_admin_stock_remove(text[]),
  public.cg_admin_stock_release_expired(), public.cg_admin_stock_claimed() from public, anon;
grant execute on function public.cg_stock_release_own(), public.cg_stock_claim(integer), public.cg_my_stock(),
  public.cg_stock_set_check(jsonb), public.cg_stock_release(text), public.cg_stock_mark_submitted(text[]),
  public.cg_admin_stock_stats(), public.cg_admin_stock_add(text[]), public.cg_admin_stock_remove(text[]),
  public.cg_admin_stock_release_expired(), public.cg_admin_stock_claimed() to authenticated;


-- =============================================================================
-- Generate Gmail: aturan lanjutan
--  1) GATE: member tidak bisa Generate lagi selama masih ada Gmail hasil generate
--     yang belum LIVE (belum dibuat / disable / captcha) dan belum disetor.
--     Member harus menyelesaikan dulu (Live atau sudah distor) atau menunggu
--     auto-return ke stok setelah stockReturnMinutes.
--  2) was_live: menandai apakah akun pernah terdeteksi Live. Status "disabled"
--     dari checker untuk akun yang belum pernah Live ditampilkan "Belum dibuat",
--     bukan "Disable" (tidak langsung dianggap disable).
--  3) AUTO-SUBMITTED: setiap setoran gmail berstatus pending otomatis menandai
--     stok milik pengirim menjadi 'submitted' (Belum Distor -> Distor), apa pun
--     room yang dipakai saat menyetor.
-- Idempotent. Jalankan manual di SQL Editor.
-- =============================================================================

-- 1) Kolom penanda pernah Live
alter table public.reg_gmail_stock add column if not exists was_live boolean not null default false;

-- 2) Cek live: simpan status + tandai was_live bila Live
create or replace function public.cg_stock_set_check(p_items jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  with i as (
    select lower(btrim(x ->> 'email')) as email, lower(btrim(x ->> 'status')) as st
      from jsonb_array_elements(case when jsonb_typeof(p_items) = 'array' then p_items else '[]'::jsonb end) x
  )
  update public.reg_gmail_stock g
     set check_status = i.st,
         checked_at   = now(),
         was_live     = g.was_live or (i.st = 'live')
    from i
   where g.email = i.email and g.claimed_by = auth.uid() and g.status = 'claimed'
     and i.st in ('live', 'verify', 'disabled', 'unregistered', 'bad');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- 3) Daftar stok saya: ikutkan wasLive
create or replace function public.cg_my_stock()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  perform public.cg_stock_release_own();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', email, 'status', status,
             'claimedAt', (extract(epoch from claimed_at) * 1000)::bigint,
             'checkStatus', check_status,
             'wasLive', was_live) order by claimed_at desc nulls last)
      from (select * from public.reg_gmail_stock
             where claimed_by = auth.uid() and status in ('claimed', 'submitted')
             order by claimed_at desc nulls last limit 500) t
  ), '[]'::jsonb);
end $$;

-- 4) Generate dengan GATE: tolak bila masih ada stok belum selesai milik sendiri
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
  v_pending integer;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then raise exception 'Akun Anda diblokir!'; end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;

  -- Bersihkan yang sudah kadaluarsa dulu, supaya tidak ikut terhitung sebagai "belum selesai".
  perform public.cg_stock_release_own();

  select count(*) into v_pending
    from public.reg_gmail_stock
   where claimed_by = v_uid and status = 'claimed'
     and check_status is distinct from 'live';
  if v_pending > 0 then
    raise exception 'Selesaikan dulu % Gmail yang sudah di-generate (harus Live atau sudah distor) sebelum Generate lagi. Gmail yang tidak selesai akan otomatis kembali ke stok setelah waktu habis.', v_pending
      using errcode = 'P0001';
  end if;

  with picked as (
    select email from public.reg_gmail_stock
     where status = 'available'
       and not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(reg_gmail_stock.email))
     order by random()
     limit v_qty
       for update skip locked
  ), upd as (
    update public.reg_gmail_stock g
       set status = 'claimed', claimed_by = v_uid, claimed_at = now(), check_status = null, checked_at = null
      from picked p where g.email = p.email
    returning g.email
  )
  select coalesce(array_agg(email), array[]::text[]) into v_emails from upd;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis. Coba lagi nanti.';
  end if;
  return to_jsonb(v_emails);
end $$;

-- 5) AUTO-SUBMITTED: setoran pending (room mana pun) menandai stok milik pengirim sebagai disetor
create or replace function public.cg_on_submission_pending()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if new.type = 'gmail' and new.status = 'pending' and new.user_id is not null then
    update public.reg_gmail_stock g
       set status = 'submitted'
     where g.claimed_by = new.user_id
       and g.status = 'claimed'
       and public.normalize_gmail(g.email) = public.normalize_gmail(new.email);
  end if;
  return null;
end $$;

revoke all on function public.cg_on_submission_pending() from public, anon, authenticated;

drop trigger if exists cg_submission_pending_mark on public.submissions;
create trigger cg_submission_pending_mark
  after insert on public.submissions
  for each row execute function public.cg_on_submission_pending();

revoke all on function public.cg_stock_set_check(jsonb), public.cg_my_stock(), public.cg_stock_claim(integer) from public, anon;
grant execute on function public.cg_stock_set_check(jsonb), public.cg_my_stock(), public.cg_stock_claim(integer) to authenticated;
