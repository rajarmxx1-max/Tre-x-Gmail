'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, BarChart3, CheckCircle2, Clock, Inbox, RefreshCw, Wallet, XCircle } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { formatRupiah } from '@/lib/format';
import { easeTide } from '@/lib/motion';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

type SubmissionLite = {
  created_at: string;
  type: string;
  status: string;
  price: number;
  approved_amount: number | null;
};

type WithdrawalLite = {
  created_at: string;
  status: string;
  amount: number;
};

type DayBucket = {
  key: string;
  label: string;
  submissions: number;
  accepted: number;
  rejected: number;
  acceptedAmount: number;
  withdrawals: number;
  paidWithdrawals: number;
  paidAmount: number;
};

type Summary = {
  totalSubmissions: number;
  accepted: number;
  rejected: number;
  pending: number;
  acceptedAmount: number;
  gmailSubmissions: number;
  captchaSubmissions: number;
  totalWithdrawals: number;
  paidWithdrawals: number;
  paidAmount: number;
  truncated: boolean;
};

const RANGES = [
  { days: 7, label: '7 hari' },
  { days: 30, label: '30 hari' },
  { days: 90, label: '90 hari' },
] as const;

const PAGE_ROWS = 1000;
/** Batas aman pengambilan baris: 20 halaman = 20.000 baris per tabel. */
const MAX_PAGES = 20;
const DAY_MS = 86_400_000;

function wibDayKey(date: Date): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Jakarta' }).format(date);
}

function dayLabel(key: string): string {
  const d = new Date(`${key}T00:00:00+07:00`);
  return new Intl.DateTimeFormat('id-ID', {
    timeZone: 'Asia/Jakarta',
    day: '2-digit',
    month: 'short',
  }).format(d);
}

function longDayLabel(key: string): string {
  const d = new Date(`${key}T00:00:00+07:00`);
  return new Intl.DateTimeFormat('id-ID', {
    timeZone: 'Asia/Jakarta',
    weekday: 'long',
    day: '2-digit',
    month: 'long',
    year: 'numeric',
  }).format(d);
}

async function fetchWindow<T>(table: 'submissions' | 'withdrawals', columns: string, sinceIso: string) {
  const rows: T[] = [];
  let truncated = false;
  for (let page = 0; page < MAX_PAGES; page += 1) {
    const { data, error } = await supabase
      .from(table)
      .select(columns)
      .gte('created_at', sinceIso)
      .order('created_at', { ascending: true })
      .range(page * PAGE_ROWS, page * PAGE_ROWS + PAGE_ROWS - 1);
    if (error) throw error;
    const chunk = (data ?? []) as unknown as T[];
    rows.push(...chunk);
    if (chunk.length < PAGE_ROWS) return { rows, truncated };
    if (page === MAX_PAGES - 1) truncated = true;
  }
  return { rows, truncated };
}

function buildBuckets(days: number): DayBucket[] {
  const now = Date.now();
  const buckets: DayBucket[] = [];
  for (let i = days - 1; i >= 0; i -= 1) {
    const key = wibDayKey(new Date(now - i * DAY_MS));
    buckets.push({
      key,
      label: dayLabel(key),
      submissions: 0,
      accepted: 0,
      rejected: 0,
      acceptedAmount: 0,
      withdrawals: 0,
      paidWithdrawals: 0,
      paidAmount: 0,
    });
  }
  return buckets;
}

const EMPTY_SUMMARY: Summary = {
  totalSubmissions: 0,
  accepted: 0,
  rejected: 0,
  pending: 0,
  acceptedAmount: 0,
  gmailSubmissions: 0,
  captchaSubmissions: 0,
  totalWithdrawals: 0,
  paidWithdrawals: 0,
  paidAmount: 0,
  truncated: false,
};

/** Batang grafik. Tinggi relatif, bukan angka karangan: kosong = 0. */
function BarChart({
  title,
  description,
  series,
  emptyText,
}: {
  title: string;
  description: string;
  series: Array<{ key: string; label: string; value: number; caption: string }>;
  emptyText: string;
}) {
  const reduce = useReducedMotion();
  const max = Math.max(...series.map((s) => s.value), 0);
  const total = series.reduce((sum, s) => sum + s.value, 0);
  const showEvery = series.length > 60 ? 15 : series.length > 14 ? 5 : 1;

  return (
    <Card className="space-y-4">
      <div>
        <h2 className="flex items-center gap-2 font-display text-lg font-bold tracking-tight text-ink">
          <BarChart3 className="size-4 text-trex-forest dark:text-trex-lime" aria-hidden />
          {title}
        </h2>
        <p className="mt-1 text-sm text-ink-soft">{description}</p>
      </div>

      {total === 0 ? (
        <p className="rounded-btn glass-strong p-4 text-sm text-ink-soft">{emptyText}</p>
      ) : (
        <>
          <div className="flex h-40 items-end gap-[3px]" role="img" aria-label={`${title}: ${total} kejadian`}>
            {series.map((point, idx) => {
              const ratio = max > 0 ? point.value / max : 0;
              return (
                <div key={point.key} className="group relative flex h-full flex-1 items-end">
                  <motion.div
                    title={`${point.label}: ${point.value} · ${point.caption}`}
                    initial={reduce ? false : { scaleY: 0 }}
                    animate={{ scaleY: 1 }}
                    transition={{ duration: 0.6, ease: easeTide, delay: Math.min(idx * 0.012, 0.5) }}
                    style={{
                      height: `${Math.max(ratio * 100, point.value > 0 ? 4 : 0)}%`,
                      transformOrigin: 'bottom',
                    }}
                    className={`w-full rounded-t-[4px] ${
                      point.value > 0 ? 'bg-trex-forest dark:bg-trex-fern' : 'bg-line/40'
                    }`}
                  />
                </div>
              );
            })}
          </div>
          <div className="flex gap-[3px]" aria-hidden>
            {series.map((point, idx) => (
              <span key={point.key} className="flex-1 truncate text-center text-[10px] text-ink-soft">
                {idx % showEvery === 0 ? point.label : ''}
              </span>
            ))}
          </div>
        </>
      )}
    </Card>
  );
}

function StatTile({
  label,
  value,
  hint,
  tone = 'default',
  icon: Icon,
}: {
  label: string;
  value: string;
  hint: string;
  tone?: 'default' | 'ok' | 'danger';
  icon: typeof Inbox;
}) {
  const toneCls =
    tone === 'ok'
      ? 'bg-trex-fern/15 text-trex-forest dark:text-trex-lime'
      : tone === 'danger'
        ? 'bg-trex-blush text-danger'
        : 'bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime';
  return (
    <Card>
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <p className="text-[11px] font-semibold uppercase tracking-[0.16em] text-ink-soft">{label}</p>
          <p className="mt-2 break-words font-display text-2xl font-bold tabular-nums text-ink">{value}</p>
          <p className="mt-1 text-xs text-ink-soft">{hint}</p>
        </div>
        <span aria-hidden className={`grid size-10 shrink-0 place-items-center rounded-btn ${toneCls}`}>
          <Icon className="size-5" />
        </span>
      </div>
    </Card>
  );
}

export function AdminAnalyticsDashboard() {
  const [days, setDays] = useState<number>(30);
  const [buckets, setBuckets] = useState<DayBucket[]>([]);
  const [summary, setSummary] = useState<Summary>(EMPTY_SUMMARY);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      // Bucket dibangun lebih dulu supaya batas bawah query sama persis dengan hari pertama grafik.
      const next = buildBuckets(days);
      const sinceIso = new Date(`${next[0].key}T00:00:00+07:00`).toISOString();

      const [subsRes, wdsRes] = await Promise.all([
        fetchWindow<SubmissionLite>('submissions', 'created_at,type,status,price,approved_amount', sinceIso),
        fetchWindow<WithdrawalLite>('withdrawals', 'created_at,status,amount', sinceIso),
      ]);

      const byKey = new Map(next.map((b) => [b.key, b]));
      const nextSummary: Summary = { ...EMPTY_SUMMARY, truncated: subsRes.truncated || wdsRes.truncated };

      for (const row of subsRes.rows) {
        nextSummary.totalSubmissions += 1;
        if (row.type === 'captcha') nextSummary.captchaSubmissions += 1;
        else nextSummary.gmailSubmissions += 1;

        const bucket = byKey.get(wibDayKey(new Date(row.created_at)));
        if (bucket) bucket.submissions += 1;

        if (row.status === 'diterima' || row.status === 'selesai') {
          const amount = Number(row.approved_amount ?? row.price ?? 0);
          nextSummary.accepted += 1;
          nextSummary.acceptedAmount += amount;
          if (bucket) {
            bucket.accepted += 1;
            bucket.acceptedAmount += amount;
          }
        } else if (row.status === 'ditolak') {
          nextSummary.rejected += 1;
          if (bucket) bucket.rejected += 1;
        } else {
          nextSummary.pending += 1;
        }
      }

      for (const row of wdsRes.rows) {
        nextSummary.totalWithdrawals += 1;
        const bucket = byKey.get(wibDayKey(new Date(row.created_at)));
        if (bucket) bucket.withdrawals += 1;
        if (row.status === 'Berhasil Cair') {
          const amount = Number(row.amount ?? 0);
          nextSummary.paidWithdrawals += 1;
          nextSummary.paidAmount += amount;
          if (bucket) {
            bucket.paidWithdrawals += 1;
            bucket.paidAmount += amount;
          }
        }
      }

      setBuckets(next);
      setSummary(nextSummary);
    } catch (e) {
      setError(toUserMessage(e));
      setBuckets([]);
      setSummary(EMPTY_SUMMARY);
    } finally {
      setLoading(false);
    }
  }, [days]);

  useEffect(() => {
    load();
  }, [load]);

  const submissionSeries = useMemo(
    () =>
      buckets.map((b) => ({
        key: b.key,
        label: b.label,
        value: b.submissions,
        caption: `${b.accepted} disetujui, ${b.rejected} ditolak`,
      })),
    [buckets],
  );

  const withdrawalSeries = useMemo(
    () =>
      buckets.map((b) => ({
        key: b.key,
        label: b.label,
        value: b.withdrawals,
        caption: `${b.paidWithdrawals} cair ${formatRupiah(b.paidAmount)}`,
      })),
    [buckets],
  );

  const decided = summary.accepted + summary.rejected;
  const acceptRate = decided > 0 ? Math.round((summary.accepted / decided) * 100) : 0;
  const activeDays = buckets.filter((b) => b.submissions > 0).length;

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div
          role="group"
          aria-label="Rentang waktu"
          className="flex flex-wrap gap-1 rounded-btn glass p-1"
        >
          {RANGES.map((range) => {
            const on = days === range.days;
            return (
              <button
                key={range.days}
                type="button"
                aria-pressed={on}
                onClick={() => setDays(range.days)}
                className={`min-h-[40px] rounded-[10px] px-4 text-sm font-semibold transition-colors duration-300 ease-tide focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] ${
                  on ? 'bg-trex-forest text-white' : 'text-ink-soft hover:bg-trex-forest/10 hover:text-ink'
                }`}
              >
                {range.label}
              </button>
            );
          })}
        </div>

        <Button
          type="button"
          variant="outline"
          size="sm"
          loading={loading}
          icon={<RefreshCw className="size-4" aria-hidden />}
          onClick={load}
        >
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

      {loading ? (
        <div className="space-y-4" aria-busy>
          <span className="sr-only">Memuat data analytics…</span>
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {[0, 1, 2, 3].map((i) => (
              <Skeleton key={i} className="h-28 w-full" />
            ))}
          </div>
          <Skeleton className="h-64 w-full" />
        </div>
      ) : (
        <>
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            <StatTile
              label="Setoran masuk"
              value={summary.totalSubmissions.toLocaleString('id-ID')}
              hint={`${summary.gmailSubmissions.toLocaleString('id-ID')} Room Khusus · ${summary.captchaSubmissions.toLocaleString('id-ID')} Captcha`}
              icon={Inbox}
            />
            <StatTile
              label="Disetujui"
              value={summary.accepted.toLocaleString('id-ID')}
              hint={`Nilai ${formatRupiah(summary.acceptedAmount)} · ${acceptRate}% dari yang diputuskan`}
              tone="ok"
              icon={CheckCircle2}
            />
            <StatTile
              label="Menunggu diperiksa"
              value={summary.pending.toLocaleString('id-ID')}
              hint={`${summary.rejected.toLocaleString('id-ID')} setoran ditolak`}
              icon={Clock}
            />
            <StatTile
              label="Penarikan cair"
              value={summary.paidWithdrawals.toLocaleString('id-ID')}
              hint={`${formatRupiah(summary.paidAmount)} dari ${summary.totalWithdrawals.toLocaleString('id-ID')} permintaan`}
              tone="ok"
              icon={Wallet}
            />
          </div>

          {summary.truncated && (
            <p className="rounded-card glass-tint-red p-4 text-sm font-medium text-danger">
              Data melebihi 20.000 baris dan dipotong. Pilih rentang yang lebih pendek agar angka tepat.
            </p>
          )}

          <div className="grid gap-4 lg:grid-cols-2">
            <BarChart
              title="Setoran per hari"
              description={`Semua setoran yang masuk dalam ${days} hari terakhir, dihitung per hari WIB.`}
              series={submissionSeries}
              emptyText="Belum ada setoran pada rentang ini."
            />
            <BarChart
              title="Penarikan per hari"
              description="Permintaan penarikan per hari WIB, termasuk yang masih menunggu."
              series={withdrawalSeries}
              emptyText="Belum ada penarikan pada rentang ini."
            />
          </div>

          <Card className="space-y-4">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div>
                <h2 className="font-display text-lg font-bold tracking-tight text-ink">Rincian harian</h2>
                <p className="mt-1 text-sm text-ink-soft">
                  {activeDays} dari {days} hari memiliki setoran masuk. Angka diambil dari baris nyata, bukan rata-rata.
                </p>
              </div>
              <p className="rounded-full glass px-3 py-1 text-xs font-semibold text-ink-soft">
                Total {formatRupiah(summary.acceptedAmount)} disetujui
              </p>
            </div>

            <div className="overflow-x-auto">
              <table className="w-full min-w-[720px] border-collapse text-sm">
                <caption className="sr-only">Tren setoran dan penarikan per hari pada rentang terpilih</caption>
                <thead>
                  <tr className="border-b border-line text-left">
                    <th scope="col" className="px-3 py-2 text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                      Tanggal
                    </th>
                    <th scope="col" className="px-3 py-2 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                      Setoran
                    </th>
                    <th scope="col" className="px-3 py-2 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                      Disetujui
                    </th>
                    <th scope="col" className="px-3 py-2 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                      Ditolak
                    </th>
                    <th scope="col" className="px-3 py-2 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                      Nilai disetujui
                    </th>
                    <th scope="col" className="px-3 py-2 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                      Penarikan
                    </th>
                    <th scope="col" className="px-3 py-2 text-right text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-soft">
                      Cair
                    </th>
                  </tr>
                </thead>
                <tbody>
                  {[...buckets].reverse().map((b) => (
                    <tr key={b.key} className="border-b border-line/60 last:border-b-0">
                      <th scope="row" className="px-3 py-2 text-left font-medium text-ink">
                        {longDayLabel(b.key)}
                      </th>
                      <td className="px-3 py-2 text-right tabular-nums text-ink">{b.submissions}</td>
                      <td className="px-3 py-2 text-right tabular-nums text-ink">{b.accepted}</td>
                      <td className={`px-3 py-2 text-right tabular-nums ${b.rejected > 0 ? 'font-semibold text-danger' : 'text-ink'}`}>
                        {b.rejected}
                      </td>
                      <td className="px-3 py-2 text-right tabular-nums text-ink-soft">{formatRupiah(b.acceptedAmount)}</td>
                      <td className="px-3 py-2 text-right tabular-nums text-ink">{b.withdrawals}</td>
                      <td className="px-3 py-2 text-right tabular-nums text-ink-soft">{formatRupiah(b.paidAmount)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>

            {summary.rejected > 0 && (
              <p className="flex items-center gap-2 text-xs text-ink-soft">
                <XCircle className="size-3.5 shrink-0 text-danger" aria-hidden />
                Setoran ditolak tidak menambah nilai yang disetujui.
              </p>
            )}
          </Card>
        </>
      )}
    </div>
  );
}
