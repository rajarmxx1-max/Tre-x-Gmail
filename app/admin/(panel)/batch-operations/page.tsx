'use client';

import { Check, Zap } from 'lucide-react';
import { AdminBatchOperationsPanel } from '@/components/admin/AdminBatchOperationsPanel';
import { AdminGuard } from '@/components/guards/AdminGuard';
import { Card } from '@/components/ui/Card';

const FITUR = [
  'Jalankan operasi bulk untuk banyak member sekaligus.',
  'Suspend atau aktifkan banyak member dengan cepat.',
  'Pantau kemajuan operasi secara langsung.',
  'Lihat riwayat semua operasi batch yang pernah dijalankan.',
  'Lacak operasi yang gagal beserta alasannya.',
];

export default function AdminBatchOperationsPage() {
  return (
    <AdminGuard>
      <div className="space-y-6">
        <header className="glass rounded-card p-5 sm:p-6">
          <div className="flex items-start gap-4">
            <span
              aria-hidden
              className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Zap className="size-6" />
            </span>
            <div className="min-w-0">
              <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Batch Operations</h1>
              <p className="mt-1 max-w-2xl text-sm text-ink-soft">
                Jalankan aksi massal untuk banyak member sekaligus, lengkap dengan pemantauan kemajuan.
              </p>
            </div>
          </div>
        </header>

        <AdminBatchOperationsPanel />

        <Card>
          <h2 className="font-display text-lg font-bold text-ink">Tentang Batch Operations</h2>
          <ul className="mt-4 space-y-2.5">
            {FITUR.map((t) => (
              <li key={t} className="flex gap-2.5 text-sm leading-relaxed text-ink-soft">
                <Check className="mt-0.5 size-4 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
                <span>{t}</span>
              </li>
            ))}
          </ul>
        </Card>
      </div>
    </AdminGuard>
  );
}
