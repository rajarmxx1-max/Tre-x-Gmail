'use client';

import { useEffect } from 'react';
import { animate, motion, useMotionValue, useReducedMotion, useTransform } from 'framer-motion';
import { easeOut } from '@/lib/motion';

/** Angka yang bergulir dari nilai lama ke nilai baru saat berubah. */
export function RollNumber({ value, format, className = '' }: { value: number; format: (n: number) => string; className?: string }) {
  const reduce = useReducedMotion();
  const mv = useMotionValue(value);
  const display = useTransform(mv, (v) => format(Math.round(v)));

  useEffect(() => {
    if (reduce) {
      mv.set(value);
      return;
    }
    const controls = animate(mv, value, { duration: 0.9, ease: easeOut });
    return () => controls.stop();
  }, [value, reduce, mv]);

  return <motion.span className={`tabular-nums ${className}`}>{display}</motion.span>;
}
