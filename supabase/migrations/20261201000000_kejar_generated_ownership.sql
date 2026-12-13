-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus: Gmail hasil generate disimpan di server dan dimiliki satu user.
-- Jalankan manual di SQL Editor Supabase (setelah 20261127000000 dan 20261128000000). Idempotent.
--
-- Aturan:
--  * Gmail hasil generate tersimpan permanen (tidak hilang saat logout / refresh).
--  * Satu Gmail hanya milik satu user (email = primary key). Yang sudah dipakai user lain ditolak.
--  * Setoran kejar hanya diterima jika Gmail ada di daftar hasil generate milik user itu.
--    Gmail lain ditolak (tidak masuk submissions).

create table if not exists public.kejar_generated (
  email         text primary key,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  check_status  text not null default 'belum dicek'
                check (check_status in ('belum dicek', 'cek', 'live', 'tidak live', 'belum pasti')),
  created_at    timestamptz not null default now(),
  submitted_at  timestamptz
);
create index if not exists kejar_generated_user_open_idx on public.kejar_generated (user_id) where submitted_at is null;

alter table public.kejar_generated enable row level security;
revoke all on public.kejar_generated from anon, authenticated;

-- Simpan kandidat hasil generate milik user yang sedang login.
create or replace function public.kejar_generated_save(p_emails text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_em text;
  v_row integer;
  v_saved text[] := '{}';
  v_taken text[] := '{}';
  v_bad text[] := '{}';
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disimpan.'; end if;
  if cardinality(p_emails) > 50 then raise exception 'Maksimal 50 Gmail per generate.'; end if;

  foreach v_em in array p_emails loop
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_bad := array_append(v_bad, v_em);
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_taken := array_append(v_taken, v_em);
      continue;
    end if;
    insert into public.kejar_generated (email, user_id)
    values (v_em, v_uid)
    on conflict (email) do nothing;
    get diagnostics v_row = row_count;
    if v_row = 1 then
      v_saved := array_append(v_saved, v_em);
    else
      v_taken := array_append(v_taken, v_em);
    end if;
  end loop;

  return jsonb_build_object('saved', to_jsonb(v_saved), 'taken', to_jsonb(v_taken), 'invalid', to_jsonb(v_bad));
end $$;

-- Daftar hasil generate milik user yang belum disetor (urut dari yang terbaru dibuat).
create or replace function public.kejar_my_generated()
returns jsonb language sql stable security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('email', g.email, 'status', g.check_status) order by g.created_at), '[]'::jsonb)
    from public.kejar_generated g
   where g.user_id = auth.uid() and g.submitted_at is null;
$$;

-- Simpan hasil cek live untuk Gmail milik user sendiri. p_results = [{email, status}]
create or replace function public.kejar_set_check_status(p_results jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_n integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if p_results is null or jsonb_typeof(p_results) <> 'array' then return 0; end if;
  update public.kejar_generated g
     set check_status = r.st
    from (
      select lower(btrim(x ->> 'email')) as email, x ->> 'status' as st
        from jsonb_array_elements(p_results) x
    ) r
   where g.email = r.email
     and g.user_id = v_uid
     and g.submitted_at is null
     and r.st in ('belum dicek', 'live', 'tidak live', 'belum pasti');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Setoran kejar: hanya Gmail hasil generate milik user sendiri yang diterima.
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', '', v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;
