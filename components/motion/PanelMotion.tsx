'use client';

import type { ReactNode } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { dashboardIn, fadeOnly, scaleIn } from '@/lib/motion';

/**
 * Wrapper konten dashboard (member & admin).
 * Referensi scrolltide: soft rise + blur clear on enter.
 */
export function PanelMotion({
  children,
  className = '',
  mode = 'dashboard',
}: {
  children: ReactNode;
  className?: string;
  mode?: 'dashboard' | 'scale';
}) {
  const reduce = useReducedMotion();
  const variants = reduce ? fadeOnly : mode === 'scale' ? scaleIn : dashboardIn;

  return (
    <motion.div
      className={className}
      variants={variants}
      initial="hidden"
      animate="show"
    >
      {children}
    </motion.div>
  );
}
