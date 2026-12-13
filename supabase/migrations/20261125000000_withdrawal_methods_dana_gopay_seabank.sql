-- Metode penarikan dibatasi menjadi: DANA, GoPay, SeaBank.
-- Metode lain (OVO, ShopeePay, Mandiri, BRI, BCA) dihapus dari validasi.
-- Idempotent. Jalankan manual di SQL Editor.
--
-- Catatan: constraint withdrawals_method_check TIDAK diubah, agar penarikan lama
-- yang sudah berstatus OVO/ShopeePay/Mandiri/BRI/BCA tetap bisa diproses admin
-- (approve/reject) tanpa error. Validasi untuk penarikan BARU dilakukan di
-- request_withdrawal di bawah.

create or replace function public.request_withdrawal(
  p_method text, p_destination text, p_amount bigint, p_date_label text default '', p_account_name text default '')
returns text language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_id text := 'wd_' || (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_bank boolean := p_method in ('SeaBank');
  v_dest text := regexp_replace(coalesce(p_destination, ''), '[\s-]', '', 'g');
  v_name text := regexp_replace(btrim(coalesce(p_account_name, '')), '\s+', ' ', 'g');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not public.setting_not_false('withdrawOpen') then raise exception 'Penarikan sedang ditutup oleh admin.'; end if;
  if p_method is null or p_method not in ('DANA', 'GoPay', 'SeaBank') then
    raise exception 'Metode penarikan tidak valid. Pilih DANA, GoPay, atau SeaBank.';
  end if;
  -- E-wallet (DANA, GoPay): hanya angka, wajib diawali 08, 10-13 digit.
  -- SeaBank: hanya angka, 8-16 digit (rentang belum diverifikasi resmi).
  if v_dest !~ '^[0-9]+$' then raise exception 'Nomor hanya boleh angka.'; end if;
  if not v_bank and left(v_dest, 2) <> '08' then
    raise exception 'Nomor e-wallet wajib diawali 08.';
  end if;
  if char_length(v_dest) < (case when v_bank then 8 else 10 end)
     or char_length(v_dest) > (case when v_bank then 16 else 13 end) then
    raise exception '%', case when v_bank then 'Nomor rekening SeaBank harus 8-16 digit.' else 'Nomor e-wallet harus 10-13 digit, diawali 08.' end;
  end if;
  if v_bank and char_length(v_name) not between 3 and 60 then raise exception 'Nama pemilik rekening wajib diisi (3-60 karakter).'; end if;
  if p_amount is null or p_amount < 1000 then raise exception 'Minimal penarikan Rp1.000!'; end if;
  if p_amount > v_prof.balance then raise exception 'Saldo tidak mencukupi!'; end if;
  begin
    insert into public.withdrawals (id, user_id, user_email, username, destination, method, account_name, amount, status, date_label, ts)
    values (v_id, v_uid, v_prof.email, v_prof.username, v_dest, p_method, case when v_bank then v_name else '' end, p_amount, 'Diproses Admin', left(coalesce(p_date_label, ''), 60), v_now);
  exception when unique_violation then
    raise exception 'Penarikan ditolak: masih ada penarikan yang sedang diproses.';
  end;
  return v_id;
end $$;

revoke all on function public.request_withdrawal(text, text, bigint, text, text) from public, anon;
grant execute on function public.request_withdrawal(text, text, bigint, text, text) to authenticated;
