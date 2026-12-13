'use client';

import { Wallet } from 'lucide-react';
import { AdminWithdrawalList } from '@/components/admin/AdminWithdrawalList';

export default function AdminPenarikanPage() {
  return (
    <div className="space-y-6">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <Wallet className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Penarikan</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Periksa permintaan penarikan ke DANA, GoPay, atau SeaBank. Saldo member baru dipotong saat penarikan
              kamu setujui; penarikan yang ditolak hanya berubah status.
            </p>
          </div>
        </div>
      </header>

      <AdminWithdrawalList />
    </div>
  );
}
