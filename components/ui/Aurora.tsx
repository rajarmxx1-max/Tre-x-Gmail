'use client';

import { motion, useReducedMotion } from 'framer-motion';

// Tiga gumpalan hutan + satu titik merah samar di sudut (PRD1.md §7.3).
const BLOBS = [
  { cls: 'left-[-14%] top-[-16%] h-[54vmax] w-[54vmax] bg-trex-forest/60', x: [0, 60, -30, 0], y: [0, 40, 80, 0], dur: 18 },
  { cls: 'right-[-16%] top-[16%] h-[46vmax] w-[46vmax] bg-trex-fern/35', x: [0, -70, 20, 0], y: [0, -50, 30, 0], dur: 22 },
  { cls: 'left-[26%] bottom-[-24%] h-[42vmax] w-[42vmax] bg-trex-lime/20', x: [0, 40, -40, 0], y: [0, -30, 20, 0], dur: 26 },
  { cls: 'right-[4%] bottom-[2%] h-[18vmax] w-[18vmax] bg-trex-red/10', x: [0, 20, -10, 0], y: [0, -16, 12, 0], dur: 30 },
];

/** Latar aurora dan grain. Hanya memakai warna palet T-Rex; gerak pelan dan dimatikan bila diminta. */
export function Aurora() {
  const reduce = useReducedMotion();
  return (
    <div aria-hidden className="pointer-events-none absolute inset-0 overflow-hidden">
      {BLOBS.map((b, i) => (
        <motion.div
          key={i}
          className={`absolute rounded-full blur-[90px] ${b.cls}`}
          animate={reduce ? undefined : { x: b.x, y: b.y }}
          transition={{ duration: b.dur, repeat: Infinity, ease: 'easeInOut' }}
        />
      ))}
      <div className="grain absolute inset-0 opacity-[0.08] mix-blend-overlay" />
    </div>
  );
}
