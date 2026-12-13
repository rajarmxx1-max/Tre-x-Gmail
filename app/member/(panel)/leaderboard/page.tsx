'use client';

import { Trophy } from 'lucide-react';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { Reveal } from '@/components/motion/Reveal';
import { MemberLeaderboard } from '@/components/member/MemberLeaderboard';
import { Card } from '@/components/ui/Card';
import { Footprints } from '@/components/brand/Icons';

export default function LeaderboardPage() {
  return (
    <PanelMotion className="space-y-6">
      <Reveal>
        <header className="rounded-card glass p-5 sm:p-6">
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.2em] text-ink-soft">
            <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Peringkat
          </p>
          <div className="mt-3 flex items-center gap-3">
            <span
              aria-hidden
              className="grid size-11 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Trophy className="size-5" />
            </span>
            <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">Leaderboard</h1>
          </div>
          <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
            Peringkat dihitung dari jumlah setoran yang sudah diterima admin. Baris kamu ditandai hijau.
          </p>
        </header>
      </Reveal>

      <Reveal delay={0.06}>
        <Card>
          <MemberLeaderboard />
        </Card>
      </Reveal>

      <Reveal delay={0.1}>
        <section className="rounded-card glass-tint-green p-5">
          <h2 className="font-display text-base font-bold tracking-tight text-ink">Cara peringkat dihitung</h2>
          <p className="mt-2 text-sm leading-relaxed text-ink-soft">
            Satu setoran berstatus diterima atau selesai dihitung satu poin. Email dan data pribadi tidak pernah
            ditampilkan, hanya nama pengguna.
          </p>
        </section>
      </Reveal>
    </PanelMotion>
  );
}
