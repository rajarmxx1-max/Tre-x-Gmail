'use client';

import type { ReactNode, PointerEvent as ReactPointerEvent } from 'react';
import { motion, useMotionTemplate, useMotionValue } from 'framer-motion';

/** Sorotan lembut yang mengikuti kursor. Hanya untuk mouse. */
export function Spotlight({ children, className = '' }: { children: ReactNode; className?: string }) {
  const x = useMotionValue(0);
  const y = useMotionValue(0);
  const o = useMotionValue(0);
  const background = useMotionTemplate`radial-gradient(460px circle at ${x}px ${y}px, rgba(255,255,255,0.28), transparent 68%)`;

  function onMove(e: ReactPointerEvent<HTMLDivElement>) {
    if (e.pointerType !== 'mouse') return;
    const r = e.currentTarget.getBoundingClientRect();
    x.set(e.clientX - r.left);
    y.set(e.clientY - r.top);
    o.set(1);
  }

  return (
    <div onPointerMove={onMove} onPointerLeave={() => o.set(0)} className={`relative ${className}`}>
      <motion.div aria-hidden className="pointer-events-none absolute inset-0" style={{ background, opacity: o }} />
      <div className="relative h-full">{children}</div>
    </div>
  );
}
