'use client';

import { UserRound } from 'lucide-react';
import { ProfileForm } from '@/components/member/ProfileForm';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { Reveal } from '@/components/motion/Reveal';

export default function MemberProfilPage() {
  return (
    <PanelMotion className="space-y-6">
      <Reveal>
        <header className="glass rounded-card p-5 sm:p-6">
          <div className="flex items-start gap-4">
            <span
              aria-hidden
              className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <UserRound className="size-6" />
            </span>
            <div className="min-w-0">
              <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Profil</h1>
              <p className="mt-1 max-w-2xl text-sm text-ink-soft">
                Kelola username dan nomor DANA kamu. Email akun hanya bisa dilihat, tidak bisa diubah.
              </p>
            </div>
          </div>
        </header>
      </Reveal>

      <Reveal delay={0.06}>
        <ProfileForm />
      </Reveal>
    </PanelMotion>
  );
}
