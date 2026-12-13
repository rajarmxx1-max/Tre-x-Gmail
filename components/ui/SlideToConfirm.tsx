'use client';

import { useRef } from 'react';
import { animate, motion, useMotionValue } from 'framer-motion';
import { ArrowRight } from '@/components/brand/Icons';

const HANDLE = 48;

/**
 * Geser sampai ujung untuk konfirmasi. Keyboard: Enter atau Spasi juga mengonfirmasi,
 * supaya aksi tidak hanya bisa lewat gestur.
 */
export function SlideToConfirm({ label, onConfirm, disabled = false }: { label: string; onConfirm: () => void; disabled?: boolean }) {
  const trackRef = useRef<HTMLDivElement>(null);
  const x = useMotionValue(0);

  function maxX() {
    return trackRef.current ? trackRef.current.clientWidth - HANDLE - 8 : 0;
  }

  function confirm() {
    const max = maxX();
    animate(x, max, { duration: 0.15 });
    onConfirm();
    window.setTimeout(() => animate(x, 0, { type: 'spring', stiffness: 400, damping: 32 }), 600);
  }

  function onDragEnd() {
    const max = maxX();
    if (max > 0 && x.get() >= max * 0.85) {
      confirm();
    } else {
      animate(x, 0, { type: 'spring', stiffness: 400, damping: 32 });
    }
  }

  return (
    <div
      ref={trackRef}
      className={`relative h-14 overflow-hidden rounded-btn glass ring-1 ring-trex-forest/20 ${disabled ? 'opacity-50' : ''}`}
    >
      <span aria-hidden className="absolute inset-0 grid place-items-center pl-8 text-sm font-semibold text-ink-soft">
        {label}
      </span>
      <motion.button
        type="button"
        aria-label={`${label}. Geser atau tekan Enter untuk konfirmasi.`}
        disabled={disabled}
        drag={disabled ? false : 'x'}
        dragConstraints={trackRef}
        dragElastic={0}
        dragMomentum={false}
        onDragEnd={onDragEnd}
        onKeyDown={(e) => {
          if ((e.key === 'Enter' || e.key === ' ') && !disabled) {
            e.preventDefault();
            confirm();
          }
        }}
        style={{ x }}
        className="absolute left-1 top-1 grid h-12 w-12 touch-none place-items-center rounded-[10px] bg-trex-forest text-white shadow-sheen disabled:pointer-events-none"
      >
        <ArrowRight className="size-5" />
      </motion.button>
    </div>
  );
}
