'use client';

import { Activity, Check } from 'lucide-react';
import { AdminActivityLogsPanel } from '@/components/admin/AdminActivityLogsPanel';
import { AdminGuard } from '@/components/guards/AdminGuard';
import { Card } from '@/components/ui/Card';

const FITUR = [
  'Mencatat semua aksi admin: buat, ubah, hapus, dan blokir.',
  'Menyimpan admin, waktu, alamat IP, dan detail aksi.',
  'Data tersimpan sebagai jejak audit.',
  'Membantu melacak perubahan konfigurasi sistem.',
  'Bisa disaring berdasarkan admin, aksi, atau jenis data.',
];

export default function AdminActivityLogsPage() {
  return (
    <AdminGuard>
      <div className="space-y-6">
        <header className="glass rounded-card p-5 sm:p-6">
          <div className="flex items-start gap-4">
            <span
              aria-hidden
              className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Activity className="size-6" />
            </span>
            <div className="min-w-0">
              <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Activity Log</h1>
              <p className="mt-1 max-w-2xl text-sm text-ink-soft">
                Pantau seluruh aktivitas admin dan perubahan sistem dari satu tempat.
              </p>
            </div>
          </div>
        </header>

        <AdminActivityLogsPanel />

        <Card>
          <h2 className="font-display text-lg font-bold text-ink">Tentang Activity Log</h2>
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
