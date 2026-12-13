'use client';

import Link from 'next/link';
import { Wallet } from 'lucide-react';
import { SaldoWidget } from '@/components/member/SaldoWidget';
import { MemberGuard } from '@/components/guards/MemberGuard';
import { MemberShell } from '@/components/member/MemberShell';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { Reveal } from '@/components/motion/Reveal';
import { ArrowRight, Footprints } from '@/components/brand/Icons';
import { useSettings } from '@/hooks/useSettings';
import { formatRupiah } from '@/lib/format';

export default function SaldoPage() {
  const { settings } = useSettings();

  return (
    <MemberGuard>
      <MemberShell>
        <PanelMotion className="space-y-6">
          <Reveal>
            <header className="rounded-card glass p-5 sm:p-6">
              <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.2em] text-ink-soft">
                <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
                Saldo
              </p>
              <div className="mt-3 flex items-center gap-3">
                <span
                  aria-hidden
                  className="grid size-11 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
                >
                  <Wallet className="size-5" />
                </span>
                <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">Saldo dan penarikan</h1>
              </div>
              <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
                Pantau saldo, ajukan penarikan ke dompet digital, lalu ikuti statusnya sampai cair.
              </p>
            </header>
          </Reveal>

          <section className="rounded-card glass p-4 md:p-6">
            <SaldoWidget />
          </section>

          <Reveal>
            <section className="rounded-card glass-tint-green p-6">
              <h2 className="font-display text-lg font-bold tracking-tight text-ink">Informasi penarikan</h2>
              <ul className="mt-3 space-y-2 text-sm leading-relaxed text-ink-soft">
                <li>Minimal penarikan {formatRupiah(Math.max(1000, settings?.minWithdraw ?? 1000))}.</li>
                <li>Metode yang tersedia: DANA, GoPay, dan SeaBank.</li>
                <li>Satu member hanya punya satu penarikan aktif dalam satu waktu.</li>
                <li>Nama pemilik rekening wajib sama dengan nama akun kamu.</li>
                <li>Penarikan yang datanya tidak sesuai dapat ditolak admin.</li>
              </ul>
              <Link
                href="/member/laporan"
                className="mt-4 inline-flex min-h-[44px] items-center gap-2 rounded-btn px-1 font-display text-sm font-semibold text-trex-forest underline underline-offset-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
              >
                Ada kendala penarikan? Kirim laporan
                <ArrowRight className="size-4" aria-hidden />
              </Link>
            </section>
          </Reveal>
        </PanelMotion>
      </MemberShell>
    </MemberGuard>
  );
}
