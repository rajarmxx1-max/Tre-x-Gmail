-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- =============================================================================
-- Satu Gmail = satu baris. Validasi duplikat WAJIB dibaca dari database.
-- Butuh: 20261212, 20261213, 20261214, 20261215 sudah dijalankan.
--
-- Perubahan 20261216 (menimpa fungsi dari 20261215):
--   A. Kolom submissions.reason (dan banned_devices.reason) dipastikan ada: memperbaiki
--      error "column reason does not exist" pada setoran Generate / Good / Kejar Bonus / Captcha.
--   B. Gmail yang sudah ada di database (duplikat) DITOLAK OTOMATIS dengan alasan
--      "Gmail sudah pernah disetorkan" dan dicatat sebagai baris 'ditolak' di riwayat member.
--      Penolakan format/domain/bukan milik tetap tidak disimpan (seperti 20261215).
--   C. Room Kejar Bonus memakai perlakuan yang sama.
--
-- Perubahan:
--   1. submit_emails & submit_kejar_emails hanya MENYIMPAN Gmail yang lolos semua validasi.
--      Penolakan otomatis (duplikat, format, bukan milik, bukan hasil Generate) tidak lagi
--      disimpan sebagai baris 'ditolak' -> Gmail yang sama tidak bisa menumpuk berulang kali.
--      Hasil penolakan tetap dikembalikan sebagai hitungan (success / disable / duplicate).
--   2. Indeks unik di database (pengaman terakhir, berlaku untuk semua jalur & klien mana pun):
--        - submissions: satu baris per Gmail ternormalisasi, status APA PUN (kecuali baris
--          penolakan-otomatis lama yang tersisa dari versi sebelumnya).
--        - tabel stok (gmail_stock / reg_gmail_stock): satu baris per Gmail ternormalisasi.
--      Insert yang berbalapan ditangani ON CONFLICT DO NOTHING (dihitung duplikat).
--   3. Server hanya menerima @gmail.com (googlemail.com ditolak; klien memang
--      mengonversinya ke gmail.com), sehingga satu mailbox tidak punya dua kunci berbeda.
--
-- Indeks dibuat HANYA jika data lama bersih. Jika ada duplikat lama, indeks dilewati dengan
-- NOTICE berisi query pencarian. Bersihkan dengan supabase/maintenance/cleanup_duplicate_gmail_rows.sql
-- (manual, tidak otomatis), lalu jalankan ulang file ini.
-- Idempotent. Jalankan manual di Supabase SQL Editor.
-- =============================================================================

-- 0) Perbaikan error "column reason does not exist" pada setoran Generate, Good, Kejar Bonus, Captcha.
--    Kolom dipastikan ada (idempotent). Jika sudah ada, tidak terjadi apa-apa.
alter table public.submissions add column if not exists reason text;
do $$
begin
  if to_regclass('public.banned_devices') is not null then
    alter table public.banned_devices add column if not exists reason text not null default '';
  end if;
end $$;

-- 1) submit_emails (semua room Good / Generate / Captcha)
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
  v_label_room text := '';
  v_ins integer := 0;
  v_okc integer := 0;
  v_rej0 integer := 0;
  v_dup0 integer := 0;
  v_race integer := 0;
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
  if v_total = 0 then raise exception 'Tidak ada email untuk disetor.'; end if;
  -- Offset dipakai untuk id & timestamp baris: jangan biarkan klien memalsukannya.
  if p_offset is null or p_offset < 0 or p_offset > 1000000 then raise exception 'Offset setoran tidak valid.'; end if;
  if lower(btrim(coalesce(p_room, ''))) not in ('', 'generate', 'gmail', 'captcha') then
    raise exception 'Room tidak valid.';
  end if;
  if btrim(coalesce(p_password, '')) = '' or char_length(p_password) > 100 then
    raise exception 'Label room tidak valid.';
  end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  v_label_room := lower(coalesce(v_room_key, ''));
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

  -- Label room Captcha hanya untuk setoran Captcha, dan sebaliknya.
  if p_type = 'captcha' and v_label_room not in ('', 'captcha') then
    raise exception 'Label room ini bukan untuk room Captcha.';
  end if;
  if p_type = 'gmail' and v_label_room = 'captcha' then
    raise exception 'Label room ini khusus room Captcha.';
  end if;

  -- Maintenance per fitur ikut ditegakkan di server (admin dikecualikan oleh assert_feature_open).
  if p_type = 'captcha' then
    perform public.assert_feature_open('setoran_captcha');
  elsif v_is_generate then
    perform public.assert_feature_open('generate');
  else
    perform public.assert_feature_open('setoran_gmail');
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
             when length(em) > 254 then 'badfmt'
             when dom <> '@gmail.com' then 'blocked'
             when position('.' in loc) > 0 then 'dot'
             when position('+' in loc) > 0 then 'plus'
             when loc !~ '^[a-z0-9]{6,30}$' then 'badfmt'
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
             when cls = 'badfmt'  then 'rej:Format Gmail tidak valid: hanya huruf kecil/angka, 6-30 karakter'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when public.cg_gmail_submitted_before(c3.norm)
                                  then 'rej:Duplikat: Gmail sudah pernah disetorkan'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and not v_admin and not exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.claimed_by = v_uid
                  )
                                  then 'rej:Bukan milik Anda: Gmail ini di-generate akun lain atau belum Anda klaim'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    -- HANYA Gmail yang lolos semua validasi yang disimpan. Penolakan otomatis (duplikat, format,
    -- bukan milik, bukan hasil Generate) TIDAK disimpan: hasilnya dikembalikan sebagai hitungan,
    -- sehingga satu Gmail tidak pernah tersimpan berulang kali.
    -- ON CONFLICT DO NOTHING + indeks unik = pengaman terakhir jika dua setoran berbalapan.
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           v_price, 'pending', null,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict = 'ok'
    on conflict do nothing
    returning id
  ), ins_rej as (
    -- Gmail yang sudah ada di database (duplikat) DITOLAK OTOMATIS dan dicatat sebagai 'ditolak'
    -- dengan alasan "Gmail sudah pernah disetorkan". Baris ini dikecualikan dari indeks unik
    -- (prefix 'Duplikat:') dan dari pengecekan duplikat (cg_gmail_submitted_before).
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_rej_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           0, 'ditolak', left(substr(verdict, 5), 500),
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict like 'rej:Duplikat:%'
    returning id
  )
  select (select count(*) from ins),
         (select count(*) from d where verdict like 'rej:%'),
         (select count(*) from d where verdict like 'rej:Duplikat:%'),
         (select count(*) from d where verdict = 'ok')
    into v_ins, v_rej0, v_dup0, v_okc;

  -- Baris yang lolos validasi tetapi kalah balapan (ditolak indeks unik) dihitung duplikat.
  v_race := greatest(v_okc - v_ins, 0);
  v_ok  := v_ins;
  v_rej := v_rej0 + v_race;
  v_dup := v_dup0 + v_race;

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

-- 2) submit_kejar_emails (Room Kejar Bonus): insert dijaga ON CONFLICT + indeks unik.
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
      -- Duplikat ditolak otomatis dengan alasan yang tampil di riwayat member.
      insert into public.submissions
        (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
      values
        ('kejar_rej_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
         v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, 0, 'ditolak',
         'Duplikat: Gmail sudah pernah disetorkan',
         left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
      v_skip := array_append(v_skip, v_em || ' (Gmail sudah pernah disetorkan, ditolak otomatis)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true)
    on conflict do nothing;
    if not found then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

revoke all on function public.submit_kejar_emails(text[], text) from public, anon;
grant execute on function public.submit_kejar_emails(text[], text) to authenticated;

-- 3) Indeks unik submissions: satu baris per Gmail ternormalisasi (status apa pun),
--    tidak termasuk baris penolakan-otomatis lama (sisa versi sebelumnya).
do $$
begin
  if exists (
    select 1 from public.submissions
     where not (status = 'ditolak'
            and coalesce(reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)')
     group by public.normalize_gmail(email)
    having count(*) > 1
  ) then
    raise notice 'Indeks unik submissions_unique_norm_uidx DILEWATI: masih ada Gmail ganda di submissions. Lihat daftar: select public.normalize_gmail(email) as norm, count(*) as n, array_agg(id order by ts) as ids from public.submissions where not (status = ''ditolak'' and coalesce(reason, '''') ~* ''^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)'') group by 1 having count(*) > 1;';
  else
    create unique index if not exists submissions_unique_norm_uidx
      on public.submissions (public.normalize_gmail(email))
      where not (status = 'ditolak'
             and coalesce(reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)');
    -- Indeks lama (status <> 'ditolak') sudah tercakup oleh indeks baru.
    drop index if exists public.submissions_active_norm_uidx;
  end if;
end $$;

-- 4) Indeks unik tabel stok Gmail: satu baris per Gmail ternormalisasi.
do $$
declare
  t text;
  v_dups boolean;
begin
  foreach t in array array['gmail_stock', 'reg_gmail_stock'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = t and column_name = 'email') then
      continue;
    end if;
    execute format(
      'select exists (select 1 from public.%I group by public.normalize_gmail(email) having count(*) > 1)', t
    ) into v_dups;
    if coalesce(v_dups, false) then
      raise notice 'Indeks unik %_unique_norm_uidx DILEWATI: tabel % masih punya Gmail ganda (ternormalisasi).', t, t;
    else
      execute format('create unique index if not exists %I on public.%I (public.normalize_gmail(email))',
                     t || '_unique_norm_uidx', t);
    end if;
  end loop;
end $$;
