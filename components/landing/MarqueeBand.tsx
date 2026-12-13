'use client';

import { useState } from 'react';
import { Pause, Play } from 'lucide-react';
import { Marquee } from '@/components/ui/Marquee';

const ROW_ONE = ['Setor Captcha', 'Room Khusus', 'Cek live email', 'Referral', 'Leaderboard'];
const ROW_TWO = ['Tarik ke DANA', 'Tarik ke GoPay', 'Tarik ke SeaBank', 'Komunitas', 'Laporan'];

/**
 * Pita teks bergulir miring: metode penarikan dan jenis setoran yang tersisa.
 * Tombol jeda memenuhi syarat gerak panjang; isi tetap terbaca pembaca layar lewat daftar sr-only.
 */
export function MarqueeBand() {
  const [paused, setPaused] = useState(false);

  return (
    <section aria-label="Yang bisa dilakukan di Tre-x Gmail" className="relative overflow-hidden bg-bg py-8 md:py-12">
      <div aria-hidden className="pointer-events-none absolute inset-x-0 top-0 h-px bg-line/30" />
      <ul className="sr-only">
        {[...ROW_ONE, ...ROW_TWO].map((item) => (
          <li key={item}>{item}</li>
        ))}
      </ul>

      <div className="mx-auto max-w-6xl px-4 md:px-8">
        <div className="relative -rotate-1">
          <div className="rounded-bento glass px-2 py-5 text-trex-deep dark:text-trex-paper">
            {paused ? (
              <div aria-hidden className="flex flex-wrap items-center justify-center gap-x-6 gap-y-2 px-3 py-2">
                {[...ROW_ONE, ...ROW_TWO].map((item) => (
                  <span key={item} className="font-display text-lg font-bold tracking-tight">
                    {item}
                  </span>
                ))}
              </div>
            ) : (
              <div className="space-y-2">
                <Marquee items={ROW_ONE} speed={38} />
                <Marquee items={ROW_TWO} reverse speed={44} />
              </div>
            )}
          </div>

          <button
            type="button"
            onClick={() => setPaused((value) => !value)}
            aria-pressed={paused}
            aria-label={paused ? 'Jalankan teks berjalan' : 'Jeda teks berjalan'}
            className="absolute -top-3 right-3 z-10 grid size-11 place-items-center rounded-full glass-strong text-ink transition-colors hover:text-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          >
            {paused ? <Play className="size-4" aria-hidden /> : <Pause className="size-4" aria-hidden />}
          </button>
        </div>
      </div>
    </section>
  );
}
