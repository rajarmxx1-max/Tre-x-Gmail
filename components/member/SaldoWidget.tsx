'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import type { MotionProps } from 'framer-motion';
import { AlertCircle, CheckCircle2, Clock, CreditCard, Loader2, RefreshCw, Wallet } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { memberApi } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { formatDate, formatRupiah, wibLabel } from '@/lib/format';
import { easeTide } from '@/lib/motion';
import { useSession } from '@/hooks/useSession';
import { useSettings } from '@/hooks/useSettings';
import { useWithdrawals } from '@/hooks/useWithdrawals';
import { WithdrawalBadge } from '@/components/member/WithdrawalBadge';
import { Skeleton } from '@/components/ui/Skeleton';
import { MoneyCount } from '@/components/ui/MoneyCount';

const METHODS = ['DANA', 'GoPay', 'SeaBank'] as const;
type Method = (typeof METHODS)[number];
const HARD_MIN = 1000; // Batas bawah amount di tabel withdrawals.

type FormState = { status: 'idle' | 'submitting' | 'success' | 'error'; message?: string };

/**
 * Saldo member: ringkasan dari `profiles.balance`, total cair dari `withdrawals`
 * berstatus 'Berhasil Cair', dan riwayat lewat hook useWithdrawals.
 * Pengajuan penarikan lewat RPC `request_withdrawal` (memberApi.requestWithdrawal).
 */
export function SaldoWidget() {
  const reduceMotion = useReducedMotion();
  const { ready, session } = useSession();
  const userId = session?.user.id ?? null;
  const { settings } = useSettings();
  const { rows, error: historyError, reload: reloadHistory } = useWithdrawals(userId);

  const [balance, setBalance] = useState<number | null>(null);
  const [cairTotal, setCairTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [showForm, setShowForm] = useState(false);
  const [confirming, setConfirming] = useState(false);
  const [method, setMethod] = useState<Method>('DANA');
  const [amountText, setAmountText] = useState('');
  const [accountName, setAccountName] = useState('');
  const [accountNumber, setAccountNumber] = useState('');
  const [form, setForm] = useState<FormState>({ status: 'idle' });

  const minWithdraw = Math.max(HARD_MIN, settings?.minWithdraw ?? HARD_MIN);
  const withdrawOpen = settings ? settings.withdrawOpen : true;
  const submitting = form.status === 'submitting';

  const load = useCallback(async () => {
    if (!userId) return;
    setLoading(true);
    setError(null);
    const [profileRes, paidRes] = await Promise.all([
      supabase.from('profiles').select('balance').eq('id', userId).maybeSingle(),
      supabase.from('withdrawals').select('amount').eq('user_id', userId).eq('status', 'Berhasil Cair'),
    ]);

    if (profileRes.error) {
      setError(toUserMessage(profileRes.error));
      setLoading(false);
      return;
    }
    if (paidRes.error) {
      setError(toUserMessage(paidRes.error));
      setLoading(false);
      return;
    }

    setBalance(Number(profileRes.data?.balance ?? 0));
    setCairTotal(
      (paidRes.data ?? []).reduce((sum, row) => sum + Number((row as { amount: number | null }).amount ?? 0), 0),
    );
    setLoading(false);
  }, [userId]);

  useEffect(() => {
    if (ready) load();
  }, [ready, load]);

  const list = rows ?? [];
  const active = list.find((row) => row.status === 'Diproses Admin') ?? null;
  const pendingTotal = active?.amount ?? 0;
  const available = balance ?? 0;
  const amount = Number(amountText.replace(/\D/g, '')) || 0;
  const destDigits = accountNumber.replace(/[\s-]/g, '');
  const isBank = method === 'SeaBank';

  const problem = (() => {
    if (destDigits === '') return 'Isi nomor tujuan penarikan.';
    if (isBank) {
      if (!/^\d{8,16}$/.test(destDigits)) return 'Nomor rekening SeaBank harus 8-16 digit angka.';
      if (accountName.trim().length < 3 || accountName.trim().length > 60) {
        return 'Nama pemilik rekening wajib diisi (3-60 karakter).';
      }
    } else if (!/^08\d{8,11}$/.test(destDigits)) {
      return `Nomor ${method} harus 10-13 digit dan diawali 08.`;
    }
    if (amount < minWithdraw) return `Minimal penarikan ${formatRupiah(minWithdraw)}.`;
    if (amount > available) return 'Saldo tidak mencukupi.';
    return null;
  })();

  const blocked = submitting || !!active || !withdrawOpen;
  const canOpenForm = !active && withdrawOpen && available >= minWithdraw;

  function resetForm() {
    setAmountText('');
    setAccountName('');
    setAccountNumber('');
    setConfirming(false);
    setShowForm(false);
    setMethod('DANA');
    setForm({ status: 'idle' });
  }

  async function submit() {
    if (problem) {
      setForm({ status: 'error', message: problem });
      setConfirming(false);
      return;
    }
    setForm({ status: 'submitting' });
    try {
      await memberApi.requestWithdrawal({
        method,
        destination: destDigits,
        amount,
        dateLabel: wibLabel(),
        accountName: isBank ? accountName.trim() : '',
      });
      setForm({ status: 'success', message: 'Penarikan diajukan dan menunggu persetujuan admin.' });
      resetForm();
      await Promise.all([load(), reloadHistory()]);
    } catch (e) {
      const raw = toUserMessage(e);
      const message = /masih ada penarikan|sedang diproses/i.test(raw)
        ? 'Masih ada penarikan yang sedang diproses. Tunggu admin menyelesaikannya sebelum mengajukan lagi.'
        : raw;
      setForm({ status: 'error', message });
      setConfirming(false);
    }
  }

  const rise: MotionProps = {
    initial: reduceMotion ? false : { opacity: 0, y: 16 },
    animate: { opacity: 1, y: 0 },
    transition: reduceMotion ? { duration: 0 } : { duration: 0.5, ease: easeTide },
  };

  if (ready && !userId) {
    return (
      <p role="alert" className="rounded-[12px] border border-trex-blush-line bg-trex-blush p-4 text-sm font-medium text-danger">
        Sesi tidak ditemukan. Silakan masuk ulang untuk melihat saldo.
      </p>
    );
  }

  if (!ready || loading || (rows === null && !historyError)) {
    return (
      <div className="space-y-4" aria-busy="true">
        <div className="grid gap-4 sm:grid-cols-3">
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
          <Skeleton className="h-32" />
        </div>
        <Skeleton className="h-12" />
        <Skeleton className="h-24" />
      </div>
    );
  }

  return (
    <div className="space-y-6">
      {(error || historyError) && (
        <div role="alert" className="flex flex-wrap items-start gap-2 rounded-[12px] border border-trex-blush-line bg-trex-blush p-3">
          <AlertCircle className="mt-0.5 size-4 shrink-0 text-danger" aria-hidden />
          <p className="min-w-0 flex-1 text-sm font-medium text-danger">
            {error ?? historyError ?? 'Terjadi kendala saat memuat saldo.'}
          </p>
          <button
            type="button"
            onClick={() => {
              load();
              reloadHistory();
            }}
            className="inline-flex min-h-[44px] cursor-pointer items-center gap-1.5 rounded-full px-3 text-sm font-semibold text-danger underline underline-offset-2 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          >
            <RefreshCw className="size-4" aria-hidden />
            Coba lagi
          </button>
        </div>
      )}

      <motion.div {...rise} className="grid gap-4 sm:grid-cols-3">
        <div className="rounded-card glass-tint-green p-5">
          <div className="flex items-start justify-between gap-3">
            <div className="min-w-0">
              <p className="text-sm font-semibold text-ink-soft">Saldo tersedia</p>
              <p className="mt-2 font-display text-2xl font-bold tracking-tight tabular text-ink"><MoneyCount value={available} format={formatRupiah} /></p>
            </div>
            <Wallet className="size-8 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
          </div>
        </div>

        <div className="rounded-card glass p-5">
          <div className="flex items-start justify-between gap-3">
            <div className="min-w-0">
              <p className="text-sm font-semibold text-ink-soft">Sedang diproses</p>
              <p className="mt-2 font-display text-2xl font-bold tracking-tight tabular text-ink"><MoneyCount value={pendingTotal} format={formatRupiah} /></p>
              <p className="mt-1 text-sm text-ink-soft">Menunggu admin.</p>
            </div>
            <Clock className="size-8 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
          </div>
        </div>

        <div className="rounded-card glass p-5">
          <div className="flex items-start justify-between gap-3">
            <div className="min-w-0">
              <p className="text-sm font-semibold text-ink-soft">Total dicairkan</p>
              <p className="mt-2 font-display text-2xl font-bold tracking-tight tabular text-ink"><MoneyCount value={cairTotal} format={formatRupiah} /></p>
            </div>
            <CreditCard className="size-8 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
          </div>
        </div>
      </motion.div>

      {form.status === 'success' && form.message && (
        <motion.div
          {...rise}
          role="status"
          className="flex items-start gap-2 rounded-[12px] border border-trex-forest/30 bg-trex-forest/10 p-3"
        >
          <CheckCircle2 className="mt-0.5 size-4 shrink-0 text-trex-deep dark:text-trex-lime" aria-hidden />
          <span className="text-sm font-medium text-ink">{form.message}</span>
        </motion.div>
      )}

      {active && (
        <p className="rounded-[12px] bg-trex-fern/15 p-3 text-sm font-medium text-ink ring-1 ring-trex-fern/40">
          Masih ada penarikan {formatRupiah(active.amount)} ke {active.method} yang sedang diproses. Ajukan lagi setelah
          admin menyelesaikannya.
        </p>
      )}

      {!showForm && (
        <motion.div {...rise}>
          <button
            type="button"
            onClick={() => {
              setForm({ status: 'idle' });
              setShowForm(true);
            }}
            disabled={!canOpenForm}
            className="inline-flex min-h-[48px] w-full cursor-pointer items-center justify-center gap-2 rounded-btn bg-trex-forest px-5 font-display font-semibold tracking-tight text-white shadow-sheen transition-[background-color,transform] duration-300 ease-tide hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:cursor-not-allowed disabled:opacity-50"
          >
            <Wallet className="size-4" aria-hidden />
            Tarik saldo
          </button>
          {!active && withdrawOpen && available < minWithdraw && (
            <p className="mt-2 text-center text-sm text-ink-soft">
              Saldo belum mencapai minimum penarikan {formatRupiah(minWithdraw)}.
            </p>
          )}
          {!withdrawOpen && <p className="mt-2 text-center text-sm text-ink-soft">Penarikan ditutup sementara oleh admin.</p>}
        </motion.div>
      )}

      {showForm && !active && (
        <motion.div {...rise} className="space-y-5 rounded-card glass p-5">
          <h3 className="font-display text-base font-bold tracking-tight text-ink">
            {confirming ? 'Konfirmasi penarikan' : 'Form penarikan saldo'}
          </h3>

          {confirming ? (
            <dl className="space-y-3 text-sm">
              <div className="flex items-center justify-between gap-4">
                <dt className="text-ink-soft">Metode</dt>
                <dd className="font-semibold text-ink">{method}</dd>
              </div>
              <div className="flex items-center justify-between gap-4">
                <dt className="text-ink-soft">Nomor tujuan</dt>
                <dd className="break-all text-right font-mono font-semibold text-ink">{destDigits}</dd>
              </div>
              {isBank && (
                <div className="flex items-center justify-between gap-4">
                  <dt className="text-ink-soft">Nama pemilik rekening</dt>
                  <dd className="text-right font-semibold text-ink">{accountName.trim()}</dd>
                </div>
              )}
              <div className="flex items-center justify-between gap-4 border-t border-line/60 pt-3">
                <dt className="text-ink-soft">Jumlah</dt>
                <dd className="font-display text-lg font-bold tabular text-ink">{formatRupiah(amount)}</dd>
              </div>
            </dl>
          ) : (
            <>
              <div>
                <p className="text-sm font-medium text-ink">Metode</p>
                <div
                  role="radiogroup"
                  aria-label="Metode penarikan"
                  className="mt-2 grid grid-cols-3 gap-1 rounded-[12px] bg-bg p-1 ring-1 ring-line"
                >
                  {METHODS.map((m) => {
                    const on = m === method;
                    return (
                      <button
                        key={m}
                        type="button"
                        role="radio"
                        aria-checked={on}
                        disabled={blocked}
                        onClick={() => setMethod(m)}
                        className="relative min-h-[44px] cursor-pointer rounded-[9px] text-sm font-semibold text-ink focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:cursor-not-allowed disabled:opacity-60"
                      >
                        {on && (
                          <motion.span
                            layoutId={reduceMotion ? undefined : 'saldo-method'}
                            className="absolute inset-0 rounded-[9px] bg-trex-forest"
                            transition={reduceMotion ? { duration: 0 } : { type: 'spring', stiffness: 380, damping: 32 }}
                          />
                        )}
                        <span className={`relative ${on ? 'text-white' : 'text-ink'}`}>{m}</span>
                      </button>
                    );
                  })}
                </div>
              </div>

              <div className="space-y-1.5">
                <label htmlFor="saldo-jumlah" className="text-sm font-medium text-ink">
                  Jumlah penarikan
                </label>
                <input
                  id="saldo-jumlah"
                  inputMode="numeric"
                  value={amountText}
                  disabled={blocked}
                  onChange={(e) => setAmountText(e.target.value.replace(/\D/g, ''))}
                  placeholder={`Minimal ${formatRupiah(minWithdraw)}`}
                  className="h-12 w-full rounded-input border border-line bg-surface px-4 font-mono text-[15px] text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
                />
                <p className="text-sm text-ink-soft">
                  {amount > 0 ? formatRupiah(amount) : `Saldo tersedia ${formatRupiah(available)}.`}
                </p>
              </div>

              <div className="space-y-1.5">
                <label htmlFor="saldo-tujuan" className="text-sm font-medium text-ink">
                  {isBank ? 'Nomor rekening SeaBank' : `Nomor ${method}`}
                </label>
                <input
                  id="saldo-tujuan"
                  inputMode="numeric"
                  value={accountNumber}
                  disabled={blocked}
                  onChange={(e) => setAccountNumber(e.target.value)}
                  placeholder={isBank ? '8-16 digit' : '08xxxxxxxxxx'}
                  className="h-12 w-full rounded-input border border-line bg-surface px-4 font-mono text-[15px] text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
                />
              </div>

              <div className="space-y-1.5">
                <label htmlFor="saldo-nama" className="text-sm font-medium text-ink">
                  Nama pemilik rekening
                </label>
                <input
                  id="saldo-nama"
                  value={accountName}
                  disabled={blocked}
                  onChange={(e) => setAccountName(e.target.value)}
                  placeholder="Sesuai nama akun kamu"
                  className="h-12 w-full rounded-input border border-line bg-surface px-4 text-[15px] text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-60"
                />
                <p className="text-sm text-ink-soft">
                  {isBank ? 'Wajib diisi untuk rekening bank.' : 'Dipakai admin untuk mencocokkan pemilik e-wallet.'}
                </p>
              </div>
            </>
          )}

          {form.status === 'error' && form.message && (
            <div role="alert" className="flex items-start gap-2 rounded-[12px] border border-trex-blush-line bg-trex-blush p-3">
              <AlertCircle className="mt-0.5 size-4 shrink-0 text-danger" aria-hidden />
              <span className="text-sm font-medium text-danger">{form.message}</span>
            </div>
          )}

          {!confirming && problem && amountText !== '' && (
            <p className="text-sm text-ink-soft">{problem}</p>
          )}

          <div className="flex flex-col gap-3 pt-1 sm:flex-row">
            {confirming ? (
              <>
                <button
                  type="button"
                  onClick={() => setConfirming(false)}
                  disabled={submitting}
                  className="min-h-[44px] flex-1 cursor-pointer rounded-btn glass px-4 font-display font-semibold text-ink transition-colors duration-300 ease-tide focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:cursor-not-allowed disabled:opacity-50"
                >
                  Ubah
                </button>
                <button
                  type="button"
                  onClick={submit}
                  disabled={submitting || !!problem}
                  className="inline-flex min-h-[44px] flex-1 cursor-pointer items-center justify-center gap-2 rounded-btn bg-trex-forest px-4 font-display font-semibold text-white transition-colors duration-300 ease-tide hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:cursor-not-allowed disabled:opacity-50"
                >
                  {submitting ? (
                    <>
                      <Loader2 className="size-4 animate-spin motion-reduce:animate-none" aria-hidden />
                      Mengirim...
                    </>
                  ) : (
                    'Konfirmasi penarikan'
                  )}
                </button>
              </>
            ) : (
              <>
                <button
                  type="button"
                  onClick={resetForm}
                  disabled={submitting}
                  className="min-h-[44px] flex-1 cursor-pointer rounded-btn glass px-4 font-display font-semibold text-ink transition-colors duration-300 ease-tide focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:cursor-not-allowed disabled:opacity-50"
                >
                  Batal
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setForm({ status: 'idle' });
                    setConfirming(true);
                  }}
                  disabled={blocked || !!problem || !accountNumber}
                  className="inline-flex min-h-[44px] flex-1 cursor-pointer items-center justify-center gap-2 rounded-btn bg-trex-forest px-4 font-display font-semibold text-white transition-colors duration-300 ease-tide hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] disabled:cursor-not-allowed disabled:opacity-50"
                >
                  Lanjut konfirmasi
                </button>
              </>
            )}
          </div>
        </motion.div>
      )}

      <section className="space-y-3">
        <h3 className="font-display text-base font-bold tracking-tight text-ink">Riwayat penarikan terbaru</h3>
        {list.length === 0 ? (
          <p className="rounded-[12px] glass p-4 text-sm text-ink-soft">Belum ada penarikan.</p>
        ) : (
          <ul className="space-y-2">
            {list.slice(0, 5).map((wd) => (
              <li key={wd.id} className="rounded-[12px] glass p-4">
                <div className="flex items-start justify-between gap-4">
                  <div className="min-w-0">
                    <p className="truncate font-semibold text-ink">
                      {wd.method} · {wd.destination}
                    </p>
                    <p className="mt-1 text-sm text-ink-soft">
                      {wd.date_label || formatDate(wd.created_at)}
                      {wd.account_name ? ` · ${wd.account_name}` : ''}
                    </p>
                  </div>
                  <div className="shrink-0 text-right">
                    <p className="font-mono text-sm font-semibold text-ink">{formatRupiah(wd.amount)}</p>
                    <div className="mt-1.5 flex justify-end">
                      <WithdrawalBadge status={wd.status} />
                    </div>
                  </div>
                </div>
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}
