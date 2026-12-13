'use client';

import { Search } from 'lucide-react';
import { AdminGmailSearchPanel } from '@/components/admin/AdminGmailSearchPanel';

export default function AdminCariGmailPage() {
  return (
    <div className="space-y-6">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <Search className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Cari Gmail</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Telusuri apakah sebuah email sudah pernah disetorkan ke Tre-x Gmail. Hasilnya hanya menandai email yang
              sudah tercatat, tanpa menampilkan pemiliknya.
            </p>
          </div>
        </div>
      </header>

      <AdminGmailSearchPanel />
    </div>
  );
}
