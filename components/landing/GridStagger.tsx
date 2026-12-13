'use client';

import type { ReactNode } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { easeTide } from '@/lib/motion';

/**
 * Versi `Stagger` yang menunggu viewport, karena grid di landing berada di bawah lipatan.
 * Anak memakai `GridCell`; reduced motion mematikan gerak dan menyisakan isi.
 */
export function GridStagger({ children, className = '' }: { children: ReactNode; className?: string }) {
  const reduce = useReducedMotion();

  return (
    <motion.div
      className={className}
      initial={reduce ? false : 'hidden'}
      whileInView={reduce ? undefined : 'show'}
      viewport={{ once: true, margin: '-8% 0px' }}
      variants={{
        hidden: {},
        show: { transition: { staggerChildren: 0.07, delayChildren: 0.05 } },
      }}
    >
      {children}
    </motion.div>
  );
}

export function GridCell({ children, className = '' }: { children: ReactNode; className?: string }) {
  const reduce = useReducedMotion();

  return (
    <motion.div
      className={className}
      variants={
        reduce
          ? undefined
          : {
              hidden: { opacity: 0, y: 18 },
              show: { opacity: 1, y: 0, transition: { duration: 0.55, ease: easeTide } },
            }
      }
    >
      {children}
    </motion.div>
  );
}
