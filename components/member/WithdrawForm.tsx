'use client';

import { useEffect, useMemo, useState } from 'react';
import { motion } from 'framer-motion';
import { AuthNotice } from '@/components/auth/AuthNotice';
import { SlideToConfirm } from '@/components/ui/SlideToConfirm';
import { useFx } from '@/components/ui/ActionFx';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { useSettings } from '@/hooks/useSettings';
import { formatRupiah } from '@/lib/format';
import { memberApi } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import type { Withdrawal } from '@/hooks/useWithdrawals';

const METHODS = ['DANA', 'GoPay', 'SeaBank'] as const;
type Method = (typeof METHODS)[number];
const FALLBACK_MIN = 1000; // TODO(K2): minimum penarikan Rp1.000 dari setting minWithdraw.

/** Form tarik saldo. Hanya satu penarikan aktif per member, dicek juga di server. */
export function WithdrawForm({ balance, active, onDone }: { balance: number; active: Withdrawal | null; onDone: () => void }) {
  const { settings, loaded } = useSettings();
  const [method, setMethod] = useState<Method>('DANA');
  const [dest, setDest] = useState('');
  const [name, setName] = useState('');
  const [amountText, setAmountText] = useState('');
  const [maint, setMaint] = useState<{ on: boolean; message: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const fx = useFx();
  useEffect(() => {
    fx.processing(busy, 'Mengajukan penarikan…');
    return () => fx.processing(false);
  }, [busy, fx]);

  useEffect(() => {
    let alive = true;
    memberApi
      .featureMaintOn('penarikan')
      .then(async (on) => {
        const message = on ? await memberApi.featureMaintMessage('penarikan') : '';
        if (alive) setMaint({ on, message: message ?? '' });
      })
      .catch(() => {
        if (alive) setMaint({ on: false, message: '' });
      });
    return () => {
      alive = false;
    };
  }, []);

  const minWithdraw = settings?.minWithdraw ?? FALLBACK_MIN;
  const amount = Number(amountText.replace(/\D/g, '')) || 0;
  const destDigits = dest.replace(/[\s-]/g, '');

  const problem = useMemo(() => {
    if (destDigits === '') return 'Isi nomor tujuan.';
    if (method === 'SeaBank') {
      if (!/^\d{8,16}$/.test(destDigits)) return 'Nomor rekening SeaBank harus 8-16 digit.';
      if (name.trim().length < 3 || name.trim().length > 60) return 'Nama pemilik rekening wajib diisi (3-60 karakter).';
    } else if (!/^08\d{8,11}$/.test(destDigits)) {
      return 'Nomor e-wallet harus 10-13 digit dan diawali 08.';
    }
    if (amount < minWithdraw) return `Minimal penarikan ${formatRupiah(minWithdraw)}.`;
    if (amount > balance) return 'Saldo tidak mencukupi.';
    return null;
  }, [destDigits, method, name, amount, balance, minWithdraw]);

  const disabled = !!active || (maint?.on ?? false) || (loaded && settings ? !settings.withdrawOpen : false) || busy;

  async function confirm() {
    if (problem) {
      setError(problem);
      return;
    }
    setError(null);
    setBusy(true);
    try {
      await memberApi.requestWithdrawal({
        method,
        destination: destDigits,
        amount,
        dateLabel: new Intl.DateTimeFormat('id-ID', { timeZone: 'Asia/Jakarta', dateStyle: 'short', timeStyle: 'short' }).format(new Date()),
        accountName: method === 'SeaBank' ? name.trim() : '',
      });
      fx.celebrate('Penarikan diajukan', `${formatRupiah(amount)} ke ${method}. Menunggu admin.`);
      setDest('');
      setName('');
      setAmountText('');
      onDone();
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusy(false);
    }
  }

  if (maint === null || !loaded) return <Skeleton className="h-96 w-full" />;

  if (active) {
    return (
      <AuthNotice
        title="Penarikan sedang diproses"
        text={`${formatRupiah(active.amount)} ke ${active.method} (${active.destination}). Kamu bisa mengajukan lagi setelah admin memprosesnya.`}
      />
    );
  }

  return (
    <div className="space-y-6">
      {maint.on && <AuthNotice tone="warn" title="Penarikan sedang maintenance" text={maint.message || 'Silakan coba lagi nanti.'} />}
      {settings && !settings.withdrawOpen && <AuthNotice tone="warn" title="Penarikan sedang ditutup" text="Admin menutup penarikan sementara." />}

      <Card className="space-y-6">
        <div>
          <p className="text-sm font-medium text-ink">Metode</p>
          <div role="radiogroup" aria-label="Metode penarikan" className="mt-2 grid grid-cols-3 gap-1 rounded-[12px] bg-bg p-1 ring-1 ring-line">
            {METHODS.map((m) => {
              const on = m === method;
              return (
                <button
                  key={m}
                  type="button"
                  role="radio"
                  aria-checked={on}
                  disabled={disabled}
                  onClick={() => setMethod(m)}
                  className="relative h-10 rounded-[9px] text-sm font-semibold disabled:opacity-60"
                >
                  {on && <motion.span layoutId="wd-method" className="absolute inset-0 rounded-[9px] bg-trex-forest" transition={{ type: 'spring', stiffness: 380, damping: 32 }} />}
                  <span className={`relative ${on ? 'text-white' : 'text-ink'}`}>{m}</span>
                </button>
              );
            })}
          </div>
        </div>

        <div className="space-y-1.5">
          <label htmlFor="tujuan" className="text-sm font-medium text-ink">
            {method === 'SeaBank' ? 'Nomor rekening SeaBank' : `Nomor ${method}`}
          </label>
          <input
            id="tujuan"
            inputMode="numeric"
            value={dest}
            disabled={disabled}
            onChange={(e) => setDest(e.target.value)}
            placeholder={method === 'SeaBank' ? '8-16 digit' : '08xxxxxxxxxx'}
            className="h-12 w-full rounded-[10px] border border-line bg-surface px-4 font-mono text-[15px] text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
          />
        </div>

        {method === 'SeaBank' && (
          <div className="space-y-1.5">
            <label htmlFor="nama-rek" className="text-sm font-medium text-ink">
              Nama pemilik rekening
            </label>
            <input
              id="nama-rek"
              value={name}
              disabled={disabled}
              onChange={(e) => setName(e.target.value)}
              className="h-12 w-full rounded-[10px] border border-line bg-surface px-4 text-[15px] text-ink focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
            />
          </div>
        )}

        <div className="space-y-1.5">
          <label htmlFor="jumlah" className="text-sm font-medium text-ink">
            Jumlah
          </label>
          <div className="flex gap-2">
            <input
              id="jumlah"
              inputMode="numeric"
              value={amountText}
              disabled={disabled}
              onChange={(e) => setAmountText(e.target.value.replace(/\D/g, ''))}
              placeholder={`Minimal ${formatRupiah(minWithdraw)}`}
              className="h-12 min-w-0 flex-1 rounded-[10px] border border-line bg-surface px-4 font-mono text-[15px] text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
            />
            <button
              type="button"
              disabled={disabled || balance < minWithdraw}
              onClick={() => setAmountText(String(balance))}
              className="h-12 rounded-[10px] px-4 text-sm font-semibold text-trex-forest ring-1 ring-line hover:ring-trex-forest disabled:opacity-50"
            >
              Semua saldo
            </button>
          </div>
          <p className="text-sm text-ink-soft">{amount > 0 ? formatRupiah(amount) : 'Masukkan jumlah penarikan.'}</p>
        </div>

        {error && (
          <p role="alert" className="text-sm font-medium text-trex-red-ink">
            {error}
          </p>
        )}

        <SlideToConfirm label={busy ? 'Mengirim…' : 'Geser untuk tarik saldo'} onConfirm={confirm} disabled={disabled || !!problem} />
        {problem && amount > 0 && <p className="text-sm text-ink-soft">{problem}</p>}
      </Card>
    </div>
  );
}
