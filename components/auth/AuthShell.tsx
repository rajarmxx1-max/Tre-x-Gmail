'use client';

import Link from 'next/link';
import type { ReactNode } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { Wordmark } from '@/components/brand/Wordmark';
import { Footprint } from '@/components/brand/Footprint';
import { ThemeToggle } from '@/components/theme/ThemeToggle';
import { authAside, authPanel, fadeOnly } from '@/lib/motion';

const STEPS = [
  'Setor akun Gmail lewat room Captcha atau Room Khusus.',
  'Admin memeriksa setoran, saldo masuk ke akunmu.',
  'Tarik saldo ke DANA, GoPay, atau SeaBank.',
];

const focusRing =
  'focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle';

/**
 * Kerangka halaman auth: panel kaca terpusat di atas gradien hutan purba.
 * Mobile satu kolom (panel form dulu); desktop menampilkan panel brand di kiri.
 * `admin` memakai nada sama dengan aksen merah samar, tanpa tautan daftar.
 */
export function AuthShell({
  panelTitle,
  panelText,
  variant = 'member',
  children,
}: {
  panelTitle: string;
  panelText: string;
  variant?: 'member' | 'admin';
  children: ReactNode;
}) {
  const reduce = useReducedMotion();
  const admin = variant === 'admin';

  return (
    <div className="relative isolate min-h-dvh overflow-hidden bg-trex-jungle text-trex-paper">
      {/* Latar PRD1.md §7.3: jungle, deep, forest, dengan gumpalan cahaya yang diblur kaca. */}
      <div
        aria-hidden
        className="absolute inset-0 bg-[linear-gradient(158deg,#2B1F06_0%,#6E4C00_58%,#9A6C00_100%)]"
      />
      <div aria-hidden className="absolute -left-28 -top-24 size-[26rem] rounded-full bg-trex-fern/25 blur-[90px]" />
      <div aria-hidden className="absolute -bottom-24 -right-24 size-[22rem] rounded-full bg-trex-lime/15 blur-[100px]" />
      <div aria-hidden className="absolute right-4 top-28 size-40 rounded-full bg-trex-red/10 blur-[70px]" />
      <div aria-hidden className="scale-field absolute inset-0 opacity-25" />
      <div aria-hidden className="grain absolute inset-0 opacity-[0.06]" />
      <Footprint className="pointer-events-none absolute -bottom-4 left-2 size-24 text-trex-paper/[0.07]" rotate={-16} />
      <Footprint className="pointer-events-none absolute right-6 top-1/3 hidden size-14 text-trex-paper/[0.06] md:block" rotate={22} />

      <div className="relative z-10 flex min-h-dvh flex-col">
        <header className="mx-auto flex w-full max-w-6xl items-center justify-between gap-3 px-5 py-5 md:px-8">
          <Link
            href="/"
            aria-label="Tre-x Gmail, kembali ke beranda"
            className={`rounded-input ${focusRing}`}
          >
            <Wordmark className="text-xl text-trex-paper sm:text-2xl" />
          </Link>
          <ThemeToggle />
        </header>

        <div className="mx-auto grid w-full max-w-6xl flex-1 items-center gap-8 px-5 pb-10 md:grid-cols-[minmax(0,1fr)_minmax(0,30rem)] md:gap-12 md:px-8 md:pb-16">
          {/* Panel form dulu di DOM supaya judul halaman dan urutan Tab tetap benar. */}
          <motion.section
            aria-labelledby="auth-heading"
            variants={reduce ? fadeOnly : authPanel}
            initial="hidden"
            animate="show"
            className="order-1 w-full rounded-bento glass-strong p-6 text-ink shadow-glass sm:p-8 md:order-2 md:p-10"
          >
            {children}
          </motion.section>

          <motion.aside
            variants={reduce ? fadeOnly : authAside}
            initial="hidden"
            animate="show"
            className="order-2 hidden md:order-1 md:block"
          >
            <p className="inline-flex items-center gap-2 text-xs font-semibold text-trex-lime">
              <Footprint className="size-4" rotate={12} />
              {admin ? 'Akses pengelola' : 'Penghasilan sampingan dari Gmail'}
            </p>

            <h2 className="mt-3 max-w-md font-display text-3xl font-bold leading-[1.08] tracking-tight text-trex-paper lg:text-[2.75rem]">
              {panelTitle}
            </h2>
            <p className="mt-3 max-w-md text-sm leading-relaxed text-trex-paper/85">{panelText}</p>

            {admin ? (
              <p className="mt-7 max-w-sm rounded-card glass-dark p-4 text-sm leading-relaxed text-trex-paper/90">
                Pakai akun admin milikmu sendiri. Setoran, penarikan, dan perubahan pengaturan yang
                kamu lakukan tercatat di Activity Logs.
              </p>
            ) : (
              <ul className="mt-7 space-y-3">
                {STEPS.map((step) => (
                  <li key={step} className="flex max-w-sm items-start gap-2.5 text-sm leading-relaxed text-trex-paper/90">
                    <Footprint className="mt-0.5 size-4 shrink-0 text-trex-lime" rotate={10} />
                    <span>{step}</span>
                  </li>
                ))}
              </ul>
            )}
          </motion.aside>
        </div>

        <footer className="relative z-10 mx-auto flex w-full max-w-6xl flex-wrap items-center justify-between gap-x-4 gap-y-2 border-t border-trex-paper/15 px-5 py-5 text-sm text-trex-paper/80 md:px-8">
          <p>Tre-x Gmail, setor Gmail untuk penghasilan sampingan.</p>
          <nav aria-label="Tautan informasi" className="flex flex-wrap items-center gap-4">
            <Link href="/rules" className={`inline-flex min-h-[44px] items-center rounded-input px-1 font-semibold hover:text-trex-paper ${focusRing}`}>
              Aturan
            </Link>
            <Link href="/terms" className={`inline-flex min-h-[44px] items-center rounded-input px-1 font-semibold hover:text-trex-paper ${focusRing}`}>
              Ketentuan
            </Link>
            <Link href={admin ? '/auth' : '/admin/login'} className={`inline-flex min-h-[44px] items-center rounded-input px-1 font-semibold hover:text-trex-paper ${focusRing}`}>
              {admin ? 'Masuk member' : 'Masuk admin'}
            </Link>
          </nav>
        </footer>
      </div>
    </div>
  );
}
