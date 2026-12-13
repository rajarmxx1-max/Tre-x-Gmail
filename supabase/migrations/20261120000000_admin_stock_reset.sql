-- Reset seluruh stok Gmail terdaftar (Generate) ke 0.
-- Admin only. Wajib mengirim p_confirm = 'RESET' sebagai pengaman.
--
-- Yang dilakukan:
--  1) Hapus semua baris di reg_gmail_stock (tersedia, diambil user, sudah disetor).
--  2) Hapus entri generated_gmail_cache yang BELUM pernah disetor dan berasal dari stok,
--     supaya Gmail yang sama bisa ditambahkan dan diambil lagi nanti.
--     Entri yang sudah disetor (submitted = true) TETAP disimpan agar Gmail itu
--     tidak bisa disetor dua kali.
-- Data setoran member (tabel submissions) TIDAK ikut terhapus.

create or replace function public.cg_admin_stock_reset(p_confirm text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_deleted integer := 0;
  v_cache integer := 0;
begin
  perform public.require_admin();
  if coalesce(p_confirm, '') <> 'RESET' then
    raise exception 'Konfirmasi tidak valid. Ketik RESET untuk melanjutkan.';
  end if;

  delete from public.generated_gmail_cache c
   where c.submitted = false
     and c.email_norm in (select public.normalize_gmail(g.email) from public.reg_gmail_stock g);
  get diagnostics v_cache = row_count;

  delete from public.reg_gmail_stock where true; -- WHERE wajib: pengaman Supabase menolak DELETE tanpa WHERE
  get diagnostics v_deleted = row_count;

  return jsonb_build_object('deleted', v_deleted, 'cache_cleared', v_cache);
end $$;

revoke all on function public.cg_admin_stock_reset(text) from public, anon;
grant execute on function public.cg_admin_stock_reset(text) to authenticated;
