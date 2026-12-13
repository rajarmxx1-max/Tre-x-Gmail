'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { AlertCircle, CheckCircle2, ListChecks, RefreshCw, ScanLine } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { useFx } from '@/components/ui/ActionFx';
import { AuthNotice } from '@/components/auth/AuthNotice';
import { useSettings } from '@/hooks/useSettings';
import { formatDateTime, formatRupiah, wibLabel } from '@/lib/format';
import { parseEmailList } from '@/lib/gmail';
import { memberApi, type SubmitSummary } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';
import { statusLabel } from './RiwayatList';

const MAX = 5000;

type RecentRow = {
  id: string;
  email: string;
  status: string;
  price: number;
  approved_amount: number | null;
  created_at: string;
  reason: string | null;
};

function toneFor(status: string): string {
  if (status === 'diterima' || status === 'selesai') return 'bg-trex-lime/25 text-trex-deep ring-1 ring-trex-fern/35';
  if (status === 'ditolak' || status === 'return') return 'bg-trex-blush text-danger ring-1 ring-trex-blush-line';
  return 'bg-trex-sage/20 text-ink ring-1 ring-trex-sage/40';
}

/**
 * Form setor Room Captcha.
 * Nilai internal tetap 'captcha' (tipe setoran, roomCaptchaOpen, captchaPrice).
 */
export function SetorCaptchaForm() {
  const { settings, loaded, failed } = useSettings();

  const [labels, setLabels] = useState<string[] | null>(null);
  const [labelsError, setLabelsError] = useState<string | null>(null);
  const [maint, setMaint] = useState<{ on: boolean; message: string }>({ on: false, message: '' });
  const [password, setPassword] = useState('');
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<SubmitSummary | null>(null);
  const fx = useFx();
  useEffect(() => {
    fx.processing(busy, 'Mengirim setoran…');
    return () => fx.processing(false);
  }, [busy, fx]);

  const [recent, setRecent] = useState<RecentRow[] | null>(null);
  const [recentError, setRecentError] = useState<string | null>(null);
  const [recentBusy, setRecentBusy] = useState(true);

  const loadRooms = useCallback(async () => {
    setLabelsError(null);
    try {
      const [on, passRes] = await Promise.all([
        memberApi.featureMaintOn('setoran_captcha'),
        supabase.from('storage_passwords').select('label,is_open').eq('is_open', true),
      ]);
      const message = on ? await memberApi.featureMaintMessage('setoran_captcha') : '';
      setMaint({ on, message: message ?? '' });
      setLabels(((passRes.data ?? []) as { label: string }[]).map((r) => r.label));
    } catch (e) {
      setLabelsError(toUserMessage(e));
      setLabels([]);
    }
  }, []);

  const loadRecent = useCallback(async () => {
    setRecentBusy(true);
    setRecentError(null);
    try {
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) {
        setRecent([]);
        setRecentError('Sesi kamu tidak ditemukan. Muat ulang halaman lalu masuk lagi.');
        return;
      }
      const { data, error: err } = await supabase
        .from('submissions')
        .select('id,email,status,price,approved_amount,created_at,reason')
        .eq('user_id', user.id)
        .eq('type', 'captcha')
        .order('created_at', { ascending: false })
        .limit(5);
      if (err) throw err;
      setRecent((data ?? []) as RecentRow[]);
    } catch (e) {
      setRecent([]);
      setRecentError(toUserMessage(e));
    } finally {
      setRecentBusy(false);
    }
  }, []);

  useEffect(() => {
    loadRooms();
    loadRecent();
  }, [loadRooms, loadRecent]);

  // Room yang bertipe Captcha lewat passwordRooms (default 'captcha' bila belum dipetakan).
  const rooms = useMemo(() => {
    if (!labels) return null;
    const map = settings?.passwordRooms ?? {};
    return labels.filter((l) => (map[l] ?? 'captcha') === 'captcha');
  }, [labels, settings]);

  const parsed = useMemo(() => parseEmailList(text), [text]);
  const price = settings?.captchaPrice ?? 0;
  const roomOpen = settings?.roomCaptchaOpen ?? true;
  const closed = maint.on || !roomOpen || (rooms !== null && rooms.length === 0);

  function onText(v: string) {
    setText(v);
    setResult(null);
    setError(null);
  }

  async function submit() {
    setError(null);
    if (!password) return setError('Pilih room Captcha dulu.');
    if (parsed.emails.length === 0) return setError('Masukkan minimal satu email yang valid.');
    if (parsed.emails.length > MAX) return setError(`Maksimal ${MAX} email per kirim.`);

    setBusy(true);
    try {
      // Niat room 'captcha' ikut dikirim supaya validasi database tidak menebak.
      const summary = await memberApi.submitEmails('captcha', password, parsed.emails, wibLabel(), 'captcha');
      setResult(summary);
      setText('');
      fx.celebrate('Setoran terkirim', `${summary.success} email masuk antrean pemeriksaan admin.`);
      loadRecent();
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusy(false);
    }
  }

  if (!loaded || labels === null) {
    return (
      <div className="space-y-4" aria-busy="true" aria-live="polite">
        <span className="sr-only">Memuat room Captcha…</span>
        <Skeleton className="h-40 w-full" />
        <Skeleton className="h-64 w-full" />
      </div>
    );
  }

  if (labelsError) {
    return (
      <div role="alert" className="rounded-card glass-tint-red p-5">
        <p className="flex items-center gap-2 font-semibold text-danger">
          <AlertCircle className="size-4 shrink-0" />
          Room Captcha gagal dimuat
        </p>
        <p className="mt-1 text-sm text-ink-soft">{labelsError}</p>
        <Button variant="outline" className="mt-4" onClick={loadRooms} icon={<RefreshCw className="size-4" />}>
          Coba lagi
        </Button>
      </div>
    );
  }

  return (
    <div className="space-y-6">
      {failed && (
        <AuthNotice
          tone="warn"
          title="Harga belum bisa dipastikan"
          text="Pengaturan gagal dimuat. Harga dan status room mungkin belum terbaru."
        />
      )}
      {maint.on && (
        <AuthNotice tone="warn" title="Setoran Captcha sedang maintenance" text={maint.message || 'Silakan coba lagi nanti.'} />
      )}
      {!maint.on && !roomOpen && (
        <AuthNotice tone="warn" title="Room Captcha sedang ditutup" text="Admin menutup Room Captcha sementara. Coba lagi nanti." />
      )}
      {!maint.on && roomOpen && rooms !== null && rooms.length === 0 && (
        <AuthNotice tone="warn" title="Belum ada room Captcha" text="Tunggu admin membuka room bertipe Captcha." />
      )}

      <Card className="space-y-6">
        <div className="space-y-1.5">
          <label htmlFor="captcha-room" className="block text-sm font-medium text-ink">
            Room Captcha
          </label>
          <select
            id="captcha-room"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            disabled={closed || busy}
            className="min-h-[44px] w-full rounded-input border border-line bg-surface px-4 text-[15px] text-ink focus:border-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:opacity-60"
          >
            <option value="">Pilih room</option>
            {rooms?.map((r) => (
              <option key={r} value={r}>
                {r}
              </option>
            ))}
          </select>
          <p className="text-sm text-ink-soft">Harga per email: {formatRupiah(price)}. Room dan harga diatur admin.</p>
          {password && (
            <p className="rounded-input border-2 border-dashed border-trex-amber/40 bg-trex-amber/15 px-4 py-3 font-mono text-sm text-trex-deep dark:text-trex-amber">
              Password wajib: <strong>{password}</strong>
            </p>
          )}
        </div>

        <div className="space-y-1.5">
          <label htmlFor="captcha-emails" className="block text-sm font-medium text-ink">
            Daftar email
          </label>
          <textarea
            id="captcha-emails"
            rows={9}
            value={text}
            onChange={(e) => onText(e.target.value)}
            disabled={closed || busy}
            placeholder={'nama1@gmail.com\nnama2@gmail.com'}
            className="w-full resize-y rounded-input border border-line bg-surface p-4 font-mono text-[14px] leading-relaxed text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:opacity-60"
          />
          <p className="text-sm text-ink-soft" aria-live="polite">
            {parsed.emails.length} email valid
            {parsed.invalid.length > 0 && `, ${parsed.invalid.length} format salah`}
            {parsed.inputDup > 0 && `, ${parsed.inputDup} duplikat di dalam daftar`}
          </p>
          {parsed.invalid.length > 0 && (
            <p className="text-sm font-medium text-danger">
              Format salah: {parsed.invalid.slice(0, 5).join(', ')}
              {parsed.invalid.length > 5 ? ' …' : ''}
            </p>
          )}
        </div>

        {parsed.emails.length > 0 && (
          <p className="rounded-input bg-bg p-4 text-sm text-ink">
            Jika semua diterima, saldo maksimal {formatRupiah(parsed.emails.length * price)}. Saldo final mengikuti
            pemeriksaan admin.
          </p>
        )}

        {error && (
          <p role="alert" className="flex items-center gap-2 text-sm font-medium text-danger">
            <AlertCircle className="size-4 shrink-0" />
            {error}
          </p>
        )}

        <Button
          type="button"
          onClick={submit}
          loading={busy}
          disabled={closed || parsed.emails.length === 0 || !password}
          icon={<ScanLine className="size-4" />}
        >
          {closed ? 'Room Captcha sedang ditutup' : `Kirim ${parsed.emails.length > 0 ? `${parsed.emails.length} email` : 'setoran'}`}
        </Button>
      </Card>

      {result && (
        <Card className="space-y-4">
          <div role="status" aria-live="polite">
            <h3 className="flex items-center gap-2 font-display text-xl font-bold text-ink">
              <CheckCircle2 className="size-5 text-trex-forest" />
              Hasil setoran Captcha
            </h3>
          </div>
          <dl className="grid grid-cols-2 gap-4 sm:grid-cols-4">
            <Stat label="Dikirim" value={result.total} />
            <Stat label="Masuk antrean" value={result.success} />
            <Stat label="Duplikat" value={result.duplicate ?? 0} />
            <Stat label="Ditolak otomatis" value={result.disable} />
          </dl>
          {result.unregistered > 0 && (
            <p className="text-sm text-ink-soft">{result.unregistered} email tidak terproses.</p>
          )}
        </Card>
      )}

      <Card>
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 className="flex items-center gap-2 font-display text-xl font-bold text-ink">
            <ListChecks className="size-5 text-trex-forest" />
            Setoran Captcha terakhir
          </h2>
          <Button
            variant="ghost"
            size="sm"
            onClick={loadRecent}
            loading={recentBusy}
            icon={<RefreshCw className="size-4" />}
          >
            Muat ulang
          </Button>
        </div>

        {recentBusy && recent === null ? (
          <div className="mt-4 space-y-2" aria-busy="true" aria-live="polite">
            <span className="sr-only">Memuat setoran terakhir…</span>
            {[0, 1, 2].map((i) => (
              <Skeleton key={i} className="h-14 w-full" />
            ))}
          </div>
        ) : recentError ? (
          <div role="alert" className="mt-4 rounded-card glass-tint-red p-4">
            <p className="flex items-center gap-2 text-sm font-semibold text-danger">
              <AlertCircle className="size-4 shrink-0" />
              Setoran terakhir gagal dimuat
            </p>
            <p className="mt-1 text-sm text-ink-soft">{recentError}</p>
            <Button variant="outline" size="sm" className="mt-3" onClick={loadRecent}>
              Coba lagi
            </Button>
          </div>
        ) : recent && recent.length === 0 ? (
          <p className="mt-4 rounded-input bg-bg p-4 text-sm text-ink-soft">
            Belum ada setoran Captcha. Setoran pertama kamu akan muncul di sini.
          </p>
        ) : (
          <ul className="mt-4 divide-y divide-line/50">
            {(recent ?? []).map((row) => (
              <li key={row.id} className="flex flex-wrap items-center justify-between gap-2 py-3">
                <div className="min-w-0">
                  <p className="break-all font-mono text-sm text-ink">{row.email}</p>
                  <p className="text-xs text-ink-soft">{formatDateTime(row.created_at)}</p>
                </div>
                <div className="flex items-center gap-2">
                  <span className={`inline-flex items-center rounded-full px-2.5 py-1 text-xs font-semibold ${toneFor(row.status)}`}>
                    {statusLabel(row.status)}
                  </span>
                  <span className="text-sm font-semibold tabular-nums text-ink">
                    {formatRupiah(row.approved_amount ?? row.price)}
                  </span>
                </div>
              </li>
            ))}
          </ul>
        )}
      </Card>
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
