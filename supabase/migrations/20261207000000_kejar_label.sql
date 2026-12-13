-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus: setoran Kejar sekarang punya LABEL (password_used) = password/label room Kejar Bonus.
-- Sebelumnya kosong sehingga label tampil "-" di riwayat member dan dashboard admin.
-- Setoran Kejar lama yang labelnya kosong ikut diisi. Lane/room tetap ditentukan oleh kolom kejar (tidak berubah).
-- Jalankan manual di SQL Editor Supabase setelah 20261206000000. Idempotent.

update public.submissions
   set password_used = coalesce(nullif(btrim(coalesce(public.kejar_config() ->> 'password', '')), ''), 'kejar')
 where kejar and coalesce(btrim(password_used), '') = '';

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
  -- Label setoran = password/label room Kejar Bonus (kosong -> 'kejar'), supaya tampil di riwayat & admin.
  v_label text := coalesce(nullif(btrim(coalesce(v_cfg ->> 'password', '')), ''), 'kejar');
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
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

revoke all on function public.submit_kejar_emails(text[], text) from public, anon;
grant execute on function public.submit_kejar_emails(text[], text) to authenticated;
