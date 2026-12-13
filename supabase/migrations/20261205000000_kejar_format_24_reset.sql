-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus: format final <8 huruf><4 huruf><4 huruf>trex<4 angka>@gmail.com
-- = 16 huruf + trex + 4 angka = 24 karakter sebelum @ (batas username Gmail 30).
-- + tombol admin: reset hasil generate per member.
-- Jalankan manual di SQL Editor Supabase (setelah 20261204000000). Idempotent.

-- 1) Bersihkan hasil generate yang belum disetor tetapi tidak sesuai format baru (mis. 31 karakter, tidak mungkin didaftarkan).
--    Gmail yang sudah disetor (submitted_at terisi) tidak disentuh.
delete from public.kejar_generated
 where submitted_at is null
   and email !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$';

-- 2) Simpan hasil generate & setoran dengan regex baru.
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

-- 3) ADMIN: reset hasil generate (yang belum disetor) milik satu member, atau semua member bila p_user null.
--    Hanya baris submitted_at is null yang dihapus: Gmail yang sudah disetor tetap tercatat milik pemiliknya.
create or replace function public.admin_kejar_reset_generated(p_user uuid default null)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_n integer := 0;
begin
  perform public.require_admin();
  delete from public.kejar_generated
   where submitted_at is null
     and (p_user is null or user_id = p_user);
  get diagnostics v_n = row_count;
  return jsonb_build_object('deleted', v_n, 'user_id', p_user);
end $$;

revoke all on function public.admin_kejar_reset_generated(uuid) from public, anon;
grant execute on function public.admin_kejar_reset_generated(uuid) to authenticated;
