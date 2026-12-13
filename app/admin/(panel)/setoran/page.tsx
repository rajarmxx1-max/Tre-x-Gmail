'use client';

import { Inbox } from 'lucide-react';
import { AdminSetoranList } from '@/components/admin/AdminSetoranList';

export default function AdminSetoranPage() {
  return (
    <div className="space-y-6">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <Inbox className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Setoran</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Tinjau setoran Gmail dan Captcha yang masuk, lalu setujui atau tolak dengan alasan yang jelas.
            </p>
          </div>
        </div>
      </header>

      <AdminSetoranList />
    </div>
  );
}
