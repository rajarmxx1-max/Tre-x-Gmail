'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { Wordmark } from '@/components/brand/Wordmark';
import { ThemeToggle } from '@/components/theme/ThemeToggle';
import { Button } from '@/components/ui/Button';
import { signOutEverywhere } from '@/lib/auth';

/**
 * Satu sumber daftar menu admin (CLAUDE.md §4): 18 tab, tanpa "Kejar Aktif".
 * AdminShell dan header sama-sama memakai daftar ini.
 */
export const ADMIN_NAV = [
  { href: '/admin/ringkasan', label: 'Ringkasan' },
  { href: '/admin/analytics', label: 'Analytics' },
  { href: '/admin/setoran', label: 'Setoran' },
  { href: '/admin/penarikan', label: 'Penarikan' },
  { href: '/admin/cari-gmail', label: 'Cari Gmail' },
  { href: '/admin/live-check', label: 'Check Live' },
  { href: '/admin/harga-room', label: 'Harga dan Room' },
  { href: '/admin/room-hapus', label: 'Room Hapus' },
  { href: '/admin/user', label: 'User' },
  { href: '/admin/referral', label: 'Referral' },
  { href: '/admin/laporan', label: 'Laporan' },
  { href: '/admin/log-error', label: 'Log Error' },
  { href: '/admin/activity-logs', label: 'Activity Logs' },
  { href: '/admin/batch-operations', label: 'Batch Operations' },
  { href: '/admin/device-ban', label: 'Device Ban' },
  { href: '/admin/pengaturan', label: 'Pengaturan' },
  { href: '/admin/admin', label: 'Admin' },
];

export function AdminHeader() {
  const router = useRouter();
  const pathname = usePathname();

  async function logout() {
    await signOutEverywhere();
    router.replace('/admin/login');
  }

  return (
    <header className="sticky top-0 z-30 glass-strong text-ink">
      <div className="mx-auto max-w-6xl px-4 py-3 md:px-8">
        <div className="flex items-center justify-between gap-3">
          <div className="flex items-center gap-3">
            <Link href="/admin/ringkasan" aria-label="Panel admin">
              <Wordmark className="text-xl" />
            </Link>
            <span className="rounded-full bg-trex-forest px-2.5 py-0.5 text-xs font-bold text-white">Admin</span>
          </div>
          <div className="flex items-center gap-2">
            <ThemeToggle />
            <Button variant="outline" size="sm" onClick={logout}>
              Keluar
            </Button>
          </div>
        </div>
        <nav aria-label="Menu admin" className="-mx-1 mt-2 flex gap-1 overflow-x-auto pb-1">
          {ADMIN_NAV.map((n) => {
            const on = pathname === n.href;
            return (
              <Link
                key={n.href}
                href={n.href}
                aria-current={on ? 'page' : undefined}
                className={`flex min-h-[44px] shrink-0 items-center rounded-full px-3 text-sm font-semibold transition-colors duration-300 ease-tide ${
                  on ? 'bg-trex-forest text-white' : 'text-ink-soft hover:bg-trex-forest/10 hover:text-ink'
                }`}
              >
                {n.label}
              </Link>
            );
          })}
        </nav>
      </div>
    </header>
  );
}
