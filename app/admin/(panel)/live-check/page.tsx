'use client';

import { MailCheck } from 'lucide-react';
import { CheckerPanel } from '@/components/checker/CheckerPanel';

export default function AdminLiveCheckPage() {
  return (
    <div className="space-y-6">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <MailCheck className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Check Live</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Periksa status live sekumpulan email sekaligus. Pemeriksaan di sini tidak membuat setoran dan tidak
              mengubah saldo siapa pun.
            </p>
          </div>
        </div>
      </header>

      <CheckerPanel admin />
    </div>
  );
}
