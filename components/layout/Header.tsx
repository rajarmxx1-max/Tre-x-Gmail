'use client';

import Link from 'next/link';
import Image from 'next/image';
import { usePathname } from 'next/navigation';
import { motion } from 'framer-motion';
import { ThemeToggle } from '@/components/theme/ThemeToggle';

export function Header() {
  const pathname = usePathname();
  const isAdmin = pathname?.startsWith('/admin');
  const isMember = pathname?.startsWith('/member');
  const isAuth = pathname?.startsWith('/auth');

  return (
    <header className="sticky top-0 z-50 border-b border-line/20 bg-bg/95 backdrop-blur supports-[backdrop-filter]:bg-bg/60">
      <div className="mx-auto flex h-16 max-w-7xl items-center justify-between px-4 md:px-6">
        {/* Logo & Brand */}
        <Link href="/" className="flex items-center gap-2 font-display font-bold text-ink">
          <div className="relative h-8 w-8">
            <Image
              src="/brand/tre-x.png"
              alt="Tre-x Gmail"
              fill
              className="object-cover"
              priority
            />
          </div>
          <span className="hidden text-lg sm:inline">Tre-x Gmail</span>
        </Link>

        {/* Navigation */}
        <nav className="flex items-center gap-4">
          {!isAuth && !isAdmin && !isMember && (
            <>
              <Link
                href="/rules"
                className="text-sm text-ink-soft hover:text-ink transition-colors"
              >
                Aturan
              </Link>
              <Link
                href="/terms"
                className="text-sm text-ink-soft hover:text-ink transition-colors"
              >
                Syarat
              </Link>
            </>
          )}

          {!isAuth && !isAdmin && !isMember && (
            <Link
              href="/auth"
              className="ml-4 rounded-lg bg-trex-forest px-4 py-2 text-sm font-semibold text-trex-paper hover:bg-trex-deep transition-colors"
            >
              Masuk
            </Link>
          )}

          <ThemeToggle />
        </nav>
      </div>
    </header>
  );
}
