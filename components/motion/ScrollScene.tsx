'use client';

import { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion, useReducedMotion, useScroll } from 'framer-motion';
import { easeTide } from '@/lib/motion';
import { Footprints } from '@/components/brand/Icons';

export type SceneStep = { title: string; text: string };

/**
 * Bagian yang menempel (sticky) saat di-scroll. Setiap langkah berganti
 * mengikuti progres scroll. Tinggi bagian dihitung dari jumlah langkah.
 */
export function ScrollScene({ steps }: { steps: SceneStep[] }) {
  const ref = useRef<HTMLDivElement>(null);
  const reduce = useReducedMotion();
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start start', 'end end'] });
  const [active, setActive] = useState(0);

  useEffect(
    () =>
      scrollYProgress.on('change', (p) => {
        setActive(Math.min(steps.length - 1, Math.floor(p * steps.length)));
      }),
    [scrollYProgress, steps.length],
  );

  const current = steps[active];

  return (
    <div ref={ref} style={{ height: `${steps.length * 80}vh` }} className="relative">
      <div className="sticky top-0 flex h-dvh items-center overflow-hidden">
        <div className="mx-auto grid w-full max-w-6xl grid-cols-[auto_1fr] items-center gap-5 px-5 md:gap-12 md:px-8">
          {/* Rel progres vertikal + daftar langkah (desktop). */}
          <div className="relative flex h-[52dvh] items-center gap-5 md:gap-8">
            <div aria-hidden className="relative h-full w-px bg-line/40">
              <motion.div style={{ scaleY: scrollYProgress }} className="absolute inset-0 origin-top bg-trex-forest" />
            </div>
            <ol className="hidden w-44 flex-col justify-between gap-4 md:flex">
              {steps.map((s, i) => {
                const on = i === active;
                return (
                  <li
                    key={s.title}
                    className={`flex items-start gap-2 text-sm font-semibold transition-colors duration-300 ease-tide ${
                      on ? 'text-ink' : 'text-ink-soft/70'
                    }`}
                  >
                    <Footprints className={`mt-0.5 size-4 shrink-0 ${on ? 'text-trex-forest' : 'text-line'}`} />
                    <span className="leading-tight">{s.title}</span>
                  </li>
                );
              })}
            </ol>
          </div>

          <div className="min-w-0">
            <div className="rounded-bento glass-strong p-6 md:p-10">
              <p className="flex items-center gap-2 font-display text-sm font-semibold text-ink-soft">
                <span className="inline-flex h-6 min-w-6 items-center justify-center rounded-full bg-trex-forest px-2 text-[11px] font-bold text-white tabular">
                  {active + 1}
                </span>
                dari {steps.length}
              </p>
              <AnimatePresence mode="wait">
                <motion.div
                  key={active}
                  initial={reduce ? false : { opacity: 0, y: 24 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={reduce ? { opacity: 0 } : { opacity: 0, y: -24 }}
                  transition={{ duration: 0.45, ease: easeTide }}
                >
                  <h3 className="mt-4 font-display text-[clamp(1.9rem,4.4vw,3.4rem)] font-bold leading-[1.02] tracking-tight text-ink">
                    {current.title}
                  </h3>
                  <p className="mt-4 max-w-lg text-base leading-relaxed text-ink-soft md:text-lg">{current.text}</p>
                </motion.div>
              </AnimatePresence>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
