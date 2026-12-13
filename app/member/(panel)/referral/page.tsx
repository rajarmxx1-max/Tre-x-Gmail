'use client';

import { Gift } from 'lucide-react';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { Reveal } from '@/components/motion/Reveal';
import { MemberReferralPanel } from '@/components/member/MemberReferralPanel';
import { Footprints } from '@/components/brand/Icons';

export default function ReferralPage() {
  return (
    <PanelMotion className="space-y-6">
      <Reveal>
        <header className="rounded-card glass p-5 sm:p-6">
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.2em] text-ink-soft">
            <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Referral
          </p>
          <div className="mt-3 flex items-center gap-3">
            <span
              aria-hidden
              className="grid size-11 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Gift className="size-5" />
            </span>
            <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">Program referral</h1>
          </div>
          <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
            Bagikan kode referral ke teman. Bonus masuk setelah referral memenuhi syarat yang ditetapkan admin.
          </p>
        </header>
      </Reveal>

      <Reveal delay={0.06}>
        <MemberReferralPanel />
      </Reveal>
    </PanelMotion>
  );
}
