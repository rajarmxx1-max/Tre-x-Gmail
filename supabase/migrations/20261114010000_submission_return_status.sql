-- Status kategori Return + alasan opsional saat set status massal.
-- Idempotent. Jalankan manual di SQL Editor.

-- 0) Buang overload lama (2 argumen) bila ada, dari init.
drop function if exists public.set_submissions_status(text[], text);

-- 1) Perluas check status submissions
do $cg$
declare cname text;
begin
  select con.conname into cname
  from pg_constraint con
  join pg_class rel on rel.oid = con.conrelid
  join pg_namespace nsp on nsp.oid = rel.relnamespace
  where nsp.nspname = 'public' and rel.relname = 'submissions'
    and con.contype = 'c' and pg_get_constraintdef(con.oid) ilike '%status%';
  if cname is not null then
    execute format('alter table public.submissions drop constraint %I', cname);
  end if;
  alter table public.submissions
    add constraint submissions_status_check
    check (status in ('pending','tersedia','belum_distor','di_cek','diterima','selesai','ditolak','return'));
end;
$cg$;

-- 2) set_submissions_status mendukung return + alasan
create or replace function public.set_submissions_status(
  p_ids text[],
  p_status text,
  p_reason text default null
)
returns integer
language plpgsql
security definer
set search_path = public
as $cg$
declare n integer;
begin
  perform public.require_admin();
  if p_status not in ('pending', 'tersedia', 'belum_distor', 'di_cek', 'selesai', 'return') then
    raise exception 'Status "%" tidak dapat diatur langsung. Gunakan ACC atau Tolak.', p_status;
  end if;
  update public.submissions s
     set status = p_status,
         reason = case
           when p_status = 'return' then left(coalesce(nullif(btrim(p_reason), ''), 'Return admin'), 500)
           when p_status in ('pending', 'di_cek', 'selesai', 'tersedia', 'belum_distor') then null
           else s.reason
         end,
         updated_at = now()
   where s.id = any (p_ids);
  get diagnostics n = row_count;
  return n;
end;
$cg$;

revoke all on function public.set_submissions_status(text[], text, text) from public, anon;
grant execute on function public.set_submissions_status(text[], text, text) to authenticated;

-- Overload 2 argumen dihapus: dengan p_reason default null, pemanggilan 2 argumen sudah
-- ditangani satu fungsi saja (menghindari error "function ... is not unique").
