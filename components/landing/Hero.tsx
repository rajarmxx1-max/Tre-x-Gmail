'use client';

import dynamic from 'next/dynamic';
import Link from 'next/link';
import { useRef } from 'react';
import { motion, useReducedMotion, useScroll, useTransform } from 'framer-motion';
import { SplitText } from '@/components/motion/SplitText';
import { HeroStill } from '@/components/landing/HeroStill';
import { Aurora } from '@/components/ui/Aurora';
import { Magnetic } from '@/components/ui/Magnetic';
import { ArrowDown, ArrowRight, ClawMark, Footprints, KeyRound, ShieldCheck, ToothEdge, Wallet } from '@/components/brand/Icons';
import { easeOut } from '@/lib/motion';

// Scene 3D dimuat di klien saja; sebelum siap, gambar statis kaca yang tampil.
const HeroVisual = dynamic(() => import('@/components/landing/HeroVisual').then((m) => m.HeroVisual), {
  ssr: false,
  loading: () => <HeroStill />,
});

const CHIPS = [
  { icon: ShieldCheck, label: 'Diperiksa admin', text: 'Setiap setoran diverifikasi' },
  { icon: Wallet, label: 'Tarik ke dompet', text: 'DANA, GoPay, SeaBank' },
  { icon: KeyRound, label: 'Room Khusus', text: 'Dibuka dan ditutup admin' },
];

export function Hero() {
  const ref = useRef<HTMLElement>(null);
  const reduce = useReducedMotion();
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start start', 'end start'] });
  const contentY = useTransform(scrollYProgress, [0, 1], reduce ? [0, 0] : [0, -70]);
  const visualY = useTransform(scrollYProgress, [0, 1], reduce ? [0, 0] : [0, 46]);
  const wordY = useTransform(scrollYProgress, [0, 1], reduce ? [0, 0] : [0, 120]);

  return (
    <section
      ref={ref}
      data-fx-hero
      className="relative isolate overflow-hidden bg-trex-jungle bg-gradient-to-br from-trex-jungle via-trex-deep to-trex-forest pb-24 pt-28 text-trex-paper md:pb-32 md:pt-36"
    >
      <Aurora />
      <div aria-hidden className="scale-field pointer-events-none absolute inset-0 opacity-[0.5]" />
      <div aria-hidden className="grain pointer-events-none absolute inset-0 opacity-[0.06]" />

      {/* Kata merek raksasa sebagai lapisan parallax paling belakang. */}
      <motion.div
        aria-hidden
        style={{ y: wordY }}
        className="pointer-events-none absolute inset-x-0 top-[8dvh] select-none text-center font-display text-[clamp(5rem,22vw,17rem)] font-bold leading-none tracking-[-0.04em]"
      >
        <span className="text-transparent" style={{ WebkitTextStroke: '1px rgba(201,185,140,0.22)' }}>
          TRE-X
        </span>
      </motion.div>

      <motion.div
        style={{ y: contentY }}
        className="relative z-10 mx-auto grid max-w-6xl items-center gap-12 px-5 md:grid-cols-[1.05fr_0.95fr] md:gap-10 md:px-8"
      >
        <div data-fx-hero-copy>
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.22em] text-trex-sage">
            <span className="inline-block size-1.5 rounded-full bg-trex-lime" aria-hidden />
            FAST • SECURE • TRUSTED
          </p>

          <SplitText
            as="h1"
            text="Setor Gmail. Dapatkan saldo. Tarik ke dompet."
            className="mt-5 max-w-[19ch] font-display text-[clamp(2.5rem,5.4vw,4.6rem)] font-bold leading-[1] tracking-[-0.03em]"
          />

          <motion.p
            initial={reduce ? false : { opacity: 0, y: 16 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.8, delay: 0.85, ease: easeOut }}
            className="mt-6 max-w-lg text-lg leading-relaxed text-trex-paper/85"
          >
            Platform setor Gmail untuk penghasilan sampingan. Admin memeriksa setiap setoran, saldo bertambah sesuai
            harga, lalu kamu tarik ke DANA, GoPay, atau SeaBank.
          </motion.p>

          <motion.div
            initial={reduce ? false : { opacity: 0, y: 16 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.8, delay: 1, ease: easeOut }}
            className="mt-9 flex flex-wrap items-center gap-3"
          >
            <Magnetic>
              <Link
                href="/auth/daftar"
                className="inline-flex min-h-[48px] items-center gap-2 rounded-btn bg-trex-forest px-6 font-display text-base font-bold text-white shadow-[0_18px_40px_-18px_rgba(154,108,0,0.9)] shadow-sheen transition-transform duration-300 ease-tide hover:-translate-y-px hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle"
              >
                Mulai sekarang
                <ArrowRight aria-hidden className="size-4" />
              </Link>
            </Magnetic>
            <Link
              href="/rules"
              className="inline-flex min-h-[48px] items-center gap-2 rounded-btn px-5 font-semibold text-trex-paper ring-1 ring-trex-paper/30 transition-colors hover:bg-trex-paper/10 hover:ring-trex-paper/60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle"
            >
              <Footprints aria-hidden className="size-4" />
              Pelajari aturan
            </Link>
          </motion.div>

          <div className="mt-6 flex flex-wrap items-center gap-x-6 gap-y-2 text-sm text-trex-paper/70">
            <p className="flex items-center gap-2">
              <ShieldCheck aria-hidden className="size-4 text-trex-lime" />
              Duplikat ditolak otomatis sebelum masuk ke admin.
            </p>
            <Link
              href="#cara-kerja"
              className="inline-flex min-h-[44px] items-center gap-1.5 font-semibold text-trex-paper/80 underline-offset-4 hover:text-trex-paper hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle"
            >
              Lihat cara kerja
              <ArrowDown aria-hidden className="size-4" />
            </Link>
          </div>
        </div>

        <motion.div
          style={{ y: visualY }}
          initial={reduce ? false : { opacity: 0, scale: 0.96 }}
          animate={{ opacity: 1, scale: 1 }}
          transition={{ duration: 0.9, delay: 0.35, ease: easeOut }}
          className="relative mx-auto w-full max-w-[440px] md:max-w-none"
        >
          <div data-fx-hero-visual className="relative overflow-hidden rounded-bento glass-dark p-2.5 shadow-lift">
            <ClawMark className="pointer-events-none absolute right-2 top-2 z-10 size-10 text-trex-lime/40" />
            <HeroVisual />
          </div>

          <ul className="mt-4 grid gap-2 sm:grid-cols-3 lg:absolute lg:-bottom-8 lg:-left-8 lg:mt-0 lg:w-[min(360px,104%)] lg:grid-cols-1">
            {CHIPS.map(({ icon: Icon, label, text }, i) => (
              <motion.li
                key={label}
                initial={reduce ? false : { opacity: 0, x: -14 }}
                animate={{ opacity: 1, x: 0 }}
                transition={{ duration: 0.6, delay: 0.6 + i * 0.12, ease: easeOut }}
                className="flex items-center gap-3 rounded-btn glass-strong px-3 py-2.5 text-ink"
              >
                <span className="grid size-9 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:text-trex-lime">
                  <Icon aria-hidden className="size-[18px]" />
                </span>
                <span className="min-w-0">
                  <span className="block text-[13px] font-bold leading-tight">{label}</span>
                  <span className="block text-[11px] font-medium leading-tight text-ink-soft">{text}</span>
                </span>
              </motion.li>
            ))}
          </ul>
        </motion.div>
      </motion.div>

      <ToothEdge className="absolute inset-x-0 bottom-0 z-10 h-4 w-full text-bg" />
    </section>
  );
}
