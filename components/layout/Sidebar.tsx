'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import {
  Home,
  FileText,
  TrendingUp,
  History,
  Wallet,
  Users,
  Globe,
  Trophy,
  User,
  MessageSquare,
  LogOut,
} from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { useCallback } from 'react';

const memberNav = [
  { label: 'Beranda', href: '/member/dashboard', icon: Home },
  { label: 'Stor', href: '/member/setor-khusus', icon: FileText },
  { label: 'Cek Email', href: '/member/cek-email', icon: TrendingUp },
  { label: 'Riwayat', href: '/member/riwayat', icon: History },
  { label: 'Saldo', href: '/member/saldo', icon: Wallet },
  { label: 'Referral', href: '/member/referral', icon: Users },
  { label: 'Komunitas', href: '/member/komunitas', icon: Globe },
  { label: 'Leaderboard', href: '/member/leaderboard', icon: Trophy },
  { label: 'Profil', href: '/member/profil', icon: User },
  { label: 'Laporan', href: '/member/laporan', icon: MessageSquare },
];

export function Sidebar() {
  const pathname = usePathname();
  const isMember = pathname?.startsWith('/member');

  if (!isMember) return null;

  const handleLogout = useCallback(async () => {
    await supabase.auth.signOut();
  }, []);

  return (
    <aside className="hidden h-[calc(100dvh-4rem)] w-64 border-r border-line/20 bg-surface md:fixed md:left-0 md:top-16 md:flex md:flex-col md:overflow-y-auto">
      <nav className="flex-1 space-y-1 p-4">
        {memberNav.map((item) => {
          const Icon = item.icon;
          const isActive = pathname === item.href;
          return (
            <Link
              key={item.href}
              href={item.href}
              className={`flex items-center gap-3 rounded-lg px-3 py-2 text-sm font-medium transition-colors ${
                isActive
                  ? 'bg-trex-forest/10 text-trex-forest'
                  : 'text-ink-soft hover:bg-surface/80'
              }`}
            >
              <Icon className="h-5 w-5" />
              {item.label}
            </Link>
          );
        })}
      </nav>

      <div className="border-t border-line/20 p-4">
        <button
          onClick={handleLogout}
          className="flex w-full items-center gap-3 rounded-lg px-3 py-2 text-sm font-medium text-ink-soft hover:bg-surface/80 transition-colors"
        >
          <LogOut className="h-5 w-5" />
          Keluar
        </button>
      </div>
    </aside>
  );
}
