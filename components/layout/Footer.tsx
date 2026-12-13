'use client';

import Link from 'next/link';
import { Heart } from 'lucide-react';

export function Footer() {
  const year = new Date().getFullYear();

  return (
    <footer className="border-t border-line/20 bg-surface">
      <div className="mx-auto max-w-7xl px-4 py-8 md:px-6">
        <div className="mb-8 grid gap-8 sm:grid-cols-2 md:grid-cols-4">
          {/* Brand */}
          <div>
            <h3 className="font-display font-bold text-ink">Tre-x Gmail</h3>
            <p className="mt-2 text-sm text-ink-soft">FAST • SECURE • TRUSTED</p>
          </div>

          {/* Links */}
          <div>
            <h4 className="font-semibold text-ink">Platform</h4>
            <ul className="mt-3 space-y-2 text-sm">
              <li>
                <Link href="/rules" className="text-ink-soft hover:text-ink transition-colors">
                  Aturan Setoran
                </Link>
              </li>
              <li>
                <Link href="/terms" className="text-ink-soft hover:text-ink transition-colors">
                  Syarat & Ketentuan
                </Link>
              </li>
              <li>
                <Link href="/auth" className="text-ink-soft hover:text-ink transition-colors">
                  Masuk
                </Link>
              </li>
            </ul>
          </div>

          {/* Support */}
          <div>
            <h4 className="font-semibold text-ink">Bantuan</h4>
            <ul className="mt-3 space-y-2 text-sm">
              <li>
                <a href="#" className="text-ink-soft hover:text-ink transition-colors">
                  FAQ
                </a>
              </li>
              <li>
                <a href="#" className="text-ink-soft hover:text-ink transition-colors">
                  Hubungi Kami
                </a>
              </li>
              <li>
                <a href="#" className="text-ink-soft hover:text-ink transition-colors">
                  Status Layanan
                </a>
              </li>
            </ul>
          </div>

          {/* Social */}
          <div>
            <h4 className="font-semibold text-ink">Ikuti Kami</h4>
            <ul className="mt-3 space-y-2 text-sm">
              <li>
                <a href="#" className="text-ink-soft hover:text-ink transition-colors">
                  WhatsApp
                </a>
              </li>
              <li>
                <a href="#" className="text-ink-soft hover:text-ink transition-colors">
                  Telegram
                </a>
              </li>
            </ul>
          </div>
        </div>

        {/* Bottom */}
        <div className="border-t border-line/20 pt-6">
          <div className="flex flex-col items-center justify-between gap-4 text-sm text-ink-soft md:flex-row">
            <p>
              © {year} Tre-x Gmail. Bukan afiliasi Google atau Gmail.
            </p>
            <div className="flex items-center gap-1">
              Dibuat dengan <Heart className="h-4 w-4 text-trex-red" />
            </div>
          </div>
        </div>
      </div>
    </footer>
  );
}
