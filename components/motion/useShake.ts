'use client';

import { useAnimationControls, useReducedMotion } from 'framer-motion';

/** Getar halus untuk validasi salah. Dimatikan bila pengguna meminta gerak dikurangi. */
export function useShake() {
  const controls = useAnimationControls();
  const reduce = useReducedMotion();

  const shake = () => {
    if (reduce) return;
    controls.start({
      x: [0, -6, 6, -4, 4, 0],
      transition: { duration: 0.42, ease: 'easeInOut' },
    });
  };

  return { controls, shake };
}
