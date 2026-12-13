'use client';

import { Shield } from 'lucide-react';
import { AdminDeviceBanPanel } from '@/components/admin/AdminDeviceBanPanel';
import { AdminGuard } from '@/components/guards/AdminGuard';

export default function AdminDeviceBanPage() {
  return (
    <AdminGuard>
      <div className="space-y-6">
        <header className="glass rounded-card p-5 sm:p-6">
          <div className="flex items-start gap-4">
            <span
              aria-hidden
              className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Shield className="size-6" />
            </span>
            <div className="min-w-0">
              <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Device Ban</h1>
              <p className="mt-1 max-w-2xl text-sm text-ink-soft">
                Kelola dan pantau pemblokiran perangkat untuk menjaga keamanan aplikasi.
              </p>
            </div>
          </div>
        </header>

        <AdminDeviceBanPanel />
      </div>
    </AdminGuard>
  );
}
