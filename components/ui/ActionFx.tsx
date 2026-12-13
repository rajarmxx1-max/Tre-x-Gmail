'use client';

import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion';
import { easeOut, easeTide } from '@/lib/motion';

type State = { phase: 'busy'; label: string } | { phase: 'ok'; title: string; sub?: string } | null;
type Api = {
  /** Overlay proses. Mematikannya tidak menimpa layar sukses yang sedang tampil. */
  processing: (on: boolean, label?: string) => void;
  celebrate: (title: string, sub?: string) => void;
};

const Ctx = createContext<Api | null>(null);
const PARTICLES = Array.from({ length: 16 }, (_, i) => (i / 16) * Math.PI * 2);

/** Animasi premium untuk setor dan tarik: ring proses berputar, lalu ring emas, centang tergambar, dan percikan. */
export function FxProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<State>(null);
  const timer = useRef<number>(0);
  const reduce = useReducedMotion();

  const processing = useCallback<Api['processing']>((on, label = 'Memproses…') => {
    setState((s) => (on ? (s?.phase === 'ok' ? s : { phase: 'busy', label }) : s?.phase === 'busy' ? null : s));
  }, []);
  const celebrate = useCallback<Api['celebrate']>((title, sub) => {
    window.clearTimeout(timer.current);
    setState({ phase: 'ok', title, sub });
    timer.current = window.setTimeout(() => setState(null), 2800);
  }, []);
  useEffect(() => () => window.clearTimeout(timer.current), []);

  const api = useMemo(() => ({ processing, celebrate }), [processing, celebrate]);

  return (
    <Ctx.Provider value={api}>
      {children}
      <AnimatePresence>
        {state && (
          <motion.div
            key="fx"
            role="status"
            aria-live="polite"
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.3, ease: easeTide }}
            onClick={() => state.phase === 'ok' && setState(null)}
            className="fixed inset-0 z-[70] grid place-items-center bg-trex-jungle/55 px-6 backdrop-blur-md"
          >
            <motion.div
              initial={reduce ? false : { opacity: 0, y: 24, scale: 0.94 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              exit={reduce ? undefined : { opacity: 0, y: -12, scale: 0.97 }}
              transition={{ duration: 0.55, ease: easeOut }}
              className="relative flex w-[min(88vw,340px)] flex-col items-center overflow-hidden rounded-bento glass-strong px-8 pb-8 pt-9 text-center text-ink shadow-lift"
            >
              {!reduce && (
                <motion.span
                  aria-hidden
                  className="pointer-events-none absolute -top-16 left-1/2 size-56 -translate-x-1/2 rounded-full bg-trex-lime/40 blur-3xl"
                  animate={{ opacity: [0.35, 0.8, 0.35], scale: [1, 1.15, 1] }}
                  transition={{ duration: 2.6, repeat: Infinity, ease: 'easeInOut' }}
                />
              )}
              <div className="relative size-28">
                {state.phase === 'busy' ? <Orbit reduce={!!reduce} /> : <Burst reduce={!!reduce} />}
              </div>
              <p className="relative mt-5 font-display text-xl font-bold tracking-tight">
                {state.phase === 'busy' ? state.label : state.title}
              </p>
              {state.phase === 'ok' && state.sub && (
                <motion.p
                  initial={reduce ? false : { opacity: 0, y: 8 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{ delay: 0.75, duration: 0.5, ease: easeOut }}
                  className="relative mt-1.5 text-sm text-ink-soft"
                >
                  {state.sub}
                </motion.p>
              )}
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>
    </Ctx.Provider>
  );
}

function Orbit({ reduce }: { reduce: boolean }) {
  return (
    <svg viewBox="0 0 100 100" className="size-full" aria-hidden>
      <circle cx="50" cy="50" r="42" fill="none" strokeWidth="5" className="stroke-trex-fern/25" />
      <motion.g
        style={{ originX: '50px', originY: '50px' }}
        animate={reduce ? undefined : { rotate: 360 }}
        transition={{ duration: 1.2, repeat: Infinity, ease: 'linear' }}
      >
        <circle cx="50" cy="50" r="42" fill="none" strokeWidth="5" strokeLinecap="round" strokeDasharray="70 200" className="stroke-trex-fern" />
        <circle cx="50" cy="8" r="4.5" className="fill-trex-lime" />
      </motion.g>
      <motion.circle
        cx="50"
        cy="50"
        r="10"
        className="fill-trex-forest dark:fill-trex-lime"
        animate={reduce ? undefined : { scale: [0.7, 1, 0.7], opacity: [0.6, 1, 0.6] }}
        style={{ originX: '50px', originY: '50px' }}
        transition={{ duration: 1.4, repeat: Infinity, ease: 'easeInOut' }}
      />
    </svg>
  );
}

function Burst({ reduce }: { reduce: boolean }) {
  return (
    <>
      {!reduce &&
        PARTICLES.map((a, i) => (
          <motion.span
            key={i}
            aria-hidden
            className={`absolute left-1/2 top-1/2 -ml-1 -mt-1 rounded-full ${i % 2 ? 'size-1.5 bg-trex-fern' : 'size-2 bg-trex-lime'}`}
            initial={{ x: 0, y: 0, opacity: 1, scale: 1 }}
            animate={{ x: Math.cos(a) * 92, y: Math.sin(a) * 92, opacity: 0, scale: 0.3 }}
            transition={{ duration: 0.95, delay: 0.42, ease: easeOut }}
          />
        ))}
      <svg viewBox="0 0 100 100" className="relative size-full" aria-hidden>
        <motion.circle
          cx="50"
          cy="50"
          r="42"
          fill="none"
          strokeWidth="5"
          strokeLinecap="round"
          className="stroke-trex-fern"
          style={{ rotate: -90, originX: '50px', originY: '50px' }}
          pathLength={1}
          strokeDasharray={1}
          initial={reduce ? false : { strokeDashoffset: 1 }}
          animate={{ strokeDashoffset: 0 }}
          transition={{ duration: 0.6, ease: easeOut }}
        />
        <motion.circle
          cx="50"
          cy="50"
          r="34"
          className="fill-trex-fern/20"
          initial={reduce ? false : { scale: 0 }}
          animate={{ scale: 1 }}
          style={{ originX: '50px', originY: '50px' }}
          transition={{ duration: 0.5, delay: 0.3, ease: easeOut }}
        />
        <motion.path
          d="M33 52 L45 64 L69 38"
          fill="none"
          strokeWidth="7"
          strokeLinecap="round"
          strokeLinejoin="round"
          className="stroke-trex-forest dark:stroke-trex-lime"
          pathLength={1}
          strokeDasharray={1}
          initial={reduce ? false : { strokeDashoffset: 1 }}
          animate={{ strokeDashoffset: 0 }}
          transition={{ duration: 0.45, delay: 0.5, ease: easeOut }}
        />
      </svg>
    </>
  );
}

export function useFx(): Api {
  const ctx = useContext(Ctx);
  if (!ctx) throw new Error('useFx harus dipakai di dalam FxProvider.');
  return ctx;
}
