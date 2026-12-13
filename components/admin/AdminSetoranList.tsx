'use client';

import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, Check, Clock, Layers, Loader2, Search, X } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Input } from '@/components/ui/Input';
import { Sheet } from '@/components/ui/Sheet';
import { Skeleton } from '@/components/ui/Skeleton';
import { useToast } from '@/components/ui/Toast';
import { adminApi } from '@/lib/admin-api';
import { formatDateTime, formatRupiah } from '@/lib/format';
import { easeTide } from '@/lib/motion';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

interface SubmissionRow {
  id: string;
  user_email: string;
  username: string;
  email: string;
  type: 'gmail' | 'captcha';
  price: number;
  status: string;
  reason: string | null;
  date_label: string | null;
  created_at: string;
  approved_amount: number | null;
}

type PendingAction = { kind: 'accept' | 'reject'; row: SubmissionRow } | null;

const PAGE_SIZE = 15;
const COLS = 'id,user_email,username,email,type,price,status,reason,date_label,created_at,approved_amount';
const REASON_MIN = 3;
const REASON_MAX = 500;

const TYPE_LABEL: Record<string, string> = { gmail: 'Room Khusus', captcha: 'Captcha' };

const STATUS_VIEW: Record<string, { label: string; cls: string; icon: typeof Clock }> = {
  pending: { label: 'Menunggu', cls: 'bg-trex-amber/20 text-ink ring-1 ring-trex-amber/45', icon: Clock },
  tersedia: { label: 'Diproses', cls: 'bg-trex-fern/15 text-ink ring-1 ring-trex-fern/40', icon: Clock },
  belum_distor: { label: 'Diproses', cls: 'bg-trex-fern/15 text-ink ring-1 ring-trex-fern/40', icon: Clock },
  di_cek: { label: 'Di cek', cls: 'bg-trex-fern/15 text-ink ring-1 ring-trex-fern/40', icon: Clock },
  diterima: { label: 'Disetujui', cls: 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35', icon: Check },
  selesai: {
    label: 'Gmail Sudah Masuk Ke Dalam Batch',
    cls: 'bg-trex-lime/25 text-trex-deep ring-1 ring-trex-fern/35',
    icon: Layers,
  },
  ditolak: { label: 'Ditolak', cls: 'bg-trex-blush text-danger ring-1 ring-trex-blush-line', icon: X },
  return: { label: 'Dikembalikan', cls: 'bg-trex-blush text-danger ring-1 ring-trex-blush-line', icon: X },
};

/** Buang karakter yang punya arti khusus di PostgREST / wildcard ILIKE. */
function cleanQuery(raw: string): string {
  return raw.replace(/[%,()*"'\\]/g, ' ').replace(/\s+/g, ' ').trim();
}

export function AdminSetoranList() {
  const toast = useToast();
  const reduce = useReducedMotion();

  const [rows, setRows] = useState<SubmissionRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [filterStatus, setFilterStatus] = useState('all');
  const [filterType, setFilterType] = useState('all');
  const [searchInput, setSearchInput] = useState('');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [totalCount, setTotalCount] = useState(0);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [pending, setPending] = useState<PendingAction>(null);
  const [reason, setReason] = useState('');
  const [reasonError, setReasonError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      let query = supabase
        .from('submissions')
        .select(COLS, { count: 'exact' })
        .order('created_at', { ascending: false });

      if (filterStatus !== 'all') query = query.eq('status', filterStatus);
      if (filterType !== 'all') query = query.eq('type', filterType);
      if (search) query = query.ilike('email', `%${search}%`);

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
  }, [filterStatus, filterType, search, page]);

  useEffect(() => {
    load();
  }, [load]);

  function submitSearch(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setSearch(cleanQuery(searchInput));
    setPage(1);
  }

  function closeSheet() {
    if (busyId) return;
    setPending(null);
    setReason('');
    setReasonError(null);
  }

  async function confirm() {
    if (!pending) return;
    const { kind, row } = pending;

    if (kind === 'reject') {
      const trimmed = reason.trim();
      if (trimmed.length < REASON_MIN) {
        setReasonError(`Alasan penolakan minimal ${REASON_MIN} karakter agar member tahu apa yang salah.`);
        return;
      }
    }

    setBusyId(row.id);
    setReasonError(null);
    setError(null);
    try {
      if (kind === 'accept') {
        const res = await adminApi.accept([row.id]);
        if (res && res.completed === 0) {
          throw new Error('Setoran tidak berubah. Mungkin sudah diproses admin lain.');
        }
        toast('Setoran disetujui, saldo member bertambah.', 'ok');
      } else {
        const res = await adminApi.reject([row.id], reason.trim().slice(0, REASON_MAX));
        if (res && res.completed === 0) {
          throw new Error('Setoran tidak berubah. Mungkin sudah diproses admin lain.');
        }
        toast('Setoran ditolak dan alasan tersimpan.', 'ok');
      }
      setPending(null);
      setReason('');
      await load();
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusyId(null);
    }
  }

  const totalPages = Math.max(1, Math.ceil(totalCount / PAGE_SIZE));

  return (
    <div className="space-y-6">
      {error && (
        <div className="space-y-3">
          <p role="alert" className="flex items-center gap-2 rounded-card glass-tint-red p-4 text-sm font-medium text-danger">
            <AlertCircle className="size-4 shrink-0" aria-hidden />
            {error}
          </p>
          <Button type="button" variant="outline" size="sm" onClick={load}>
            Coba lagi
          </Button>
        </div>
      )}

      <Card className="space-y-4">
        <form onSubmit={submitSearch} className="flex flex-col gap-3 sm:flex-row sm:items-end">
          <div className="flex-1">
            <Input
              label="Cari email setoran"
              value={searchInput}
              onChange={(e) => setSearchInput(e.target.value)}
              placeholder="nama@gmail.com"
              hint="Cocok sebagian pada kolom email setoran."
            />
          </div>
          <Button type="submit" icon={<Search className="size-4" aria-hidden />} className="sm:mb-[26px]">
            Cari
          </Button>
          {search && (
            <Button
              type="button"
              variant="outline"
              className="sm:mb-[26px]"
              onClick={() => {
                setSearchInput('');
                setSearch('');
                setPage(1);
              }}
            >
              Hapus filter
            </Button>
          )}
        </form>

        <div className="grid gap-3 sm:grid-cols-2">
          <div>
            <label htmlFor="admin-filter-status" className="mb-1.5 block text-sm font-semibold text-ink">
              Status
            </label>
            <select
              id="admin-filter-status"
              value={filterStatus}
              onChange={(e) => {
                setFilterStatus(e.target.value);
                setPage(1);
              }}
              className="min-h-[48px] w-full rounded-input glass-strong px-3 text-sm text-ink outline-none transition-[border-color,box-shadow] duration-300 ease-tide focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.45)]"
            >
              <option value="all">Semua status</option>
              <option value="pending">Menunggu</option>
              <option value="di_cek">Di cek</option>
              <option value="diterima">Disetujui</option>
              <option value="selesai">Gmail sudah masuk batch</option>
              <option value="return">Dikembalikan</option>
              <option value="ditolak">Ditolak</option>
            </select>
          </div>

          <div>
            <label htmlFor="admin-filter-tipe" className="mb-1.5 block text-sm font-semibold text-ink">
              Jenis room
            </label>
            <select
              id="admin-filter-tipe"
              value={filterType}
              onChange={(e) => {
                setFilterType(e.target.value);
                setPage(1);
              }}
              className="min-h-[48px] w-full rounded-input glass-strong px-3 text-sm text-ink outline-none transition-[border-color,box-shadow] duration-300 ease-tide focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.45)]"
            >
              <option value="all">Semua jenis</option>
              <option value="gmail">Room Khusus</option>
              <option value="captcha">Captcha</option>
            </select>
          </div>
        </div>

        <p className="text-sm text-ink-soft" aria-live="polite">
          {loading ? 'Memuat setoran…' : `${totalCount.toLocaleString('id-ID')} setoran cocok dengan filter ini.`}
        </p>
      </Card>

      {loading ? (
        <div className="space-y-3" aria-busy>
          <span className="sr-only">Memuat setoran…</span>
          {[0, 1, 2, 3, 4].map((i) => (
            <Skeleton key={i} className="h-16 w-full" />
          ))}
        </div>
      ) : rows.length === 0 ? (
        <Card>
          <div className="flex flex-col items-center gap-2 py-6 text-center">
            <Loader2 className="size-5 text-ink-soft" aria-hidden />
            <p className="font-semibold text-ink">Tidak ada setoran yang cocok</p>
            <p className="max-w-md text-sm text-ink-soft">
              Ubah status, jenis room, atau kata kunci email untuk melihat setoran lain.
            </p>
          </div>
        </Card>
      ) : (
        <div className="overflow-x-auto rounded-card glass">
          <table className="w-full min-w-[900px] border-collapse text-sm">
            <caption className="sr-only">Daftar setoran Gmail dan Captcha yang masuk</caption>
            <thead>
              <tr className="border-b border-line text-left">
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Email setoran
                </th>
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Member
                </th>
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Room
                </th>
                <th scope="col" className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Nilai
                </th>
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Status
                </th>
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Waktu
                </th>
                <th scope="col" className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Aksi
                </th>
              </tr>
            </thead>
            <tbody>
              {rows.map((row, idx) => {
                const status = STATUS_VIEW[row.status] ?? { label: row.status, cls: 'glass text-ink', icon: Clock };
                const StatusIcon = status.icon;
                const busy = busyId === row.id;
                return (
                  <motion.tr
                    key={row.id}
                    initial={reduce ? false : { opacity: 0, y: 8 }}
                    animate={{ opacity: 1, y: 0 }}
                    transition={{ delay: Math.min(idx * 0.02, 0.3), duration: 0.35, ease: easeTide }}
                    className="border-b border-line/60 align-top last:border-b-0"
                  >
                    <td className="px-4 py-4">
                      <p className="break-all font-semibold text-ink">{row.email}</p>
                      {row.reason && (
                        <p className="mt-1 max-w-xs break-words text-xs text-ink-soft">
                          <span className="font-semibold text-ink">Alasan:</span> {row.reason}
                        </p>
                      )}
                    </td>
                    <td className="px-4 py-4">
                      <p className="break-all text-ink">{row.username || 'member'}</p>
                      <p className="break-all text-xs text-ink-soft">{row.user_email || '-'}</p>
                    </td>
                    <td className="px-4 py-4 text-ink">{TYPE_LABEL[row.type] ?? row.type}</td>
                    <td className="px-4 py-4 text-right font-semibold tabular-nums text-ink">
                      {formatRupiah(row.approved_amount ?? row.price)}
                    </td>
                    <td className="px-4 py-4">
                      <span className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-semibold ${status.cls}`}>
                        <StatusIcon className="size-3.5 shrink-0" aria-hidden />
                        {status.label}
                      </span>
                    </td>
                    <td className="px-4 py-4 text-xs text-ink-soft">
                      {formatDateTime(row.created_at)}
                      {row.date_label && <p className="mt-0.5">Label: {row.date_label}</p>}
                    </td>
                    <td className="px-4 py-4">
                      {row.status === 'pending' ? (
                        <div className="flex justify-end gap-2">
                          <Button
                            type="button"
                            size="sm"
                            disabled={busy}
                            onClick={() => setPending({ kind: 'accept', row })}
                          >
                            Terima
                          </Button>
                          <Button
                            type="button"
                            size="sm"
                            variant="danger"
                            disabled={busy}
                            onClick={() => {
                              setReason('');
                              setReasonError(null);
                              setPending({ kind: 'reject', row });
                            }}
                          >
                            Tolak
                          </Button>
                        </div>
                      ) : (
                        <p className="text-right text-xs text-ink-soft">Sudah diproses</p>
                      )}
                    </td>
                  </motion.tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}

      {!loading && totalPages > 1 && (
        <div className="flex flex-wrap items-center justify-between gap-3">
          <p className="text-sm text-ink-soft">
            Halaman {page} dari {totalPages} · {totalCount.toLocaleString('id-ID')} setoran
          </p>
          <div className="flex gap-2">
            <Button type="button" variant="outline" size="sm" disabled={page === 1} onClick={() => setPage(page - 1)}>
              Sebelumnya
            </Button>
            <Button
              type="button"
              variant="outline"
              size="sm"
              disabled={page >= totalPages}
              onClick={() => setPage(page + 1)}
            >
              Selanjutnya
            </Button>
          </div>
        </div>
      )}

      <Sheet
        open={pending !== null}
        onClose={closeSheet}
        title={pending?.kind === 'accept' ? 'Terima setoran?' : 'Tolak setoran?'}
      >
        {pending && (
          <div className="space-y-4 pb-2">
            <div className="rounded-btn glass-strong p-4">
              <p className="break-all font-semibold text-ink">{pending.row.email}</p>
              <p className="mt-1 text-sm text-ink-soft">
                {TYPE_LABEL[pending.row.type] ?? pending.row.type} · {pending.row.username || pending.row.user_email || 'member'} ·{' '}
                {formatRupiah(pending.row.approved_amount ?? pending.row.price)}
              </p>
            </div>

            {pending.kind === 'accept' ? (
              <p className="text-sm leading-relaxed text-ink-soft">
                Setoran akan berstatus <span className="font-semibold text-ink">diterima</span> dan nilai setoran
                ditambahkan ke saldo member. Tindakan ini langsung mengubah saldo.
              </p>
            ) : (
              <div className="space-y-1.5">
                <label htmlFor="reject-reason" className="text-sm font-semibold text-ink">
                  Alasan penolakan
                </label>
                <textarea
                  id="reject-reason"
                  rows={4}
                  value={reason}
                  onChange={(e) => {
                    setReason(e.target.value);
                    setReasonError(null);
                  }}
                  maxLength={REASON_MAX}
                  aria-invalid={reasonError ? true : undefined}
                  aria-describedby={reasonError ? 'reject-reason-err' : 'reject-reason-hint'}
                  placeholder="Contoh: password Gmail salah, coba setor ulang."
                  className="w-full resize-y rounded-input glass-strong p-4 text-[15px] leading-relaxed text-ink outline-none transition-[border-color,box-shadow] duration-300 ease-tide placeholder:text-ink-soft/70 focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.45)]"
                />
                {reasonError ? (
                  <p id="reject-reason-err" role="alert" className="text-sm font-medium text-danger">
                    {reasonError}
                  </p>
                ) : (
                  <p id="reject-reason-hint" className="text-sm text-ink-soft">
                    Alasan tampil di riwayat member. Minimal {REASON_MIN} karakter, maksimal {REASON_MAX}.
                  </p>
                )}
              </div>
            )}

            <div className="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
              <Button type="button" variant="outline" onClick={closeSheet} disabled={!!busyId}>
                Batal
              </Button>
              <Button
                type="button"
                variant={pending.kind === 'accept' ? 'primary' : 'danger'}
                loading={busyId === pending.row.id}
                onClick={confirm}
              >
                {pending.kind === 'accept' ? 'Ya, terima setoran' : 'Ya, tolak setoran'}
              </Button>
            </div>
          </div>
        )}
      </Sheet>
    </div>
  );
}
