'use client';

import { Gift } from 'lucide-react';
import { AdminReferralPanel } from '@/components/admin/AdminReferralPanel';
import { AdminGuard } from '@/components/guards/AdminGuard';

export default function AdminReferralPage() {
  return (
    <AdminGuard>
      <div className="space-y-6">
        <header className="glass rounded-card p-5 sm:p-6">
          <div className="flex items-start gap-4">
            <span
              aria-hidden
              className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Gift className="size-6" />
            </span>
            <div className="min-w-0">
              <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Kelola Referral</h1>
              <p className="mt-1 max-w-2xl text-sm text-ink-soft">
                Atur bonus referral dan pembayaran ke member dari satu tempat.
              </p>
            </div>
          </div>
        </header>

        <AdminReferralPanel />
      </div>
    </AdminGuard>
  );
}
