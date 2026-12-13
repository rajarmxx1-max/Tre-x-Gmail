'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useState } from 'react';
import { motion, useMotionValueEvent, useReducedMotion, useScroll, useSpring } from 'framer-motion';
import { Wordmark } from '@/components/brand/Wordmark';
import { ThemeToggle } from '@/components/theme/ThemeToggle';
import { ArrowRight, Footprints } from '@/components/brand/Icons';
import { easeTide } from '@/lib/motion';

const NAV = [
  { href: '/#cara-kerja', label: 'Cara kerja' },
  { href: '/#fitur', label: 'Fitur' },
  { href: '/rules', label: 'Aturan' },
];

/** Header kaca melayang: 12 px dari tepi, sembunyi saat scroll turun, muncul saat naik. */
export function SiteHeader() {
  const reduce = useReducedMotion();
  const pathname = usePathname();
  const { scrollY, scrollYProgress } = useScroll();
  const progress = useSpring(scrollYProgress, { stiffness: 180, damping: 28, mass: 0.4 });
  const [hidden, setHidden] = useState(false);
  // Fokus keyboard tidak boleh mendarat di header yang sedang tersembunyi.
  const [focusWithin, setFocusWithin] = useState(false);

  useMotionValueEvent(scrollY, 'change', (y: number) => {
    if (reduce) return;
    const prev = scrollY.getPrevious() ?? 0;
    setHidden(y > 120 && y > prev + 6);
  });

  return (
    <motion.header
      initial={false}
      animate={{ y: hidden && !focusWithin ? -112 : 0 }}
      transition={{ duration: 0.45, ease: easeTide }}
      onFocus={() => setFocusWithin(true)}
      onBlur={(event) => {
        if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setFocusWithin(false);
      }}
      className="fixed inset-x-0 top-3 z-40 px-3 md:top-4 md:px-6"
    >
      <div className="relative mx-auto flex max-w-6xl items-center justify-between gap-2 rounded-card glass-strong px-3 py-2 text-ink md:gap-3 md:px-4">
        <Link
          href="/"
          aria-label="Beranda Tre-x Gmail"
          className="-m-1 flex min-h-[44px] items-center rounded-btn p-1 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
        >
          <span className="sm:hidden">
            <Wordmark mark className="text-lg" />
          </span>
          <span className="hidden sm:inline-flex">
            <Wordmark className="text-lg md:text-xl" />
          </span>
        </Link>

        <nav aria-label="Utama" className="hidden items-center gap-1 md:flex">
          {NAV.map((item) => (
            <Link
              key={item.href}
              href={item.href}
              aria-current={item.href === pathname ? 'page' : undefined}
              className="flex min-h-[44px] items-center gap-1.5 rounded-full px-3 text-sm font-semibold text-ink-soft transition-colors hover:bg-trex-forest/10 hover:text-ink focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
            >
              {item.label === 'Aturan' && <Footprints aria-hidden className="size-4" />}
              {item.label}
            </Link>
          ))}
        </nav>

        <div className="flex items-center gap-1.5 sm:gap-2">
          <Link
            href="/rules"
            aria-label="Aturan main"
            className="grid size-11 place-items-center rounded-[10px] text-ink-soft transition-colors hover:bg-trex-forest/10 hover:text-ink focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] md:hidden"
          >
            <Footprints aria-hidden className="size-5" />
          </Link>
          <ThemeToggle />
          <Link
            href="/auth"
            className="inline-flex min-h-[44px] items-center rounded-btn px-3 text-sm font-semibold text-ink ring-1 ring-line/60 transition-colors hover:ring-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          >
            Masuk
          </Link>
          <Link
            href="/auth/daftar"
            className="inline-flex min-h-[44px] items-center gap-1.5 rounded-btn bg-trex-forest px-3.5 text-sm font-bold text-white shadow-sheen transition-transform duration-300 ease-tide hover:-translate-y-px hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-trex-paper dark:focus-visible:ring-offset-trex-jungle sm:px-4"
          >
            Daftar
            <ArrowRight aria-hidden className="hidden size-4 sm:block" />
          </Link>
        </div>

        <motion.span
          aria-hidden
          style={{ scaleX: progress }}
          className="pointer-events-none absolute inset-x-2 bottom-[3px] h-[2px] origin-left rounded-full bg-trex-fern/70"
        />
      </div>
    </motion.header>
  );
}
