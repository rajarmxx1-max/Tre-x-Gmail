'use client';

import { motion, useReducedMotion } from 'framer-motion';
import { Footprints } from '@/components/brand/Icons';

/** Teks berjalan tanpa henti. Reduced motion: diam. Dekoratif, jadi disembunyikan dari pembaca layar. */
export function Marquee({
  items,
  reverse = false,
  speed = 30,
  className = '',
}: {
  items: string[];
  reverse?: boolean;
  speed?: number;
  className?: string;
}) {
  const reduce = useReducedMotion();
  const row = (
    <div className="flex shrink-0 items-center gap-8 pr-8">
      {items.map((t, i) => (
        <span
          key={i}
          className="flex items-center gap-8 whitespace-nowrap font-display text-[clamp(1.6rem,4vw,3rem)] font-bold tracking-tight"
        >
          {t}
          <Footprints rotate={i % 2 ? 12 : -12} className="size-7 shrink-0 text-trex-fern/80" />
        </span>
      ))}
    </div>
  );

  return (
    <div aria-hidden className={`overflow-hidden ${className}`}>
      <motion.div
        className="flex w-max"
        animate={reduce ? undefined : { x: reverse ? ['-50%', '0%'] : ['0%', '-50%'] }}
        transition={{ duration: speed, ease: 'linear', repeat: Infinity }}
      >
        {row}
        {row}
      </motion.div>
    </div>
  );
}
