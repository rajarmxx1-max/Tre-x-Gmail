'use client';

import { useEffect, useRef } from 'react';
import { animate, useReducedMotion } from 'framer-motion';
import { easeOut } from '@/lib/motion';

/** Angka yang berhitung ke nilai baru. Teks ditulis langsung ke DOM: tanpa render ulang per frame. */
export function MoneyCount({ value, format }: { value: number; format: (n: number) => string }) {
  const ref = useRef<HTMLSpanElement>(null);
  const shown = useRef(value);
  const reduce = useReducedMotion();

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    if (reduce || shown.current === value) {
      shown.current = value;
      el.textContent = format(value);
      return;
    }
    const controls = animate(shown.current, value, {
      duration: 1.1,
      ease: easeOut,
      onUpdate: (v) => {
        shown.current = v;
        el.textContent = format(Math.round(v));
      },
      onComplete: () => {
        shown.current = value;
        el.textContent = format(value);
      },
    });
    return () => controls.stop();
    // format sengaja tidak jadi dependensi: fungsi murni yang dikirim inline.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value, reduce]);

  return <span ref={ref}>{format(value)}</span>;
}
