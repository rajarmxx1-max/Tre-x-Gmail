'use client';

import { useEffect, useMemo, useState } from 'react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { useFx } from '@/components/ui/ActionFx';
import { AuthNotice } from '@/components/auth/AuthNotice';
import { useSettings } from '@/hooks/useSettings';
import { parseEmailList, normalizeGmail } from '@/lib/gmail';
import { formatRupiah, wibLabel } from '@/lib/format';
import { memberApi, type SubmitSummary } from '@/lib/member-api';
import { AppError, toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

type Kind = 'captcha';
const MAX = 5000;

/** Form setoran untuk Captcha. Aturan ditegakkan RPC; form ini hanya membantu pengguna. */
export function DepositForm() {
  const kind: Kind = 'captcha';
  const { settings, loaded } = useSettings();
  const feature = 'setoran_captcha';

  const [labels, setLabels] = useState<string[] | null>(null);
  const [maint, setMaint] = useState<{ on: boolean; message: string }>({ on: false, message: '' });
  const [password, setPassword] = useState('');
  const [text, setText] = useState('');
  const [dupes, setDupes] = useState<string[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<SubmitSummary | null>(null);
  const fx = useFx();
  useEffect(() => {
    fx.processing(busy, 'Mengirim setoran…');
    return () => fx.processing(false);
  }, [busy, fx]);

  useEffect(() => {
    let alive = true;
    (async () => {
      try {
        const [on, passRes] = await Promise.all([
          memberApi.featureMaintOn(feature),
          supabase.from('storage_passwords').select('label,is_open').eq('is_open', true),
        ]);
        const message = on ? await memberApi.featureMaintMessage(feature) : '';
        if (!alive) return;
        setMaint({ on, message: message ?? '' });
        setLabels(((passRes.data ?? []) as { label: string }[]).map((r) => r.label));
      } catch (e) {
        if (alive) {
          setError(toUserMessage(e));
          setLabels([]);
        }
      }
    })();
    return () => {
      alive = false;
    };
  }, [feature]);

  // Room yang cocok dengan jenis setoran Captcha (lewat passwordRooms di pengaturan; default captcha).
  const rooms = useMemo(() => {
    if (!labels) return null;
    const map = settings?.passwordRooms ?? {};
    return labels.filter((l) => (map[l] ?? 'captcha') === 'captcha');
  }, [labels, settings]);

  const parsed = useMemo(() => parseEmailList(text), [text]);
  const price = settings?.captchaPrice || 0;
  const roomOpen = settings?.roomCaptchaOpen ?? true;
  const blocked = maint.on || !roomOpen || (rooms !== null && rooms.length === 0);

  function onText(v: string) {
    setText(v);
    setDupes(null);
    setResult(null);
    setError(null);
  }

  async function submit() {
    setError(null);
    if (!password) return setError('Pilih room dulu.');
    if (parsed.emails.length === 0) return setError('Masukkan minimal satu email yang valid.');
    if (parsed.emails.length > MAX) return setError(`Maksimal ${MAX} email per kirim.`);

    if (!window.confirm(`Kirim ${parsed.emails.length} email? Estimasi saldo ${formatRupiah(parsed.emails.length * price)} bila semua diterima.`)) return;
    setBusy(true);
    try {
      const summary = await memberApi.submitEmails('captcha', password, parsed.emails, wibLabel());
      setResult(summary);
      setText('');
      setDupes(null);
      fx.celebrate('Setoran terkirim', `${summary.success} email masuk antrean pemeriksaan admin.`);
    } catch (e) {
      setError(e instanceof AppError ? e.message : toUserMessage(e));
    } finally {
      setBusy(false);
    }
  }

  function removeDupes() {
    if (!dupes) return;
    const dupSet = new Set((dupes ?? []).map((d) => d.toLowerCase()));
    const remaining = parsed.emails.filter((e) => !dupSet.has(normalizeGmail(e)) && !dupSet.has(e.toLowerCase()));
    setText(remaining.join('\n'));
    setDupes(null);
  }

  if (!loaded || labels === null) {
    return <Skeleton className="h-80 w-full" />;
  }

  return (
    <div className="space-y-6">
      {maint.on && <AuthNotice tone="warn" title="Setoran sedang maintenance" text={maint.message || 'Silakan coba lagi nanti.'} />}
      {!maint.on && !roomOpen && <AuthNotice tone="warn" title="Room ini sedang ditutup" text="Admin menutup room ini sementara." />}
      {!maint.on && roomOpen && rooms !== null && rooms.length === 0 && (
        <AuthNotice tone="warn" title="Belum ada room aktif" text="Tunggu admin membuka room untuk jenis setoran ini." />
      )}

      <Card className="space-y-6">
        <div className="space-y-1.5">
          <label htmlFor="room" className="text-sm font-medium text-ink">
            Room
          </label>
          <select
            id="room"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            disabled={blocked || busy}
            className="h-12 w-full rounded-[10px] border border-line bg-surface px-4 text-[15px] text-ink focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
          >
            <option value="">Pilih room</option>
            {rooms?.map((r) => (
              <option key={r} value={r}>
                {r}
              </option>
            ))}
          </select>
          <p className="text-sm text-ink-soft">Harga per email: {formatRupiah(price)}</p>
          {password && (
            <p className="rounded-[10px] border-2 border-dashed border-trex-amber/40 bg-trex-amber/15 px-4 py-3 font-mono text-sm text-trex-deep dark:text-trex-amber">
              Password wajib: <strong>{password}</strong>
            </p>
          )}
        </div>

        <div className="space-y-1.5">
          <label htmlFor="emails" className="text-sm font-medium text-ink">
            Email (satu per baris, atau dipisah koma)
          </label>
          <textarea
            id="emails"
            rows={9}
            value={text}
            onChange={(e) => onText(e.target.value)}
            disabled={blocked || busy}
            placeholder={'nama1@gmail.com\nnama2@gmail.com'}
            className="w-full resize-y rounded-[10px] border border-line bg-surface p-4 font-mono text-[14px] leading-relaxed text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
          />
          <p className="text-sm text-ink-soft" aria-live="polite">
            {parsed.emails.length} email valid
            {parsed.invalid.length > 0 && `, ${parsed.invalid.length} format salah`}
            {parsed.inputDup > 0 && `, ${parsed.inputDup} duplikat di dalam daftar`}
          </p>
          {parsed.invalid.length > 0 && (
            <p className="text-sm text-trex-red-ink">Format salah: {parsed.invalid.slice(0, 5).join(', ')}{parsed.invalid.length > 5 ? ' …' : ''}</p>
          )}
        </div>

        {parsed.emails.length > 0 && (
          <p className="rounded-[10px] bg-bg p-4 text-sm text-ink">
            Jika semua diterima, saldo maksimal {formatRupiah(parsed.emails.length * price)}. Saldo final mengikuti pemeriksaan admin.
          </p>
        )}

        {dupes && dupes.length > 0 && (
          <div className="space-y-3 rounded-[10px] border border-trex-red-ink/50 p-4">
            <p className="font-semibold text-trex-red-ink">{dupes.length} email sudah pernah disetor</p>
            <p className="break-all font-mono text-sm text-ink-soft">{dupes.slice(0, 8).join(', ')}{dupes.length > 8 ? ' …' : ''}</p>
            <Button variant="outline" size="sm" onClick={removeDupes}>
              Hapus yang duplikat dari daftar
            </Button>
          </div>
        )}

        {error && (
          <p role="alert" className="text-sm font-medium text-trex-red-ink">
            {error}
          </p>
        )}

        <Button type="button" onClick={submit} loading={busy} disabled={blocked || parsed.emails.length === 0 || !password}>
          Kirim {parsed.emails.length > 0 ? `${parsed.emails.length} email` : 'setoran'}
        </Button>
      </Card>

      {result && (
        <Card>
          <h3 className="font-display text-xl font-bold text-ink">Hasil setoran</h3>
          <dl className="mt-4 grid grid-cols-2 gap-4 sm:grid-cols-4">
            <Stat label="Dikirim" value={result.total} />
            <Stat label="Masuk antrean" value={result.success} />
            <Stat label="Duplikat" value={result.duplicate ?? 0} />
            <Stat label="Ditolak otomatis" value={result.disable} />
          </dl>
          {result.unregistered > 0 && <p className="mt-4 text-sm text-ink-soft">{result.unregistered} email tidak terproses.</p>}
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
