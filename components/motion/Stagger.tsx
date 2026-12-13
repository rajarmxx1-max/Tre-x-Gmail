'use client';

import type { ReactNode } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { fadeOnly, staggerContainer, staggerItem } from '@/lib/motion';

/** Container stagger: grid, list, tab content */
export function Stagger({
  children,
  className = '',
  delay = 0,
}: {
  children: ReactNode;
  className?: string;
  delay?: number;
}) {
  const reduce = useReducedMotion();
  return (
    <motion.div
      className={className}
      variants={reduce ? fadeOnly : staggerContainer}
      initial="hidden"
      animate="show"
      transition={reduce ? undefined : { delayChildren: delay }}
    >
      {children}
    </motion.div>
  );
}

/** Item di dalam Stagger */
export function StaggerItem({
  children,
  className = '',
}: {
  children: ReactNode;
  className?: string;
}) {
  const reduce = useReducedMotion();
  return (
    <motion.div className={className} variants={reduce ? fadeOnly : staggerItem}>
      {children}
    </motion.div>
  );
}
