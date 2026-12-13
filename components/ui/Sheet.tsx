'use client';

import { useEffect, type ReactNode } from 'react';
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion';
import { easeTide } from '@/lib/motion';

/** Lembar bawah kaca yang bisa ditarik ke bawah untuk menutup. Escape juga menutup. */
export function Sheet({ open, onClose, title, children }: { open: boolean; onClose: () => void; title: string; children: ReactNode }) {
  const reduce = useReducedMotion();

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open, onClose]);

  return (
    <AnimatePresence>
      {open && (
        <div className="fixed inset-0 z-50">
          <motion.div
            aria-hidden
            className="absolute inset-0 bg-trex-jungle/40"
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            onClick={onClose}
          />
          <motion.div
            role="dialog"
            aria-modal="true"
            aria-label={title}
            drag="y"
            dragConstraints={{ top: 0, bottom: 0 }}
            dragElastic={{ top: 0, bottom: 0.4 }}
            onDragEnd={(_, info) => {
              if (info.offset.y > 120) onClose();
            }}
            initial={reduce ? { opacity: 0 } : { y: '100%' }}
            animate={reduce ? { opacity: 1 } : { y: 0 }}
            exit={reduce ? { opacity: 0 } : { y: '100%' }}
            transition={{ duration: 0.45, ease: easeTide }}
            className="absolute inset-x-0 bottom-0 mx-auto flex max-h-[82dvh] max-w-xl flex-col rounded-t-sheet glass-strong pb-[env(safe-area-inset-bottom)] text-ink shadow-lift"
          >
            <div className="flex justify-center pt-3" aria-hidden>
              <span className="h-1.5 w-12 rounded-full bg-line/70" />
            </div>
            <div className="flex items-center justify-between gap-3 px-6 pb-3 pt-2">
              <h2 className="font-display text-xl font-bold tracking-tight text-ink">{title}</h2>
              <button
                type="button"
                onClick={onClose}
                className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-btn px-3 text-sm font-semibold text-ink-soft hover:bg-trex-forest/10 hover:text-ink"
              >
                Tutup
              </button>
            </div>
            <div className="overflow-y-auto px-6 pb-8">{children}</div>
          </motion.div>
        </div>
      )}
    </AnimatePresence>
  );
}
