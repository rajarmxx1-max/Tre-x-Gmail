'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, AlertTriangle, CheckCircle2, Clock, RefreshCw, XCircle } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Sheet } from '@/components/ui/Sheet';
import { Skeleton } from '@/components/ui/Skeleton';
import { adminApi } from '@/lib/admin-api';
import { formatDateTime, formatRupiah } from '@/lib/format';
import { easeTide } from '@/lib/motion';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

interface WithdrawalRow {
  id: string;
  user_email: string;
  username: string;
  destination: string;
  method: string;
  account_name: string;
  amount: number;
  status: string;
  date_label: string;
  created_at: string;
  processed_at: string | null;
}

type PendingAction = { kind: 'approve' | 'reject'; row: WithdrawalRow } | null;

const PAGE_SIZE = 15;
const COLS = 'id,user_email,username,destination,method,account_name,amount,status,date_label,created_at,processed_at';

/** Hanya 'Diproses Admin' yang menunggu tindakan; dua status lain sudah final. */
const OPEN_STATUS = 'Diproses Admin';

const STATUS_VIEW: Record<string, { label: string; cls: string; icon: typeof Clock }> = {
  [OPEN_STATUS]: {
    label: 'Diproses Admin',
    cls: 'bg-trex-amber/20 text-ink ring-1 ring-trex-amber/45',
    icon: Clock,
  },
  'Berhasil Cair': {
    label: 'Berhasil Cair',
    cls: 'bg-trex-fern/15 text-ink ring-1 ring-trex-fern/45',
    icon: CheckCircle2,
  },
  Ditolak: {
    label: 'Ditolak',
    cls: 'bg-trex-blush text-danger ring-1 ring-trex-blush-line',
    icon: XCircle,
  },
};

export function AdminWithdrawalList() {
  const reduce = useReducedMotion();
  const [rows, setRows] = useState<WithdrawalRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [filterStatus, setFilterStatus] = useState(OPEN_STATUS);
  const [page, setPage] = useState(1);
  const [totalCount, setTotalCount] = useState(0);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [pending, setPending] = useState<PendingAction>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      let query = supabase
        .from('withdrawals')
        .select(COLS, { count: 'exact' })
        .order('created_at', { ascending: false });

      if (filterStatus !== 'all') query = query.eq('status', filterStatus);

      const { data, count, error: err } = await query.range(
        (page - 1) * PAGE_SIZE,
        page * PAGE_SIZE - 1,
      );
      if (err) throw err;

      setRows((data ?? []) as WithdrawalRow[]);
      setTotalCount(count ?? 0);
    } catch (e) {
      setRows([]);
      setTotalCount(0);
      setError(toUserMessage(e));
    } finally {
      setLoading(false);
    }
  }, [filterStatus, page]);

  useEffect(() => {
    load();
  }, [load]);

  function closeSheet() {
    if (busyId) return;
    setPending(null);
  }

  async function confirm() {
    if (!pending) return;
    const { kind, row } = pending;
    setBusyId(row.id);
    setError(null);
    setNotice(null);
    try {
      if (kind === 'approve') await adminApi.approveWithdrawal(row.id);
      else await adminApi.rejectWithdrawal(row.id);
      setNotice(
        kind === 'approve'
          ? `Penarikan ${formatRupiah(row.amount)} disetujui. Saldo member sudah dipotong dan tercatat di buku saldo.`
          : `Penarikan ${formatRupiah(row.amount)} ditolak. Saldo member tidak berubah.`,
      );
      setPending(null);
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
      <div className="flex flex-wrap items-end justify-between gap-4">
        <div className="w-full sm:w-60">
          <label htmlFor="wd-filter-status" className="mb-1.5 block text-sm font-semibold text-ink">
            Status penarikan
          </label>
          <select
            id="wd-filter-status"
            value={filterStatus}
            onChange={(e) => {
              setFilterStatus(e.target.value);
              setPage(1);
            }}
            className="min-h-[48px] w-full rounded-input glass-strong px-3 text-sm text-ink outline-none transition-[border-color,box-shadow] duration-300 ease-tide focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.45)]"
          >
            <option value="all">Semua status</option>
            <option value={OPEN_STATUS}>Diproses Admin</option>
            <option value="Berhasil Cair">Berhasil Cair</option>
            <option value="Ditolak">Ditolak</option>
          </select>
        </div>

        <Button type="button" variant="outline" size="sm" icon={<RefreshCw className="size-4" aria-hidden />} onClick={load}>
          Muat ulang
        </Button>
      </div>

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

      {notice && !error && (
        <p role="status" className="flex items-center gap-2 rounded-card glass-tint-green p-4 text-sm font-medium text-ink">
          <CheckCircle2 className="size-4 shrink-0" aria-hidden />
          {notice}
        </p>
      )}

      {loading ? (
        <div className="space-y-3" aria-busy>
          <span className="sr-only">Memuat penarikan…</span>
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} className="h-16 w-full" />
          ))}
        </div>
      ) : rows.length === 0 ? (
        <Card>
          <p className="text-center text-ink-soft">
            {filterStatus === 'all'
              ? 'Belum ada penarikan.'
              : 'Tidak ada penarikan dengan status ini.'}
          </p>
        </Card>
      ) : (
        <div className="overflow-x-auto rounded-card glass">
          <table className="w-full min-w-[880px] border-collapse text-sm">
            <caption className="sr-only">Antrean penarikan saldo member</caption>
            <thead>
              <tr className="border-b border-line text-left">
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Member
                </th>
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Tujuan
                </th>
                <th scope="col" className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Jumlah
                </th>
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Status
                </th>
                <th scope="col" className="px-4 py-3 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Waktu
                </th>
                <th scope="col" className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                  Tindakan
                </th>
              </tr>
            </thead>
            <tbody>
              {rows.map((wd, idx) => {
                const status = STATUS_VIEW[wd.status] ?? {
                  label: wd.status,
                  cls: 'glass text-ink',
                  icon: Clock,
                };
                const StatusIcon = status.icon;
                const busy = busyId === wd.id;
                return (
                  <motion.tr
                    key={wd.id}
                    initial={reduce ? false : { opacity: 0, y: 8 }}
                    animate={{ opacity: 1, y: 0 }}
                    transition={{ delay: Math.min(idx * 0.02, 0.3), duration: 0.35, ease: easeTide }}
                    className="border-b border-line/60 align-top last:border-b-0"
                  >
                    <td className="px-4 py-4">
                      <p className="break-all font-semibold text-ink">{wd.username || 'member'}</p>
                      <p className="break-all text-xs text-ink-soft">{wd.user_email}</p>
                    </td>
                    <td className="px-4 py-4">
                      <p className="font-medium text-ink">{wd.method}</p>
                      <p className="break-all text-xs tabular-nums text-ink-soft">{wd.destination}</p>
                      {wd.account_name && <p className="text-xs text-ink-soft">a.n. {wd.account_name}</p>}
                    </td>
                    <td className="px-4 py-4 text-right align-top font-semibold tabular-nums text-ink">
                      {formatRupiah(wd.amount)}
                    </td>
                    <td className="px-4 py-4">
                      <span className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-semibold ${status.cls}`}>
                        <StatusIcon className="size-3.5 shrink-0" aria-hidden />
                        {status.label}
                      </span>
                    </td>
                    <td className="px-4 py-4 text-xs text-ink-soft">
                      <p>
                        Diajukan
                        <br />
                        {formatDateTime(wd.created_at)}
                      </p>
                      {wd.processed_at && (
                        <p className="mt-1">
                          Diproses
                          <br />
                          {formatDateTime(wd.processed_at)}
                        </p>
                      )}
                    </td>
                    <td className="px-4 py-4">
                      {wd.status === OPEN_STATUS ? (
                        <div className="flex justify-end gap-2">
                          <Button
                            type="button"
                            size="sm"
                            disabled={busy}
                            onClick={() => {
                              setNotice(null);
                              setPending({ kind: 'approve', row: wd });
                            }}
                          >
                            Setujui
                          </Button>
                          <Button
                            type="button"
                            size="sm"
                            variant="danger"
                            disabled={busy}
                            onClick={() => {
                              setNotice(null);
                              setPending({ kind: 'reject', row: wd });
                            }}
                          >
                            Tolak
                          </Button>
                        </div>
                      ) : (
                        <p className="text-right text-xs text-ink-soft">Selesai</p>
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
            Halaman {page} dari {totalPages} · {totalCount.toLocaleString('id-ID')} penarikan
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
        title={pending?.kind === 'approve' ? 'Setujui penarikan?' : 'Tolak penarikan?'}
      >
        {pending && (
          <div className="space-y-4 pb-2">
            <div className="rounded-btn glass-strong p-4">
              <p className="font-semibold text-ink">
                {pending.row.method} · {formatRupiah(pending.row.amount)}
              </p>
              <p className="mt-1 break-all text-sm text-ink-soft">
                {pending.row.destination}
                {pending.row.account_name ? ` · a.n. ${pending.row.account_name}` : ''}
              </p>
              <p className="mt-1 break-all text-xs text-ink-soft">
                {pending.row.username || 'member'} · {pending.row.user_email}
              </p>
            </div>

            {pending.kind === 'approve' ? (
              <div className="space-y-2 rounded-btn glass-tint-red p-4">
                <p className="flex items-center gap-2 text-sm font-semibold text-danger">
                  <AlertTriangle className="size-4 shrink-0" aria-hidden />
                  Saldo member akan dipotong sekarang
                </p>
                <p className="text-sm leading-relaxed text-ink">
                  Menyetujui penarikan {formatRupiah(pending.row.amount)} mengurangi saldo member sebesar nilai itu dan
                  mencatatnya di buku saldo. Pastikan dana sudah benar-benar kamu kirim ke rekening tujuan. Tindakan ini
                  tidak bisa dibatalkan dari sini.
                </p>
              </div>
            ) : (
              <p className="text-sm leading-relaxed text-ink-soft">
                Penarikan akan berstatus <span className="font-semibold text-ink">Ditolak</span>. Saldo member tidak
                berubah, dan permintaan ini tidak bisa diproses ulang.
              </p>
            )}

            <div className="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
              <Button type="button" variant="outline" onClick={closeSheet} disabled={!!busyId}>
                Batal
              </Button>
              <Button
                type="button"
                variant={pending.kind === 'approve' ? 'primary' : 'danger'}
                loading={busyId === pending.row.id}
                onClick={confirm}
              >
                {pending.kind === 'approve' ? 'Ya, saldo sudah dikirim' : 'Ya, tolak penarikan'}
              </Button>
            </div>
          </div>
        )}
      </Sheet>
    </div>
  );
}
