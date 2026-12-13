'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { useCallback, useState, type ReactNode } from 'react';
import { Wordmark } from '@/components/brand/Wordmark';
import { ThemeToggle } from '@/components/theme/ThemeToggle';
import { useRoleContext } from '@/components/guards/AccessGate';
import { Sheet } from '@/components/ui/Sheet';
import { ToastProvider } from '@/components/ui/Toast';
import { FxProvider } from '@/components/ui/ActionFx';
import { useNotifications } from '@/hooks/useNotifications';
import { formatDateTime } from '@/lib/format';
import { signOutEverywhere } from '@/lib/auth';
import { RulesSheet } from './RulesSheet';
import { WelcomePopup } from './WelcomePopup';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { Footprints } from '@/components/brand/Icons';

export const NAV = [
  { href: '/member/dashboard', label: 'Beranda', short: 'Beranda', d: 'M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z' },
  { href: '/member/setor-captcha', label: 'Stor Captcha', short: 'Captcha', d: 'M4 4h16v16H4zM8 9h8M8 13h5' },
  { href: '/member/setor-khusus', label: 'Room Khusus', short: 'Khusus', d: 'M4 4h16v16H4zM9 10h6M12 7v9' },
  { href: '/member/cek-email', label: 'Checker', short: 'Checker', d: 'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM21 21l-4.3-4.3' },
  { href: '/member/riwayat', label: 'Riwayat', short: 'Riwayat', d: 'M4 12a8 8 0 1 0 2.3-5.6M4 4v4h4M12 8v4l3 2' },
  { href: '/member/saldo', label: 'Saldo', short: 'Saldo', d: 'M3 7h15a3 3 0 0 1 3 3v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2zM16 13h2' },
  { href: '/member/referral', label: 'Referral', short: 'Referral', d: 'M8 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM2 21a6 6 0 0 1 12 0M17 4a4 4 0 0 1 0 8M22 21a6 6 0 0 0-4-5.7' },
  { href: '/member/komunitas', label: 'Komunitas', short: 'Komunitas', d: 'M4 4h16v12H8l-4 4z' },
  { href: '/member/leaderboard', label: 'Leaderboard', short: 'Peringkat', d: 'M4 20V10h4v10M10 20V4h4v16M16 20v-7h4v7' },
  { href: '/member/laporan', label: 'Laporan', short: 'Laporan', d: 'M5 3h14v18l-7-4-7 4z' },
  { href: '/member/profil', label: 'Profil', short: 'Profil', d: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4 21a8 8 0 0 1 16 0' },
];

const PRIMARY = ['/member/dashboard', '/member/setor-khusus', '/member/riwayat', '/member/saldo'];

const BELL = 'M6 8a6 6 0 1 1 12 0c0 6 2.5 7.5 2.5 7.5h-17S6 14 6 8zM10 19a2 2 0 0 0 4 0';
const MENU = 'M4 7h16M4 12h16M4 17h16';

function Icon({ d, className = 'size-5' }: { d: string; className?: string }) {
  return (
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.8} strokeLinecap="round" strokeLinejoin="round" aria-hidden className={className}>
      <path d={d} />
    </svg>
  );
}

function Bell({ unread, onClick }: { unread: number; onClick: () => void }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={`Notifikasi${unread > 0 ? `, ${unread} belum dibaca` : ''}`}
      className="relative grid size-11 place-items-center rounded-btn glass text-ink hover:border-trex-fern/50"
    >
      <Icon d={BELL} />
      {unread > 0 && (
        <span className="absolute -right-1 -top-1 grid min-w-5 place-items-center rounded-full bg-trex-red-ink px-1 text-[11px] font-bold leading-5 text-white">
          {unread > 9 ? '9+' : unread}
        </span>
      )}
    </button>
  );
}

/**
 * Kerangka panel member: sidebar kaca di desktop, dock kaca melayang di ponsel,
 * dan lonceng notifikasi. Satu sumber menu: NAV.
 */
export function MemberShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const { profile } = useRoleContext();
  const [collapsed, setCollapsed] = useState(false);
  const [notifOpen, setNotifOpen] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const [rulesOpen, setRulesOpen] = useState(false);
  const notif = useNotifications(!!profile);
  const closeNotif = useCallback(() => setNotifOpen(false), []);

  async function logout() {
    await signOutEverywhere();
    router.replace('/auth');
  }

  const bottom = NAV.filter((n) => PRIMARY.includes(n.href));

  return (
    <ToastProvider>
      <FxProvider>
      <div className="relative min-h-dvh">
        {/* Latar hutan tipis supaya kaca punya sesuatu untuk diblur. */}
        <div aria-hidden className="pointer-events-none fixed inset-0 -z-10 bg-bg">
          <div className="absolute -left-24 top-0 size-[36vmax] rounded-full bg-trex-fern/15 blur-[100px]" />
          <div className="absolute bottom-0 right-0 size-[30vmax] rounded-full bg-trex-lime/10 blur-[100px]" />
          <div className="grain absolute inset-0 opacity-[0.05]" />
        </div>

        <aside
          className={`fixed inset-y-0 left-0 z-30 hidden flex-col glass text-ink transition-[width] duration-300 ease-tide md:flex ${
            collapsed ? 'w-20' : 'w-60'
          }`}
        >
          <div className={`flex items-center gap-2 px-4 py-5 ${collapsed ? 'justify-center' : 'justify-between'}`}>
            {!collapsed && (
              <Link href="/member/dashboard" aria-label="Beranda member">
                <Wordmark className="text-xl" />
              </Link>
            )}
            <button
              type="button"
              onClick={() => setCollapsed((c) => !c)}
              aria-label={collapsed ? 'Buka menu' : 'Ciutkan menu'}
              aria-expanded={!collapsed}
              className="grid size-11 place-items-center rounded-btn text-ink-soft ring-1 ring-line/50 hover:bg-trex-forest/10 hover:text-ink"
            >
              <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
                <path d={collapsed ? 'M9 6l6 6-6 6' : 'M15 6l-6 6 6 6'} />
              </svg>
            </button>
          </div>
          <nav aria-label="Menu member" className="flex-1 space-y-1 overflow-y-auto px-3 pb-3">
            {NAV.map((item) => {
              const on = pathname === item.href;
              return (
                <Link
                  key={item.href}
                  href={item.href}
                  aria-label={item.label}
                  aria-current={on ? 'page' : undefined}
                  className={`flex min-h-[44px] items-center gap-3 rounded-full px-3 text-[15px] font-medium transition-colors duration-300 ease-tide ${
                    on
                      ? 'bg-trex-forest text-white shadow-sheen'
                      : 'text-ink-soft hover:bg-trex-forest/10 hover:text-ink'
                  } ${collapsed ? 'justify-center' : ''}`}
                >
                  <Icon d={item.d} />
                  {!collapsed && item.label}
                </Link>
              );
            })}
            <button
              type="button"
              onClick={() => setRulesOpen(true)}
              className={`flex min-h-[44px] w-full items-center gap-3 rounded-full px-3 text-[15px] font-medium text-ink-soft hover:bg-trex-forest/10 hover:text-ink ${
                collapsed ? 'justify-center' : ''
              }`}
            >
              <Icon d="M4 5a2 2 0 0 1 2-2h13v18H6a2 2 0 0 1-2-2zM8 7h7M8 11h7" />
              {!collapsed && 'Peraturan'}
            </button>
          </nav>
          <div className={`flex items-center gap-2 border-t border-line/40 p-3 ${collapsed ? 'flex-col' : ''}`}>
            <Bell unread={notif.unread} onClick={() => { setNotifOpen(true); notif.reload(); }} />
            {!collapsed && (
              <button
                type="button"
                onClick={logout}
                className="min-h-[44px] flex-1 rounded-btn text-sm font-semibold text-ink ring-1 ring-line/50 hover:bg-trex-red/10 hover:text-danger"
              >
                Keluar
              </button>
            )}
          </div>
        </aside>

        <div className={`transition-[padding] duration-300 ease-tide ${collapsed ? 'md:pl-20' : 'md:pl-60'}`}>
          <header className="sticky top-0 z-20 glass-strong text-ink md:hidden">
            <div className="flex items-center justify-between gap-3 px-4 py-2.5">
              <Link href="/member/dashboard" aria-label="Beranda member">
                <Wordmark className="text-xl" />
              </Link>
              <div className="flex items-center gap-2">
                <Bell unread={notif.unread} onClick={() => { setNotifOpen(true); notif.reload(); }} />
                <ThemeToggle />
              </div>
            </div>
          </header>
          <main className="mx-auto max-w-5xl px-5 pb-32 pt-6 md:px-8 md:pb-16 md:pt-10">
            <PanelMotion>{children}</PanelMotion>
          </main>
        </div>

        <nav
          aria-label="Menu member ponsel"
          className="fixed bottom-4 left-1/2 z-30 flex w-[min(94vw,440px)] -translate-x-1/2 items-center justify-between gap-1 rounded-sheet glass-strong p-2 text-ink shadow-lift md:hidden"
        >
          {bottom.map((item) => {
            const on = pathname === item.href;
            return (
              <Link
                key={item.href}
                href={item.href}
                aria-current={on ? 'page' : undefined}
                className={`relative flex h-14 flex-1 flex-col items-center justify-center gap-0.5 rounded-btn text-[10px] font-semibold transition-colors ${
                  on ? 'bg-trex-forest text-white' : 'text-ink-soft'
                }`}
              >
                <Icon d={item.d} className="size-5" />
                {item.short}
                {on && <span aria-hidden className="absolute -top-0.5 size-1.5 rounded-full bg-trex-lime animate-pulse-dot" />}
              </Link>
            );
          })}
          <button
            type="button"
            onClick={() => setMenuOpen(true)}
            className="flex h-14 flex-1 flex-col items-center justify-center gap-0.5 rounded-btn text-[10px] font-semibold text-ink-soft"
            aria-label="Menu lainnya"
          >
            <Icon d={MENU} className="size-5" />
            Menu
          </button>
        </nav>

        <Sheet open={menuOpen} onClose={() => setMenuOpen(false)} title="Menu">
          <div className="grid grid-cols-2 gap-2">
            {NAV.filter((n) => !PRIMARY.includes(n.href)).map((n) => (
              <Link
                key={n.href}
                href={n.href}
                onClick={() => setMenuOpen(false)}
                className={`flex min-h-[52px] items-center gap-3 rounded-btn px-3 text-sm font-semibold ring-1 transition-colors ${
                  pathname === n.href
                    ? 'bg-trex-forest text-white ring-transparent'
                    : 'glass text-ink ring-line/40 hover:ring-trex-fern/50'
                }`}
              >
                <Icon d={n.d} />
                {n.label}
              </Link>
            ))}
            <button
              type="button"
              onClick={() => {
                setMenuOpen(false);
                setRulesOpen(true);
              }}
              className="flex min-h-[52px] items-center gap-3 rounded-btn glass px-3 text-sm font-semibold text-ink ring-1 ring-line/40"
            >
              <Icon d="M4 5a2 2 0 0 1 2-2h13v18H6a2 2 0 0 1-2-2zM8 7h7M8 11h7" />
              Peraturan
            </button>
          </div>
          <button
            type="button"
            onClick={logout}
            className="mt-4 min-h-[48px] w-full rounded-btn glass-tint-red text-sm font-semibold text-danger"
          >
            Keluar
          </button>
        </Sheet>

        <Sheet open={notifOpen} onClose={closeNotif} title="Notifikasi">
          {notif.error && <p className="text-sm font-medium text-danger">{notif.error}</p>}
          {notif.items === null ? (
            <p className="flex items-center gap-2 text-ink-soft">
              <Footprints className="size-4 text-trex-forest" />
              Memuat notifikasi…
            </p>
          ) : notif.items.length === 0 ? (
            <p className="text-ink-soft">Belum ada notifikasi.</p>
          ) : (
            <ul className="space-y-3">
              {notif.items.map((n) => (
                <li key={n.id}>
                  <button
                    type="button"
                    onClick={() => notif.markRead(n.id)}
                    className={`block w-full rounded-card p-4 text-left ring-1 transition-colors ${
                      n.is_read ? 'glass ring-line/30' : 'glass-tint-green ring-trex-fern/40'
                    }`}
                  >
                    <p className="font-semibold text-ink">{n.title}</p>
                    <p className="mt-1 text-sm leading-relaxed text-ink-soft">{n.body}</p>
                    <p className="mt-2 text-xs text-ink-soft">{formatDateTime(n.created_at)}</p>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </Sheet>

        <RulesSheet open={rulesOpen} onClose={() => setRulesOpen(false)} />
        <WelcomePopup />
      </div>
      </FxProvider>
    </ToastProvider>
  );
}
