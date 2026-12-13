'use client';

import { motion, useReducedMotion } from 'framer-motion';
import { easeOut } from '@/lib/motion';

type Props = {
  text: string;
  as?: 'h1' | 'h2' | 'p';
  className?: string;
  delay?: number;
  stagger?: number;
};

/** Teks muncul per kata dari bawah garis potong. Satu kali saat mount. */
export function SplitText({ text, as = 'h2', className = '', delay = 0, stagger = 0.07 }: Props) {
  const reduce = useReducedMotion();
  const Tag = as;

  return (
    <Tag aria-label={text} className={className}>
      {text.split(' ').map((word, i) => (
        <span key={i} aria-hidden className="mr-[0.25em] inline-block overflow-hidden pb-[0.08em] align-bottom">
          <motion.span
            className="inline-block"
            initial={reduce ? false : { y: '105%' }}
            animate={{ y: '0%' }}
            transition={{ duration: 0.9, delay: delay + i * stagger, ease: easeOut }}
          >
            {word}
          </motion.span>
        </span>
      ))}
    </Tag>
  );
}
