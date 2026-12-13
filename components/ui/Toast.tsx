'use client';

import { createContext, useCallback, useContext, useState, type ReactNode } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Check, Close, Footprints } from '@/components/brand/Icons';

type Tone = 'ok' | 'error' | 'info';
type Item = { id: number; text: string; tone: Tone };
type Push = (text: string, tone?: Tone) => void;

const ToastCtx = createContext<Push | null>(null);

const TONE: Record<Tone, { icon: typeof Check; ring: string; text: string }> = {
  ok: { icon: Check, ring: 'ring-trex-fern/50', text: 'text-ink' },
  error: { icon: Close, ring: 'ring-trex-red/40', text: 'text-danger' },
  info: { icon: Footprints, ring: 'ring-trex-sage/45', text: 'text-ink' },
};

/** Tumpukan notifikasi singkat. Status selalu ikon + teks, bukan warna saja. */
export function ToastProvider({ children }: { children: ReactNode }) {
  const [items, setItems] = useState<Item[]>([]);

  const push = useCallback<Push>((text, tone = 'info') => {
    const id = Date.now() + Math.random();
    setItems((s) => [...s.slice(-2), { id, text, tone }]);
    window.setTimeout(() => setItems((s) => s.filter((i) => i.id !== id)), 3600);
  }, []);

  return (
    <ToastCtx.Provider value={push}>
      {children}
      <div
        aria-live="polite"
        className="pointer-events-none fixed bottom-28 left-1/2 z-[60] flex w-[min(92vw,420px)] -translate-x-1/2 flex-col gap-2 md:bottom-6 md:left-auto md:right-6 md:translate-x-0"
      >
        <AnimatePresence>
          {items.map((i) => {
            const tone = TONE[i.tone];
            const Icon = tone.icon;
            return (
              <motion.div
                key={i.id}
                layout
                initial={{ opacity: 0, y: -10 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -8 }}
                transition={{ duration: 0.32, ease: [0.22, 1, 0.36, 1] }}
                className={`flex items-start gap-2.5 rounded-btn glass-strong px-4 py-3 text-sm font-semibold ring-1 shadow-glass-sm ${tone.ring} ${tone.text}`}
              >
                <Icon className="mt-0.5 size-4 shrink-0" />
                <span>{i.text}</span>
              </motion.div>
            );
          })}
        </AnimatePresence>
      </div>
    </ToastCtx.Provider>
  );
}

export function useToast(): Push {
  const ctx = useContext(ToastCtx);
  if (!ctx) throw new Error('useToast harus dipakai di dalam ToastProvider.');
  return ctx;
}
