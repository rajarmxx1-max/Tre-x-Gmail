'use client';

import { useEffect, useRef } from 'react';
import { animate, motion, useInView, useMotionValue, useReducedMotion, useTransform } from 'framer-motion';
import { easeOut } from '@/lib/motion';

/** Angka naik dari 0 saat masuk viewport. Sekali saja. */
export function CountUp({ to, duration = 1.6, className = '' }: { to: number; duration?: number; className?: string }) {
  const ref = useRef<HTMLSpanElement>(null);
  const inView = useInView(ref, { once: true, margin: '-10% 0px' });
  const reduce = useReducedMotion();
  const value = useMotionValue(0);
  const display = useTransform(value, (v) => Math.round(v).toLocaleString('id-ID'));

  useEffect(() => {
    if (!inView) return;
    if (reduce) {
      value.set(to);
      return;
    }
    const controls = animate(value, to, { duration, ease: easeOut });
    return () => controls.stop();
  }, [inView, to, duration, reduce, value]);

  return (
    <motion.span ref={ref} className={`tabular-nums ${className}`}>
      {display}
    </motion.span>
  );
}
