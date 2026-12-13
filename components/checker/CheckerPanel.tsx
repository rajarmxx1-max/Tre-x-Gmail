'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { AlertCircle, History, RefreshCw, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { CHECK_MAX, checkEmails, type CheckResponse } from '@/lib/checker';
import { formatDateTime } from '@/lib/format';

const LABEL: Record<string, string> = {
  live: 'Live',
  verify: 'Perlu verifikasi',
  unregistered: 'Tidak terdaftar',
  disabled: 'Nonaktif',
  failed: 'Gagal dicek',
  unknown: 'Belum pasti',
};

const HISTORY_KEY = 'trex_checker_history_v1';
const HISTORY_MAX = 5;

type HistoryItem = { at: string; total: number; live: number; rejected: number; sample: string[] };

function parse(text: string): string[] {
  return [
    ...new Set(
      text
        .split(/[\s,;]+/)
        .map((s) => s.trim().toLowerCase())
        .filter((s) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s)),
    ),
  ];
}

function readHistory(): HistoryItem[] {
  try {
    const raw = localStorage.getItem(HISTORY_KEY);
    if (!raw) return [];
    const parsed: unknown = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.filter((row): row is HistoryItem => {
      if (!row || typeof row !== 'object') return false;
      const r = row as Partial<HistoryItem>;
      return typeof r.at === 'string' && typeof r.total === 'number' && Array.isArray(r.sample);
    });
  } catch {
    return [];
  }
}

/** Panel cek email. Dipakai member dan admin (Check Live). */
export function CheckerPanel({ admin = false }: { admin?: boolean }) {
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<CheckResponse | null>(null);
  const [history, setHistory] = useState<HistoryItem[]>([]);
  const emails = useMemo(() => parse(text), [text]);

  useEffect(() => {
    setHistory(readHistory());
  }, []);

  async function run() {
    setError(null);
    setResult(null);
    if (emails.length === 0) return setError('Masukkan minimal satu email yang valid.');
    if (emails.length > CHECK_MAX) return setError(`Maksimal ${CHECK_MAX} email per permintaan.`);
    setBusy(true);
    try {
      const response = await checkEmails(emails);
      setResult(response);
      if (!admin) {
        const next: HistoryItem[] = [
          {
            at: new Date().toISOString(),
            total: response.total,
            live: response.live.length,
            rejected: response.reject.length,
            sample: emails.slice(0, 3),
          },
          ...readHistory(),
        ].slice(0, HISTORY_MAX);
        setHistory(next);
        try {
          localStorage.setItem(HISTORY_KEY, JSON.stringify(next));
        } catch {
          /* penyimpanan penuh atau diblokir: riwayat cukup di memori */
        }
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Cek email gagal. Coba lagi.');
    } finally {
      setBusy(false);
    }
  }

  const clearHistory = useCallback(() => {
    setHistory([]);
    try {
      localStorage.removeItem(HISTORY_KEY);
    } catch {
      /* abaikan */
    }
  }, []);

  return (
    <div className="space-y-6">
      <Card className="space-y-4">
        <div className="space-y-1.5">
          <label htmlFor="checker" className="block text-sm font-medium text-ink">
            Daftar email
          </label>
          <textarea
            id="checker"
            rows={9}
            value={text}
            onChange={(e) => setText(e.target.value)}
            placeholder={'satu@email.com\ndua@email.com'}
            className="w-full resize-y rounded-input border border-line bg-surface p-4 font-mono text-[14px] leading-relaxed text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          />
          <p className="text-sm text-ink-soft" aria-live="polite">
            {emails.length} email valid (maksimal {CHECK_MAX}).
          </p>
        </div>
        {error && (
          <div role="alert" className="rounded-card glass-tint-red p-4">
            <p className="flex items-center gap-2 text-sm font-semibold text-danger">
              <AlertCircle className="size-4 shrink-0" />
              {error}
            </p>
            <Button variant="outline" size="sm" className="mt-3" onClick={run} disabled={busy} icon={<RefreshCw className="size-4" />}>
              Coba lagi
            </Button>
          </div>
        )}
        <Button type="button" onClick={run} loading={busy} disabled={emails.length === 0}>
          Cek status email
        </Button>
        {!admin && (
          <p className="text-xs text-ink-soft">
            Hasil Live disimpan 7 hari. Status "belum pasti" selalu dicek ulang dan tidak dianggap tidak terdaftar.
          </p>
        )}
      </Card>

      {busy && (
        <div className="space-y-3" aria-busy="true" aria-live="polite">
          <span className="sr-only">Memeriksa email…</span>
          <Skeleton className="h-24 w-full" />
          <Skeleton className="h-48 w-full" />
        </div>
      )}

      {result && !busy && (
        <Card className="space-y-4">
          {result.meta.warning && (
            <p className="rounded-input border border-trex-amber/40 bg-trex-amber/15 p-3 text-sm font-medium text-ink">
              {result.meta.warning}
            </p>
          )}
          <dl className="grid grid-cols-2 gap-4 sm:grid-cols-4">
            <Stat label="Total" value={result.total} />
            <Stat label="Live" value={result.live.length} />
            <Stat label="Ditolak" value={result.reject.length} />
            <Stat label="Cek ulang" value={result.recheck.length} />
          </dl>
          <p className="text-xs text-ink-soft">
            {result.meta.cached} dari cache, {result.meta.checked} dicek ulang,{' '}
            {Math.round(result.meta.durationMs / 100) / 10} detik.
          </p>

          <div className="grid gap-5 md:grid-cols-2">
            <div>
              <h3 className="font-semibold text-ink">Live ({result.live.length})</h3>
              <ul className="mt-2 space-y-1 break-all font-mono text-sm text-ink-soft">
                {result.live.length === 0 ? (
                  <li className="font-body text-ink-soft">Tidak ada.</li>
                ) : (
                  result.live.map((e) => <li key={e}>{e}</li>)
                )}
              </ul>
            </div>
            <div>
              <h3 className="font-semibold text-ink">Tidak live ({result.reject.length})</h3>
              <ul className="mt-2 space-y-1 break-all text-sm text-ink-soft">
                {result.reject.length === 0 ? (
                  <li>Tidak ada.</li>
                ) : (
                  result.reject.map((r) => (
                    <li key={r.email}>
                      <span className="font-mono">{r.email}</span> · {LABEL[r.status] ?? r.status}
                    </li>
                  ))
                )}
              </ul>
            </div>
            {result.recheck.length > 0 && (
              <div className="md:col-span-2">
                <h3 className="font-semibold text-ink">Perlu dicek ulang ({result.recheck.length})</h3>
                <ul className="mt-2 space-y-1 break-all font-mono text-sm text-ink-soft">
                  {result.recheck.map((e) => (
                    <li key={e}>{e}</li>
                  ))}
                </ul>
              </div>
            )}
          </div>
        </Card>
      )}

      {!admin && (
        <Card>
          <div className="flex flex-wrap items-center justify-between gap-3">
            <h2 className="flex items-center gap-2 font-display text-lg font-bold text-ink">
              <History className="size-4 text-trex-forest" />
              Riwayat pengecekan
            </h2>
            {history.length > 0 && (
              <Button variant="ghost" size="sm" onClick={clearHistory} icon={<Trash2 className="size-4" />}>
                Bersihkan
              </Button>
            )}
          </div>
          {history.length === 0 ? (
            <p className="mt-3 text-sm text-ink-soft">
              Belum ada pengecekan di perangkat ini. Hasil terakhir akan muncul di sini.
            </p>
          ) : (
            <ul className="mt-3 divide-y divide-line/50">
              {history.map((h) => (
                <li key={`${h.at}-${h.sample.join(',')}`} className="py-3">
                  <p className="text-sm text-ink">
                    {h.total} email · <span className="font-semibold">{h.live} live</span> · {h.rejected} tidak live
                  </p>
                  <p className="mt-0.5 break-all font-mono text-xs text-ink-soft">{h.sample.join(', ')}</p>
                  <p className="mt-0.5 text-xs text-ink-soft">{formatDateTime(h.at)}</p>
                </li>
              ))}
            </ul>
          )}
        </Card>
      )}
    </div>
  );
}

function Stat({ label, value }: { label: string; value: number }) {
  return (
    <div>
      <dt className="text-sm text-ink-soft">{label}</dt>
      <dd className="mt-1 font-display text-3xl font-bold tabular-nums text-ink">{value}</dd>
    </div>
  );
}
