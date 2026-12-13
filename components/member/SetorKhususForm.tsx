'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { AlertCircle, CheckCircle2, KeyRound, RefreshCw } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { useToast } from '@/components/ui/Toast';
import { useFx } from '@/components/ui/ActionFx';
import { AuthNotice } from '@/components/auth/AuthNotice';
import { useSettings } from '@/hooks/useSettings';
import { formatRupiah, wibLabel } from '@/lib/format';
import { memberApi, type SubmitSummary } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

type StockRow = { email: string; status: string; checkStatus: string | null };

/**
 * Room Khusus: ambil Gmail dari stok admin, lalu setor email yang sama.
 * Nilai internal tetap 'generate' (tipe setoran, roomGenerateOpen, generatePrice).
 */
export function SetorKhususForm() {
  const toast = useToast();
  const { settings, loaded, failed } = useSettings();
  const [rooms, setRooms] = useState<string[] | null>(null);
  const [password, setPassword] = useState('');
  const [qty, setQty] = useState(10);
  const [claimed, setClaimed] = useState<string[]>([]);
  const [text, setText] = useState('');
  const [stock, setStock] = useState<StockRow[] | null>(null);
  const [maint, setMaint] = useState<{ on: boolean; message: string }>({ on: false, message: '' });
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<SubmitSummary | null>(null);
  const fx = useFx();
  useEffect(() => {
    fx.processing(busy, 'Memproses Room Khusus…');
    return () => fx.processing(false);
  }, [busy, fx]);

  const loadStock = useCallback(async () => {
    setStock(await memberApi.myStock());
  }, []);

  const load = useCallback(async () => {
    setLoading(true);
    setLoadError(null);
    try {
      const [on, passRes, myStock] = await Promise.all([
        memberApi.featureMaintOn('generate'),
        supabase.from('storage_passwords').select('label,is_open').eq('is_open', true),
        memberApi.myStock(),
      ]);
      const message = on ? await memberApi.featureMaintMessage('generate') : '';
      setMaint({ on, message: message ?? '' });
      setRooms(((passRes.data ?? []) as { label: string }[]).map((r) => r.label));
      setStock(myStock);
    } catch (e) {
      setLoadError(toUserMessage(e));
      setRooms([]);
      setStock([]);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  // Room bertipe Generate di passwordRooms; database juga memakai substring 'generate'.
  const khususRooms = useMemo(() => {
    if (!rooms) return null;
    const map = settings?.passwordRooms ?? {};
    return rooms.filter((l) => (map[l] ?? '').toLowerCase().includes('generate'));
  }, [rooms, settings]);

  const roomOpen = settings?.roomKhususOpen ?? true;
  const closed =
    maint.on ||
    (settings ? !roomOpen || !settings.generatorEnabled : false) ||
    (khususRooms !== null && khususRooms.length === 0);

  async function claim() {
    setError(null);
    setResult(null);
    setBusy(true);
    try {
      const emails = await memberApi.stockClaim(qty);
      setClaimed(emails);
      setText(emails.join('\n'));
      if (emails.length === 0) setError('Stok Gmail untuk Room Khusus sedang kosong.');
      else toast(`${emails.length} Gmail berhasil diambil.`, 'ok');
      loadStock();
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function submit() {
    setError(null);
    const emails = [...new Set(text.split(/[\s,;]+/).map((s) => s.trim().toLowerCase()).filter(Boolean))];
    if (!password) return setError('Pilih Room Khusus dulu.');
    if (emails.length === 0) return setError('Ambil Gmail dulu, lalu setor daftar yang sama.');
    setBusy(true);
    try {
      // Nilai internal tetap 'generate' supaya validasi database tidak berubah.
      const summary = await memberApi.submitEmails('gmail', password, emails, wibLabel(), 'generate');
      setResult(summary);
      fx.celebrate('Setoran terkirim', `${summary.success} Gmail Room Khusus masuk antrean.`);
      setClaimed([]);
      setText('');
      loadStock();
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function release(email: string) {
    setError(null);
    try {
      await memberApi.stockRelease(email);
      loadStock();
      toast('Gmail dikembalikan ke stok.', 'info');
    } catch (e) {
      setError(toUserMessage(e));
    }
  }

  if (!loaded || loading || rooms === null || stock === null) {
    return (
      <div className="space-y-4" aria-busy="true" aria-live="polite">
        <span className="sr-only">Memuat Room Khusus…</span>
        <Skeleton className="h-40 w-full" />
        <Skeleton className="h-72 w-full" />
      </div>
    );
  }

  if (loadError) {
    return (
      <div role="alert" className="rounded-card glass-tint-red p-5">
        <p className="flex items-center gap-2 font-semibold text-danger">
          <AlertCircle className="size-4 shrink-0" />
          Room Khusus gagal dimuat
        </p>
        <p className="mt-1 text-sm text-ink-soft">{loadError}</p>
        <Button variant="outline" className="mt-4" onClick={load} icon={<RefreshCw className="size-4" />}>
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
        <AuthNotice tone="warn" title="Room Khusus sedang maintenance" text={maint.message || 'Silakan coba lagi nanti.'} />
      )}
      {!maint.on && settings && !settings.generatorEnabled && (
        <AuthNotice tone="warn" title="Pengambilan Gmail dimatikan" text="Admin menonaktifkannya sementara." />
      )}
      {!maint.on && !roomOpen && (
        <AuthNotice tone="warn" title="Room Khusus sedang ditutup" text="Admin menutup Room Khusus sementara. Coba lagi nanti." />
      )}
      {!maint.on && roomOpen && khususRooms !== null && khususRooms.length === 0 && (
        <AuthNotice tone="warn" title="Belum ada Room Khusus" text="Tunggu admin membuka room bertipe Khusus." />
      )}

      <Card className="space-y-5">
        <div className="grid gap-4 sm:grid-cols-[1fr_140px]">
          <div className="space-y-1.5">
            <label htmlFor="khusus-room" className="block text-sm font-medium text-ink">
              Room Khusus
            </label>
            <select
              id="khusus-room"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              disabled={closed || busy}
              className="min-h-[44px] w-full rounded-input border border-line bg-surface px-4 text-[15px] text-ink focus:border-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:opacity-60"
            >
              <option value="">Pilih room</option>
              {khususRooms?.map((r) => (
                <option key={r} value={r}>
                  {r}
                </option>
              ))}
            </select>
          </div>
          <div className="space-y-1.5">
            <label htmlFor="khusus-qty" className="block text-sm font-medium text-ink">
              Jumlah
            </label>
            <input
              id="khusus-qty"
              type="number"
              min={1}
              max={100}
              value={qty}
              onChange={(e) => setQty(Math.max(1, Math.min(100, Number(e.target.value) || 1)))}
              disabled={closed || busy}
              className="min-h-[44px] w-full rounded-input border border-line bg-surface px-4 text-[15px] tabular-nums text-ink focus:border-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:opacity-60"
            />
          </div>
        </div>

        <p className="text-sm text-ink-soft">
          Harga per email: {formatRupiah(settings?.khususPrice ?? 0)}. Gmail yang tidak Live dalam{' '}
          {settings?.stockReturnMinutes ?? 150} menit kembali ke stok.
        </p>

        <Button type="button" onClick={claim} loading={busy} disabled={closed} icon={<KeyRound className="size-4" />}>
          Ambil {qty} Gmail
        </Button>

        {claimed.length > 0 && (
          <div className="space-y-3 rounded-input border border-trex-forest/40 bg-trex-forest/5 p-4">
            <p className="font-semibold text-ink">{claimed.length} Gmail untuk Room Khusus</p>
            <p className="break-all font-mono text-sm text-ink-soft">{claimed.join(', ')}</p>
            <p className="text-sm text-ink-soft">
              Daftarkan Gmail ini di Google, lalu setor daftar yang sama di bawah.
            </p>
          </div>
        )}

        <div className="space-y-1.5">
          <label htmlFor="khusus-emails" className="block text-sm font-medium text-ink">
            Email untuk Room Khusus
          </label>
          <textarea
            id="khusus-emails"
            rows={8}
            value={text}
            onChange={(e) => {
              setText(e.target.value);
              setError(null);
              setResult(null);
            }}
            disabled={closed || busy}
            placeholder="Satu email per baris"
            className="w-full resize-y rounded-input border border-line bg-surface p-4 font-mono text-[14px] leading-relaxed text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:opacity-60"
          />
        </div>

        {error && (
          <p role="alert" className="flex items-center gap-2 text-sm font-medium text-danger">
            <AlertCircle className="size-4 shrink-0" />
            {error}
          </p>
        )}

        <Button type="button" onClick={submit} loading={busy} disabled={closed || !password || text.trim() === ''}>
          {closed ? 'Room Khusus sedang ditutup' : 'Setor email Room Khusus'}
        </Button>
      </Card>

      {result && (
        <Card>
          <h3 className="flex items-center gap-2 font-display text-xl font-bold text-ink">
            <CheckCircle2 className="size-5 text-trex-forest" />
            Hasil setoran Room Khusus
          </h3>
          <p className="mt-2 text-ink">
            Masuk antrean: {result.success}. Ditolak otomatis: {result.disable}. Tidak terproses:{' '}
            {result.unregistered}.
          </p>
        </Card>
      )}

      <Card>
        <h2 className="font-display text-xl font-bold text-ink">Gmail milikmu dari stok</h2>
        {stock.length === 0 ? (
          <p className="mt-4 rounded-input bg-bg p-4 text-sm text-ink-soft">
            Belum ada Gmail yang kamu ambil. Tekan tombol Ambil Gmail untuk mulai.
          </p>
        ) : (
          <ul className="mt-4 divide-y divide-line/50">
            {stock.map((s) => (
              <li key={s.email} className="flex flex-wrap items-center justify-between gap-3 py-3">
                <div className="min-w-0">
                  <p className="truncate font-mono text-sm text-ink">{s.email}</p>
                  <p className="text-xs text-ink-soft">
                    {s.status === 'submitted' ? 'Sudah disetor' : s.checkStatus ? `Cek: ${s.checkStatus}` : 'Belum disetor'}
                  </p>
                </div>
                {s.status === 'claimed' && (
                  <Button type="button" variant="outline" size="sm" onClick={() => release(s.email)}>
                    Kembalikan
                  </Button>
                )}
              </li>
            ))}
          </ul>
        )}
      </Card>
    </div>
  );
}
