import Link from 'next/link';
import { Wordmark } from '@/components/brand/Wordmark';
import { WA_CHANNEL_URL } from '@/lib/site';
import { ArrowDown, Footprints } from '@/components/brand/Icons';

const SITE_LINKS = [
  { href: '/#cara-kerja', label: 'Cara kerja' },
  { href: '/#fitur', label: 'Fitur' },
  { href: '/rules', label: 'Aturan main' },
  { href: '/terms', label: 'Syarat dan ketentuan' },
];

const ACCOUNT_LINKS = [
  { href: '/auth', label: 'Masuk' },
  { href: '/auth/daftar', label: 'Daftar' },
];

export function SiteFooter() {
  return (
    <footer className="relative overflow-hidden bg-trex-jungle text-trex-paper">
      <div aria-hidden className="fossil-cracks pointer-events-none absolute inset-0 opacity-70" />
      <div aria-hidden className="scale-field pointer-events-none absolute inset-0 opacity-30" />
      <div className="relative mx-auto max-w-6xl px-5 py-14 md:px-8 md:py-16">
        <div className="grid gap-10 md:grid-cols-[1.4fr_1fr_1fr]">
          <div className="max-w-sm">
            <Wordmark className="text-2xl text-trex-paper" />
            <p className="mt-3 flex items-center gap-2 text-[11px] font-semibold tracking-[0.2em] text-trex-sage">
              <Footprints aria-hidden className="size-4 text-trex-lime" />
              FAST • SECURE • TRUSTED
            </p>
            <p className="mt-4 leading-relaxed text-trex-paper/70">
              Platform setor Gmail untuk penghasilan sampingan. Setoran diperiksa admin, saldo bisa ditarik ke dompet
              digital.
            </p>
          </div>

          <nav aria-label="Tautan situs" className="text-sm font-medium">
            <h2 className="font-display text-xs font-bold uppercase tracking-[0.18em] text-trex-sage">Situs</h2>
            <ul className="mt-2">
              {SITE_LINKS.map((link) => (
                <li key={link.href}>
                  <Link
                    href={link.href}
                    className="flex min-h-[44px] items-center text-trex-paper/80 hover:text-trex-lime focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime"
                  >
                    {link.label}
                  </Link>
                </li>
              ))}
            </ul>
          </nav>

          <nav aria-label="Akun" className="text-sm font-medium">
            <h2 className="font-display text-xs font-bold uppercase tracking-[0.18em] text-trex-sage">Akun</h2>
            <ul className="mt-2">
              {ACCOUNT_LINKS.map((link) => (
                <li key={link.href}>
                  <Link
                    href={link.href}
                    className="flex min-h-[44px] items-center text-trex-paper/80 hover:text-trex-lime focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime"
                  >
                    {link.label}
                  </Link>
                </li>
              ))}
              <li>
                <a
                  href={WA_CHANNEL_URL}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="flex min-h-[44px] items-center gap-2 text-trex-lime underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime"
                >
                  Saluran WhatsApp resmi Tre-x
                </a>
              </li>
            </ul>
          </nav>
        </div>

        <div className="mt-10 flex flex-col gap-2 border-t border-trex-sage/25 pt-6 text-sm text-trex-paper/60 md:flex-row md:items-center md:justify-between">
          <p>© {new Date().getFullYear()} Tre-x Gmail. Bukan afiliasi Google atau Gmail.</p>
          <div className="flex flex-wrap items-center gap-x-5">
            <p>Saluran WhatsApp untuk info dan pengumuman, bukan layanan pelanggan.</p>
            <a
              href="#konten"
              className="inline-flex min-h-[44px] items-center gap-1.5 font-semibold text-trex-paper/80 underline-offset-4 hover:text-trex-lime hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime"
            >
              Kembali ke atas
              <ArrowDown aria-hidden className="size-4 rotate-180" />
            </a>
          </div>
        </div>
      </div>
    </footer>
  );
}
