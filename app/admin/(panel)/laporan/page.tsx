'use client';

import { Flag } from 'lucide-react';
import { AdminReportList } from '@/components/admin/AdminReportList';

export default function AdminLaporanPage() {
  return (
    <div className="space-y-6">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <Flag className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Laporan</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Baca laporan yang dikirim member dan kirim balasan dari sini. Status laporan berubah menjadi sudah
              dibalas setelah balasan terkirim.
            </p>
          </div>
        </div>
      </header>

      <AdminReportList />
    </div>
  );
}
