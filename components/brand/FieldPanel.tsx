'use client';

import Image from 'next/image';
import { motion, useReducedMotion } from 'framer-motion';
import { easeOut } from '@/lib/motion';
import { Wordmark } from './Wordmark';

/** Panel kiri untuk halaman auth: gambar brand sebagai latar dengan overlay gelap. */
export function FieldPanel({ title, text }: { title: string; text: string }) {
  const reduce = useReducedMotion();

  return (
    <div className="relative flex min-h-[280px] flex-col justify-between overflow-hidden rounded-bento bg-trex-jungle p-7 text-trex-paper md:min-h-[560px] md:p-12">
      <Image
        src="/brand/tre-x-512.png"
        alt=""
        aria-hidden
        fill
        priority
        sizes="(min-width: 768px) 45vw, 100vw"
        className="object-cover object-top opacity-70"
      />
      <div aria-hidden className="absolute inset-0 bg-[linear-gradient(160deg,rgba(43,31,6,0.85),rgba(110,76,0,0.6))]" />
      <div aria-hidden className="scale-field pointer-events-none absolute inset-0 opacity-40" />

      <motion.div
        initial={reduce ? false : { opacity: 0, y: 14 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.6, ease: easeOut }}
        className="relative z-10"
      >
        <Wordmark className="text-3xl text-trex-paper md:text-4xl" />
      </motion.div>

      <div className="relative z-10 max-w-md">
        <motion.h1
          initial={reduce ? false : { opacity: 0, y: 18 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.7, delay: 0.1, ease: easeOut }}
          className="font-display text-4xl font-bold leading-[1.02] tracking-tight md:text-6xl"
        >
          {title}
        </motion.h1>
        <p className="mt-4 text-base text-trex-paper/85 md:text-lg">{text}</p>
        <p className="mt-6 text-xs font-semibold tracking-[0.18em] text-trex-paper/70">FAST • SECURE • TRUSTED</p>
      </div>
    </div>
  );
}
