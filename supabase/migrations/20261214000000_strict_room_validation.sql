-- =============================================================================
-- Perketat validasi setoran di SEMUA room (Good, Generate, Captcha).
-- Butuh: 20261212 (assert_feature_open) dan 20261213 (cek duplikat global).
--
-- Celah yang ditutup di server (sebelumnya hanya dijaga tampilan/klien, sehingga bisa
-- dilewati dengan memanggil RPC submit_emails langsung):
--   1. Format & domain: hanya @gmail.com / @googlemail.com, bagian lokal [a-z0-9]{6,30}
--      (tadinya domain apa pun selain 4 domain terlarang diterima).
--   2. Kepemilikan Generate: Gmail harus di-generate/diklaim OLEH AKUN PENYETOR
--      (tadinya cukup ada di cache, sehingga hasil generate milik orang lain bisa dicuri).
--   3. Maintenance fitur (setoran_gmail / setoran_captcha / generate) kini ditegakkan di server.
--   4. Label room vs jenis setoran: label Captcha tidak bisa dipakai setoran Gmail dan sebaliknya.
--   5. p_offset (dipakai untuk id & timestamp) dibatasi 0..1.000.000; p_room dan label divalidasi;
--      array kosong ditolak.
-- Baris yang ditolak otomatis (prefix alasan di bawah) tidak dihitung "pernah disetor".
-- Idempotent. Jalankan manual di Supabase SQL Editor.
-- =============================================================================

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
         and coalesce(s.reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)'
       )
  );
$$;
revoke all on function public.cg_gmail_submitted_before(text) from public, anon, authenticated;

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
             when dom not in ('@gmail.com', '@googlemail.com') then 'blocked'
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
                                  then 'rej:Duplikat: email sudah pernah disetor (status apa pun, oleh siapa pun)'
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
