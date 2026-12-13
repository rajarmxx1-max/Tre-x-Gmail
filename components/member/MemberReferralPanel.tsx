'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, Check, CheckCircle2, Copy, Gift, RefreshCw, Users } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { toUserMessage } from '@/lib/rpc';
import { formatDate, formatRupiah } from '@/lib/format';
import { easeTide } from '@/lib/motion';
import { useRoleContext } from '@/components/guards/AccessGate';
import { useSettings } from '@/hooks/useSettings';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { useToast } from '@/components/ui/Toast';

type ReferralRow = {
  referred_email: string;
  referred_username: string;
  valid: boolean;
  valid_at: string | null;
  created_at: string;
};

type PayoutRow = { paid_batches: number; total_paid: number };

/**
 * Program referral: kode = username member. Data dibaca langsung dari tabel
 * `referrals` dan `referral_payouts` (RLS membatasi ke pemilik). Tidak ada angka karangan.
 */
export function MemberReferralPanel() {
  const { profile } = useRoleContext();
  const toast = useToast();
  const reduce = useReducedMotion();
  const { settings } = useSettings();

  const [rows, setRows] = useState<ReferralRow[] | null>(null);
  const [payout, setPayout] = useState<PayoutRow>({ paid_batches: 0, total_paid: 0 });
  const [error, setError] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);

  const code = profile?.username ?? '';
  const target = Math.max(1, settings?.referralTarget ?? 1);
  const bonus = settings?.referralBonus ?? 0;

  const load = useCallback(async () => {
    if (!profile?.email) return;
    setError(null);
    const email = profile.email.toLowerCase();
    const [refs, payouts] = await Promise.all([
      supabase
        .from('referrals')
        .select('referred_email,referred_username,valid,valid_at,created_at')
        .eq('referrer_email', email)
        .order('created_at', { ascending: false }),
      supabase.from('referral_payouts').select('paid_batches,total_paid').eq('owner_email', email).maybeSingle(),
    ]);

    if (refs.error) {
      setError(toUserMessage(refs.error));
      return;
    }
    if (payouts.error) {
      setError(toUserMessage(payouts.error));
      return;
    }
    setRows((refs.data ?? []) as ReferralRow[]);
    setPayout({
      paid_batches: Number((payouts.data as PayoutRow | null)?.paid_batches ?? 0),
      total_paid: Number((payouts.data as PayoutRow | null)?.total_paid ?? 0),
    });
  }, [profile?.email]);

  useEffect(() => {
    load();
  }, [load]);

  async function copyCode() {
    if (!code) return;
    try {
      await navigator.clipboard.writeText(code);
      setCopied(true);
      toast('Kode referral disalin.', 'ok');
      window.setTimeout(() => setCopied(false), 2000);
    } catch {
      toast('Peramban menolak akses papan klip. Salin kode secara manual.', 'error');
    }
  }

  if (rows === null && !error) {
    return (
      <div className="space-y-4" aria-busy="true">
        <div className="grid gap-4 sm:grid-cols-3">
          <Skeleton className="h-28" />
          <Skeleton className="h-28" />
          <Skeleton className="h-28" />
        </div>
        <Skeleton className="h-32" />
        <Skeleton className="h-40" />
      </div>
    );
  }

  const validCount = rows?.filter((r) => r.valid).length ?? 0;
  const totalCount = rows?.length ?? 0;
  const progress = Math.min(100, Math.round((validCount / target) * 100));

  return (
    <div className="space-y-6">
      {error && (
        <div role="alert" className="flex flex-wrap items-start gap-2 rounded-[12px] border border-trex-blush-line bg-trex-blush p-3">
          <AlertCircle className="mt-0.5 size-4 shrink-0 text-danger" aria-hidden />
          <p className="min-w-0 flex-1 text-sm font-medium text-danger">{error}</p>
          <button
            type="button"
            onClick={load}
            className="inline-flex min-h-[44px] cursor-pointer items-center gap-1.5 rounded-full px-3 text-sm font-semibold text-danger underline underline-offset-2 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          >
            <RefreshCw className="size-4" aria-hidden />
            Coba lagi
          </button>
        </div>
      )}

      <motion.div
        initial={reduce ? false : { opacity: 0, y: 14 }}
        animate={{ opacity: 1, y: 0 }}
        transition={reduce ? { duration: 0 } : { duration: 0.5, ease: easeTide }}
        className="grid gap-4 sm:grid-cols-3"
      >
        <div className="rounded-card glass p-5">
          <div className="flex items-start justify-between gap-3">
            <div>
              <p className="text-sm font-semibold text-ink-soft">Total referral</p>
              <p className="mt-2 font-display text-2xl font-bold tabular text-ink">{totalCount}</p>
            </div>
            <Users className="size-8 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
          </div>
        </div>

        <div className="rounded-card glass p-5">
          <div className="flex items-start justify-between gap-3">
            <div>
              <p className="text-sm font-semibold text-ink-soft">Referral valid</p>
              <p className="mt-2 font-display text-2xl font-bold tabular text-ink">{validCount}</p>
              <p className="mt-1 text-sm text-ink-soft">Target {target} referral.</p>
            </div>
            <CheckCircle2 className="size-8 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
          </div>
        </div>

        <div className="rounded-card glass p-5">
          <div className="flex items-start justify-between gap-3">
            <div>
              <p className="text-sm font-semibold text-ink-soft">Bonus diterima</p>
              <p className="mt-2 font-display text-2xl font-bold tabular text-ink">{formatRupiah(payout.total_paid)}</p>
              <p className="mt-1 text-sm text-ink-soft">
                {bonus > 0 ? `Bonus per referral valid ${formatRupiah(bonus)}.` : 'Bonus mengikuti pengaturan admin.'}
              </p>
            </div>
            <Gift className="size-8 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
          </div>
        </div>
      </motion.div>

      <Card className="space-y-4">
        <div>
          <h2 className="font-display text-lg font-bold tracking-tight text-ink">Kode referral kamu</h2>
          <p className="mt-1 text-sm text-ink-soft">
            Bagikan kode ini ke teman. Kolom referral di halaman daftar diisi dengan kode tersebut.
          </p>
        </div>

        <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
          <div className="flex min-h-[48px] flex-1 items-center rounded-input border border-line bg-surface px-4">
            <span className="font-mono text-lg font-bold tracking-wide text-ink">{code || '-'}</span>
          </div>
          <Button
            onClick={copyCode}
            disabled={!code}
            icon={copied ? <Check className="size-4" /> : <Copy className="size-4" />}
          >
            {copied ? 'Tersalin' : 'Salin kode'}
          </Button>
        </div>

        <div>
          <div className="flex items-center justify-between gap-3 text-sm">
            <span className="text-ink-soft">Progres menuju target</span>
            <span className="font-semibold tabular text-ink">
              {validCount} / {target}
            </span>
          </div>
          <div className="mt-2 h-2 overflow-hidden rounded-full bg-line/50" role="progressbar" aria-valuenow={validCount} aria-valuemin={0} aria-valuemax={target} aria-label="Progres referral valid">
            <div className="h-full rounded-full bg-trex-fern transition-[width] duration-500 ease-tide" style={{ width: `${progress}%` }} />
          </div>
        </div>
      </Card>

      <section className="space-y-3">
        <h2 className="font-display text-lg font-bold tracking-tight text-ink">Daftar referral</h2>
        {rows && rows.length > 0 ? (
          <ul className="space-y-2">
            {rows.map((r) => (
              <li key={r.referred_email} className="rounded-[12px] glass p-4">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="min-w-0">
                    <p className="truncate font-semibold text-ink">{r.referred_username || r.referred_email}</p>
                    <p className="mt-1 truncate text-sm text-ink-soft">{r.referred_email}</p>
                    <p className="mt-1 text-sm text-ink-soft">Terdaftar {formatDate(r.created_at)}</p>
                  </div>
                  <span
                    className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-semibold ${
                      r.valid
                        ? 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35'
                        : 'bg-trex-sage/20 text-ink ring-1 ring-trex-sage/40'
                    }`}
                  >
                    {r.valid ? <Check className="size-3.5" aria-hidden /> : null}
                    {r.valid ? 'Valid' : 'Menunggu'}
                  </span>
                </div>
              </li>
            ))}
          </ul>
        ) : (
          <p className="rounded-[12px] glass p-4 text-sm text-ink-soft">
            Belum ada referral. Bagikan kode kamu untuk mulai mengumpulkan bonus.
          </p>
        )}
      </section>
    </div>
  );
}
