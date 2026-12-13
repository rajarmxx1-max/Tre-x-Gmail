'use client';

import { motion, useReducedMotion } from 'framer-motion';
import { easeTide } from '@/lib/motion';

type Tag = 'h1' | 'h2' | 'h3' | 'p';

/**
 * Judul muncul per baris saat masuk viewport. Baris ditulis eksplisit supaya
 * pemotongan tidak bergantung pada lebar huruf. Reduced motion: teks langsung tampil.
 */
export function LineReveal({
  lines,
  as = 'h2',
  className = '',
  delay = 0,
  stagger = 0.08,
}: {
  lines: string[];
  as?: Tag;
  className?: string;
  delay?: number;
  stagger?: number;
}) {
  const reduce = useReducedMotion();
  const Element = as;

  return (
    <Element aria-label={lines.join(' ')} className={className}>
      <span aria-hidden className="block">
        {lines.map((line, i) => (
          <span key={line} className="block overflow-hidden pb-[0.08em]">
            <motion.span
              className="block"
              initial={reduce ? false : { y: '110%' }}
              whileInView={{ y: '0%' }}
              viewport={{ once: true, margin: '-12% 0px' }}
              transition={{ duration: 0.9, delay: delay + i * stagger, ease: easeTide }}
            >
              {line}
            </motion.span>
          </span>
        ))}
      </span>
    </Element>
  );
}
