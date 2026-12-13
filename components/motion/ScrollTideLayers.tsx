'use client';

import { useEffect, useRef } from 'react';
import { subscribeScrollTide } from './scrollTide';

/**
 * Lapisan parallax ringan untuk bagian "Cara kerja" (bagian sticky 320vh).
 * Elemen `[data-depth]` bergerak dengan kecepatan berbeda mengikuti nilai
 * scroll teredam. Hanya transform; tanpa render ulang React. Saat pengguna
 * meminta gerak dikurangi, lapisan tetap diam.
 */
export function ScrollTideLayers({ className = '' }: { className?: string }) {
  const root = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const node = root.current;
    if (!node) return;
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;

    const layers = Array.from(node.querySelectorAll<HTMLElement>('[data-depth]'));
    return subscribeScrollTide((value) => {
      const centered = value - 0.5;
      for (const layer of layers) {
        const depth = Number(layer.dataset.depth ?? 0);
        layer.style.transform = `translate3d(0, ${(centered * depth * 180).toFixed(2)}px, 0)`;
      }
    });
  }, []);

  return (
    <div ref={root} aria-hidden className={`pointer-events-none absolute inset-0 overflow-clip ${className}`}>
      <div className="sticky top-0 h-dvh overflow-clip">
        {/* Jejak kaki menyusuri tepi kiri. */}
        <div data-depth="0.9" className="absolute -left-6 top-16 h-[460px] w-28 text-trex-forest/25 dark:text-trex-fern/25">
          <svg viewBox="0 0 120 520" fill="currentColor" className="h-full w-full">
            {Array.from({ length: 5 }, (_, i) => {
              const x = i % 2 === 0 ? 44 : 78;
              const y = 52 + i * 104;
              return (
                <g key={i} transform={`translate(${x} ${y}) rotate(${i % 2 === 0 ? -14 : 12})`} opacity={0.9 - i * 0.12}>
                  <ellipse cx="0" cy="10" rx="19" ry="15" />
                  <ellipse cx="-16" cy="-14" rx="6.5" ry="13" transform="rotate(-28 -16 -14)" />
                  <ellipse cx="0" cy="-20" rx="6.5" ry="14" />
                  <ellipse cx="16" cy="-14" rx="6.5" ry="13" transform="rotate(28 16 -14)" />
                </g>
              );
            })}
          </svg>
        </div>

        {/* Pakis besar di tepi kanan. */}
        <div data-depth="-0.65" className="absolute -right-10 bottom-0 h-[360px] w-56 text-trex-deep/25 dark:text-trex-fern/20">
          <svg viewBox="0 0 220 340" className="h-full w-full" fill="none" stroke="currentColor" strokeWidth="5" strokeLinecap="round">
            <path d="M18 336 C 34 250 70 196 128 154" />
            {Array.from({ length: 8 }, (_, i) => {
              const t = (i + 1) / 9;
              const x = 18 + 110 * t;
              const y = 336 - 182 * t + 40 * t * t;
              const size = 30 * (1 - t * 0.5);
              return (
                <g key={i}>
                  <path d={`M${x} ${y} l ${-size} ${-size * 0.6}`} />
                  <path d={`M${x} ${y} l ${size} ${-size * 0.5}`} />
                </g>
              );
            })}
            <path d="M74 272 C 96 240 128 226 170 220" opacity="0.6" />
          </svg>
        </div>

        {/* Garis lapisan fosil di belakang judul. */}
        <div data-depth="0.35" className="absolute inset-x-0 top-0 h-56 text-trex-sage/40 dark:text-trex-fern/20">
          <svg viewBox="0 0 1200 220" preserveAspectRatio="none" className="h-full w-full" fill="none" stroke="currentColor" strokeWidth="1.5">
            <path d="M-40 70 C 180 26 340 92 560 54 C 780 18 940 84 1240 40" />
            <path d="M-40 122 C 200 84 360 142 600 108 C 840 74 980 132 1240 96" opacity="0.7" />
            <path d="M-40 176 C 220 142 380 196 620 166 C 860 136 1000 188 1240 152" opacity="0.45" />
          </svg>
        </div>
      </div>
    </div>
  );
}
