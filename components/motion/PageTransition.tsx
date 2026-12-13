'use client';

import type { ReactNode } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { easeTide, pageVariants } from '@/lib/motion';

/**
 * Transisi antar halaman: cinematic (opacity + y + soft blur).
 * Dipasang lewat template.tsx di public / member / admin.
 */
export function PageTransition({ children }: { children: ReactNode }) {
  const reduce = useReducedMotion();

  if (reduce) {
    return (
      <motion.div
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        transition={{ duration: 0.2 }}
      >
        {children}
      </motion.div>
    );
  }

  return (
    <motion.div
      variants={pageVariants}
      initial="initial"
      animate="enter"
      exit="exit"
      transition={{ ease: easeTide }}
    >
      {children}
    </motion.div>
  );
}
