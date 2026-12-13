'use client';

import { History } from 'lucide-react';
import { RiwayatList } from '@/components/member/RiwayatList';
import { MemberGuard } from '@/components/guards/MemberGuard';
import { MemberShell } from '@/components/member/MemberShell';
import { Footprints } from '@/components/brand/Icons';

export default function RiwayatPage() {
  return (
    <MemberGuard>
      <MemberShell>
        <header className="mb-6 rounded-card glass p-5 sm:p-6">
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.2em] text-ink-soft">
            <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Riwayat
          </p>
          <div className="mt-3 flex items-center gap-3">
            <span
              aria-hidden
              className="grid size-11 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <History className="size-5" />
            </span>
            <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">Riwayat setoran</h1>
          </div>
          <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
            Semua setoran kamu dan status verifikasinya, termasuk alasan bila ditolak.
          </p>
        </header>

        <section className="rounded-card glass p-4 md:p-6">
          <RiwayatList />
        </section>
      </MemberShell>
    </MemberGuard>
  );
}
