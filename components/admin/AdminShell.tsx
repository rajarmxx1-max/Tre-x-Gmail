'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import type { ReactNode } from 'react';
import { Wordmark } from '@/components/brand/Wordmark';
import { ThemeToggle } from '@/components/theme/ThemeToggle';
import { Button } from '@/components/ui/Button';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { signOutEverywhere } from '@/lib/auth';
import { ADMIN_NAV } from './AdminHeader';

/**
 * Shell admin: latar jungle lebih gelap (PRD1.md §8.3), sidebar kaca,
 * dan bilah bawah kaca yang bisa digeser berisi semua menu.
 */
export function AdminShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();

  async function logout() {
    await signOutEverywhere();
    router.replace('/admin/login');
  }

  return (
    <div className="relative min-h-dvh text-ink">
      <div aria-hidden className="pointer-events-none fixed inset-0 -z-10 bg-bg">
        <div className="absolute -right-32 top-0 size-[40vmax] rounded-full bg-trex-fern/10 blur-[110px]" />
        <div className="absolute bottom-0 left-0 size-[32vmax] rounded-full bg-trex-lime/10 blur-[110px]" />
        <div className="grain absolute inset-0 opacity-[0.05]" />
      </div>

      <header className="sticky top-0 z-30 glass-strong">
        <div className="mx-auto flex max-w-7xl items-center justify-between gap-3 px-4 py-2.5 md:px-6">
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
      </header>

      <div className="mx-auto flex max-w-7xl gap-6">
        {/* Sidebar kaca (desktop): semua tab terlihat tanpa mengubah daftar. */}
        <aside className="sticky top-[68px] hidden h-[calc(100dvh-68px)] w-56 shrink-0 md:block">
          <nav aria-label="Menu admin" className="h-full space-y-0.5 overflow-y-auto rounded-card glass p-3">
            {ADMIN_NAV.map((item) => {
              const on = pathname === item.href || pathname.startsWith(item.href + '/');
              return (
                <Link
                  key={item.href}
                  href={item.href}
                  aria-current={on ? 'page' : undefined}
                  className={`flex min-h-[44px] items-center rounded-full px-3 text-sm font-medium transition-colors duration-300 ease-tide ${
                    on ? 'bg-trex-forest text-white shadow-sheen' : 'text-ink-soft hover:bg-trex-forest/10 hover:text-ink'
                  }`}
                >
                  {item.label}
                </Link>
              );
            })}
          </nav>
        </aside>

        <main className="min-w-0 flex-1 px-4 py-6 pb-28 md:px-6 md:pb-10">
          <PanelMotion key={pathname}>{children}</PanelMotion>
        </main>
      </div>

      {/* Bilah bawah kaca (ponsel): semua menu bisa digeser. */}
      <div className="fixed inset-x-3 bottom-3 z-30 rounded-sheet glass-strong px-2 py-2 shadow-lift md:hidden">
        <div className="flex gap-1 overflow-x-auto">
          {ADMIN_NAV.map((item) => {
            const on = pathname === item.href || pathname.startsWith(item.href + '/');
            return (
              <Link
                key={item.href}
                href={item.href}
                aria-current={on ? 'page' : undefined}
                className={`flex min-h-[44px] shrink-0 items-center rounded-full px-3 text-xs font-semibold transition-colors ${
                  on ? 'bg-trex-forest text-white' : 'text-ink-soft hover:bg-trex-forest/10'
                }`}
              >
                {item.label}
              </Link>
            );
          })}
        </div>
      </div>
    </div>
  );
}
