const rupiah = new Intl.NumberFormat('id-ID', {
  style: 'currency',
  currency: 'IDR',
  maximumFractionDigits: 0,
});

export function formatRupiah(n: number | null | undefined): string {
  return rupiah.format(Number(n ?? 0));
}

const WIB = 'Asia/Jakarta';
const dateFmt = new Intl.DateTimeFormat('id-ID', { timeZone: WIB, day: '2-digit', month: 'short', year: 'numeric' });
const dateTimeFmt = new Intl.DateTimeFormat('id-ID', { timeZone: WIB, day: '2-digit', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' });

export function formatDate(iso: string | null | undefined): string {
  if (!iso) return '-';
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '-' : dateFmt.format(d);
}

export function formatDateTime(iso: string | null | undefined): string {
  if (!iso) return '-';
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '-' : dateTimeFmt.format(d);
}

/** Label tanggal WIB untuk kolom date_label di RPC. */
export function wibLabel(d: Date = new Date()): string {
  return new Intl.DateTimeFormat('id-ID', { timeZone: WIB, dateStyle: 'short', timeStyle: 'short' }).format(d);
}
