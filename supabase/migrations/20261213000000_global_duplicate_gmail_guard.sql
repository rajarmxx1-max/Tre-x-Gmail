-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- =============================================================================
-- Validasi duplikat Gmail GLOBAL pada setoran.
--
-- Sebelumnya submit_emails hanya menolak Gmail yang pernah disetor OLEH USER YANG SAMA
-- (s.user_id = v_uid). Gmail yang sudah pernah disetor member lain, atau sudah
-- berstatus di_cek / pending / diterima / ditolak, masih bisa disetor ulang.
--
-- Sekarang patokannya: Gmail (dinormalisasi: huruf kecil, titik & +alias dibuang untuk
-- gmail.com) yang sudah ada di tabel submissions dengan STATUS APA PUN dan milik SIAPA PUN
-- ditolak sebagai duplikat. Lapisan validasi:
--   1. Dalam satu batch: email persis sama & ekuivalen (sudah ada).
--   2. Terhadap seluruh riwayat setoran (baru: lintas user, semua status).
--   3. Generate: harus hasil generate & belum pernah disetor (sudah ada).
--   4. Kunci advisory per bucket -> dua setoran bersamaan tidak bisa sama-sama lolos.
--   5. Indeks unik parsial sebagai pengaman terakhir di level database.
--
-- Baris yang ditolak OTOMATIS karena format (dot-trick, plus-alias, domain terlarang,
-- duplikat, bukan hasil generate) tidak dihitung sebagai "pernah disetor", agar
-- bentuk bersih dari Gmail yang sama masih bisa disetor secara sah.
--
-- Idempotent. Jalankan manual di Supabase SQL Editor.
-- Berlaku untuk SEMUA room: Good, Generate, Captcha (submit_emails) dan Kejar Bonus (submit_kejar_emails).
-- Badan submit_emails identik dengan 20261125000001 kecuali: cek duplikat global,
-- kunci advisory, dan field 'duplicate' pada hasil.
-- =============================================================================

-- 1) Helper: apakah Gmail (sudah dinormalisasi) pernah disetor siapa pun, status apa pun?
create or replace function public.cg_gmail_submitted_before(p_norm text)
returns boolean
language sql
stable
set search_path = public
as $$
  select exists (
    select 1
      from public.submissions s
     where public.normalize_gmail(s.email) = p_norm
       and not (
             s.status = 'ditolak'
         and coalesce(s.reason, '') ~* '^(Format dot-trick|Format plus-alias|Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Email hasil Generate)'
       )
  );
$$;
revoke all on function public.cg_gmail_submitted_before(text) from public, anon, authenticated;

-- 2) RPC pre-check untuk klien: daftar email (dari input) yang sudah pernah disetor.
--    Hanya mengembalikan email yang duplikat, tanpa pemilik / status (tidak membocorkan data user lain).
create or replace function public.check_gmail_duplicates(p_emails text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if coalesce(array_length(p_emails, 1), 0) > 5000 then
    raise exception 'Maksimal 5000 email per permintaan.';
  end if;
  return jsonb_build_object(
    'duplicates',
    coalesce((
      select jsonb_agg(distinct lower(btrim(e)))
        from unnest(p_emails) as e
       where btrim(e) <> ''
         and public.cg_gmail_submitted_before(public.normalize_gmail(e))
    ), '[]'::jsonb)
  );
end;
$$;
revoke all on function public.check_gmail_duplicates(text[]) from public, anon;
grant execute on function public.check_gmail_duplicates(text[]) to authenticated;

-- 3) submit_emails dengan cek duplikat global.
drop function if exists public.submit_emails(text, text, text[], text, integer);

create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0, p_room text default '')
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
  v_dup integer := 0;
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

  -- Niat room dari klien (p_room='generate') dipakai juga, sehingga setoran Generate
  -- selalu divalidasi sebagai Generate meskipun password-nya terpetakan ke room Good.
  v_is_generate := (p_type = 'gmail' and (
      lower(btrim(coalesce(p_room, ''))) = 'generate'
      or lower(v_room_key) = 'generate'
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

  -- Serialkan setoran yang menyentuh Gmail yang sama (bucket 0..63, terurut agar tidak deadlock).
  -- Tanpa ini, dua permintaan bersamaan bisa sama-sama lolos cek duplikat.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(e) <> ''
           order by 1) q;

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
             when public.cg_gmail_submitted_before(c3.norm)
                                  then 'rej:Duplikat: email sudah pernah disetor (status apa pun, oleh siapa pun)'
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
  select count(*) filter (where status = 'pending'),
         count(*) filter (where status = 'ditolak'),
         count(*) filter (where status = 'ditolak' and coalesce(reason, '') like 'Duplikat:%')
    into v_ok, v_rej, v_dup from ins;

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
    'duplicate', v_dup,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer, text) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer, text) to authenticated;


-- 3b) Room Kejar Bonus memakai validasi duplikat global yang sama (ternormalisasi, semua user,
--     semua status) + kunci advisory bucket yang sama. Badan lain identik dengan 20261207000000.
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

  -- Kunci advisory bucket yang SAMA dengan submit_emails: setoran Kejar & setoran room lain
  -- untuk Gmail yang sama tidak bisa lolos bersamaan.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(coalesce(e, '')) <> ''
           order by 1) q;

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
    if public.cg_gmail_submitted_before(public.normalize_gmail(v_em)) then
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

-- 4) Pengaman terakhir: tidak boleh ada dua setoran AKTIF (bukan ditolak) untuk Gmail ekuivalen.
--    Dibuat hanya jika data lama bersih. Jika ada duplikat lama, indeks dilewati dengan NOTICE;
--    bersihkan dulu dengan query yang tertera lalu jalankan ulang file ini.
do $$
begin
  if exists (
    select 1 from public.submissions
     where status <> 'ditolak'
     group by public.normalize_gmail(email)
    having count(*) > 1
  ) then
    raise notice 'Indeks unik submissions_active_norm_uidx DILEWATI: masih ada duplikat aktif. Cek dengan: select public.normalize_gmail(email) as norm, count(*), array_agg(id) from public.submissions where status <> ''ditolak'' group by 1 having count(*) > 1;';
  else
    create unique index if not exists submissions_active_norm_uidx
      on public.submissions (public.normalize_gmail(email))
      where status <> 'ditolak';
  end if;
end $$;
