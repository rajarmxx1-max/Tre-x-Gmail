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
  Settings,
  Bell,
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
];

export function MobileNav() {
  const pathname = usePathname();
  const isMember = pathname?.startsWith('/member');

  if (!isMember) return null;

  const handleLogout = useCallback(async () => {
    await supabase.auth.signOut();
  }, []);

  return (
    <nav className="fixed bottom-0 left-0 right-0 border-t border-line/20 bg-surface md:hidden">
      <div className="flex justify-around">
        {memberNav.map((item) => {
          const Icon = item.icon;
          const isActive = pathname === item.href;
          return (
            <Link
              key={item.href}
              href={item.href}
              className={`flex flex-1 flex-col items-center justify-center gap-1 px-2 py-3 text-xs font-medium transition-colors ${
                isActive ? 'text-trex-forest' : 'text-ink-soft'
              }`}
            >
              <Icon className="h-5 w-5" />
              <span>{item.label}</span>
            </Link>
          );
        })}
      </div>
    </nav>
  );
}
