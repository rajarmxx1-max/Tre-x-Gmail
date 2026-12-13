'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { supabase } from '@/lib/supabase';
import { toUserMessage } from '@/lib/rpc';
import { formatDateTime, formatRupiah } from '@/lib/format';
import { easeTide } from '@/lib/motion';
import { Skeleton } from '@/components/ui/Skeleton';
import { ArrowRight, Check, Clock, Close, Layers, Mail, MessageSquare, Sparkle } from '@/components/brand/Icons';

/** Satu baris tabel `submissions` = satu email yang disetor. */
interface SubmissionRow {
  id: string;
  email: string;
  type: 'gmail' | 'captcha';
  price: number;
  status: string;
  reason: string | null;
  date_label: string | null;
  created_at: string;
  approved_amount: number | null;
}

type FilterType = 'all' | 'captcha' | 'khusus';
type FilterStatus = 'all' | 'pending' | 'process' | 'approved' | 'rejected' | 'batch';

const PAGE_SIZE = 10;
const COLS = 'id,email,type,price,status,reason,date_label,created_at,approved_amount';

/**
 * Jenis setoran. Nilai database tetap apa adanya: `gmail` ditampilkan sebagai Room Khusus,
 * `captcha` sebagai Captcha. Room Good dan Kejar tidak lagi ditawarkan untuk setoran baru.
 */
const TYPE: Record<'gmail' | 'captcha', { label: string; icon: typeof Mail }> = {
  gmail: { label: 'Room Khusus', icon: Layers },
  captcha: { label: 'Captcha', icon: Sparkle },
};

/** Filter jenis: Khusus memakai `type = 'gmail'` (nilai internal tidak berubah). */
const TYPE_FILTERS: Array<{ key: FilterType; label: string; type: 'gmail' | 'captcha' | null }> = [
  { key: 'all', label: 'Semua jenis', type: null },
  { key: 'captcha', label: 'Captcha', type: 'captcha' },
  { key: 'khusus', label: 'Room Khusus', type: 'gmail' },
];

/** Filter status mengikuti nilai database (PRD1.md §2.2). */
const STATUS_FILTERS: Array<{ key: FilterStatus; label: string; statuses: string[] | null }> = [
  { key: 'all', label: 'Semua status', statuses: null },
  { key: 'pending', label: 'Menunggu', statuses: ['pending'] },
  { key: 'process', label: 'Diproses', statuses: ['tersedia', 'belum_distor', 'di_cek'] },
  { key: 'approved', label: 'Disetujui', statuses: ['diterima'] },
  { key: 'batch', label: 'Gmail Sudah Masuk Ke Dalam Batch', statuses: ['selesai'] },
  { key: 'rejected', label: 'Ditolak', statuses: ['ditolak', 'return'] },
];

type StatusView = { label: string; cls: string; icon: typeof Clock };

/** Teks status dipakai bersama Riwayat, setoran, dan beranda. */
export const STATUS_TEXT: Record<string, string> = {
  pending: 'Menunggu',
  tersedia: 'Diproses',
  belum_distor: 'Diproses',
  di_cek: 'Diproses',
  diterima: 'Disetujui',
  selesai: 'Gmail Sudah Masuk Ke Dalam Batch',
  ditolak: 'Ditolak',
  return: 'Dikembalikan',
};

/** Label status siap tampil; nilai tak dikenal ditampilkan apa adanya. */
export function statusLabel(status: string): string {
  return STATUS_TEXT[status] ?? status;
}

// Status selalu ikon + teks; warna hanya penguat (PRD1.md §2.2).
const STATUS_VIEW: Record<string, StatusView> = {
  pending: { label: STATUS_TEXT.pending, cls: 'bg-trex-sage/20 text-ink ring-1 ring-trex-sage/40', icon: Clock },
  tersedia: { label: STATUS_TEXT.tersedia, cls: 'bg-trex-fern/20 text-ink ring-1 ring-trex-fern/40', icon: ArrowRight },
  belum_distor: { label: STATUS_TEXT.belum_distor, cls: 'bg-trex-fern/20 text-ink ring-1 ring-trex-fern/40', icon: ArrowRight },
  di_cek: { label: STATUS_TEXT.di_cek, cls: 'bg-trex-fern/20 text-ink ring-1 ring-trex-fern/40', icon: ArrowRight },
  diterima: { label: STATUS_TEXT.diterima, cls: 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35', icon: Check },
  selesai: {
    label: STATUS_TEXT.selesai,
    cls: 'bg-trex-lime/25 text-trex-deep ring-1 ring-trex-fern/35',
    icon: Layers,
  },
  ditolak: { label: STATUS_TEXT.ditolak, cls: 'bg-trex-blush text-danger ring-1 ring-trex-blush-line', icon: Close },
  return: { label: STATUS_TEXT.return, cls: 'bg-trex-blush text-danger ring-1 ring-trex-blush-line', icon: Close },
};

export function RiwayatList() {
  const reduce = useReducedMotion();
  const [rows, setRows] = useState<SubmissionRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [filterType, setFilterType] = useState<FilterType>('all');
  const [filterStatus, setFilterStatus] = useState<FilterStatus>('all');
  const [page, setPage] = useState(1);
  const [totalCount, setTotalCount] = useState(0);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) {
        setRows([]);
        setTotalCount(0);
        setError('Sesi kamu tidak ditemukan. Muat ulang halaman lalu masuk lagi.');
        return;
      }

      const type = TYPE_FILTERS.find((f) => f.key === filterType)?.type ?? null;
      const statuses = STATUS_FILTERS.find((f) => f.key === filterStatus)?.statuses ?? null;

      let query = supabase
        .from('submissions')
        .select(COLS, { count: 'exact' })
        .eq('user_id', user.id)
        .order('created_at', { ascending: false });

      if (type) query = query.eq('type', type);
      if (statuses) query = query.in('status', statuses);

      const { data, count, error: err } = await query.range((page - 1) * PAGE_SIZE, page * PAGE_SIZE - 1);
      if (err) throw err;

      setRows((data ?? []) as SubmissionRow[]);
      setTotalCount(count ?? 0);
    } catch (e) {
      setRows([]);
      setTotalCount(0);
      setError(toUserMessage(e));
    } finally {
      setLoading(false);
    }
  }, [filterType, filterStatus, page]);

  useEffect(() => {
    load();
  }, [load]);

  const totalPages = Math.max(1, Math.ceil(totalCount / PAGE_SIZE));

  return (
    <div className="space-y-6">
      {/* Filters */}
      <motion.div
        initial={reduce ? { opacity: 0 } : { opacity: 0, y: 16 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.4, ease: easeTide }}
        className="grid gap-4 md:grid-cols-2"
      >
        <div>
          <label htmlFor="filter-jenis" className="mb-2 block text-sm font-semibold text-ink">
            Jenis setoran
          </label>
          <select
            id="filter-jenis"
            value={filterType}
            onChange={(e) => {
              setFilterType(e.target.value as FilterType);
              setPage(1);
            }}
            className="min-h-[44px] w-full rounded-input glass-strong px-3 text-sm font-medium text-ink focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          >
            {TYPE_FILTERS.map((f) => (
              <option key={f.key} value={f.key}>
                {f.label}
              </option>
            ))}
          </select>
        </div>

        <div>
          <label htmlFor="filter-status" className="mb-2 block text-sm font-semibold text-ink">
            Status
          </label>
          <select
            id="filter-status"
            value={filterStatus}
            onChange={(e) => {
              setFilterStatus(e.target.value as FilterStatus);
              setPage(1);
            }}
            className="min-h-[44px] w-full rounded-input glass-strong px-3 text-sm font-medium text-ink focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          >
            {STATUS_FILTERS.map((f) => (
              <option key={f.key} value={f.key}>
                {f.label}
              </option>
            ))}
          </select>
        </div>
      </motion.div>

      {/* Error state: jangan biarkan kegagalan baca jadi daftar kosong tanpa pesan. */}
      {error && (
        <div role="alert" className="rounded-card glass-tint-red p-5">
          <p className="flex items-center gap-2 font-semibold text-danger">
            <Close className="size-4 shrink-0" />
            Riwayat gagal dimuat
          </p>
          <p className="mt-1 text-sm text-ink-soft">{error}</p>
          <button
            type="button"
            onClick={load}
            className="mt-4 inline-flex min-h-[44px] items-center gap-2 rounded-btn bg-trex-forest px-4 text-sm font-semibold text-white"
          >
            Coba lagi
            <ArrowRight className="size-4" />
          </button>
        </div>
      )}

      {/* Submissions list */}
      {loading ? (
        <div className="space-y-3" aria-busy="true" aria-live="polite">
          <span className="sr-only">Memuat riwayat setoran…</span>
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} className="h-24 w-full" />
          ))}
        </div>
      ) : !error && rows.length === 0 ? (
        <div className="rounded-card glass p-8 text-center">
          <Layers className="mx-auto size-10 text-ink-soft/60" />
          <p className="mt-4 font-semibold text-ink">Belum ada riwayat setoran</p>
          <p className="mt-1 text-sm text-ink-soft">
            {filterType === 'all' && filterStatus === 'all'
              ? 'Setoran yang kamu kirim akan muncul di sini.'
              : 'Tidak ada setoran yang cocok dengan filter ini.'}
          </p>
        </div>
      ) : (
        <div className="space-y-3">
          {rows.map((row, idx) => {
            const type = TYPE[row.type] ?? TYPE.captcha;
            const status = STATUS_VIEW[row.status] ?? {
              label: row.status,
              cls: 'glass text-ink',
              icon: Clock,
            };
            const TypeIcon = type.icon;
            const StatusIcon = status.icon;
            const amount = row.approved_amount ?? row.price;
            const showReason = (row.status === 'ditolak' || row.status === 'return') && row.reason;

            return (
              <motion.article
                key={row.id}
                initial={reduce ? { opacity: 0 } : { opacity: 0, y: 10 }}
                animate={{ opacity: 1, y: 0 }}
                transition={reduce ? { duration: 0 } : { delay: idx * 0.04, duration: 0.4, ease: easeTide }}
                className="rounded-card glass p-4 md:p-5"
              >
                <div className="flex flex-wrap items-start justify-between gap-4">
                  <div className="min-w-0 flex-1 space-y-2.5">
                    <div className="flex items-center gap-3">
                      <span className="grid size-10 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest">
                        <TypeIcon className="size-5" />
                      </span>
                      <div className="min-w-0">
                        <p className="break-all font-display font-bold text-ink">{row.email}</p>
                        <p className="flex flex-wrap items-center gap-x-2 gap-y-1 text-xs font-medium text-ink-soft">
                          <span>{type.label}</span>
                          <span aria-hidden>·</span>
                          <span className="inline-flex items-center gap-1.5">
                            <Clock className="size-3.5" />
                            {formatDateTime(row.created_at)}
                          </span>
                        </p>
                      </div>
                    </div>

                    <div className="flex flex-wrap items-center gap-2">
                      <span
                        className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-semibold ${status.cls}`}
                      >
                        <StatusIcon className="size-3.5 shrink-0" />
                        {status.label}
                      </span>
                      {row.date_label && <span className="text-xs text-ink-soft">{row.date_label}</span>}
                    </div>

                    {showReason && (
                      <p className="flex gap-2 rounded-btn bg-trex-sage/10 p-2.5 text-xs leading-relaxed text-ink-soft">
                        <MessageSquare className="mt-0.5 size-3.5 shrink-0" />
                        <span>
                          <span className="font-semibold text-ink">Alasan:</span> {row.reason}
                        </span>
                      </p>
                    )}
                  </div>

                  <div className="text-right">
                    <p className="text-xs font-medium text-ink-soft">Nilai</p>
                    <p
                      className={`font-display text-lg font-bold tabular-nums ${
                        row.status === 'diterima' || row.status === 'selesai'
                          ? 'text-trex-forest dark:text-trex-lime'
                          : row.status === 'ditolak' || row.status === 'return'
                            ? 'text-danger'
                            : 'text-ink'
                      }`}
                    >
                      {formatRupiah(amount)}
                    </p>
                  </div>
                </div>
              </motion.article>
            );
          })}
        </div>
      )}

      {/* Pagination */}
      {!loading && totalPages > 1 && (
        <div className="flex flex-wrap items-center justify-between gap-3 pt-4">
          <p className="text-sm text-ink-soft">
            Total: {totalCount} setoran · Halaman {page} dari {totalPages}
          </p>
          <div className="flex gap-2">
            <button
              type="button"
              onClick={() => setPage(Math.max(1, page - 1))}
              disabled={page === 1}
              className="min-h-[44px] rounded-btn glass px-4 text-sm font-semibold text-ink disabled:opacity-50"
            >
              Sebelumnya
            </button>
            <button
              type="button"
              onClick={() => setPage(Math.min(totalPages, page + 1))}
              disabled={page >= totalPages}
              className="min-h-[44px] rounded-btn bg-trex-forest px-4 text-sm font-semibold text-white shadow-sheen hover:bg-trex-deep disabled:opacity-50"
            >
              Selanjutnya
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
