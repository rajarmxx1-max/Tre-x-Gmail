'use client';

import Link from 'next/link';
import { AlertCircle, ArrowRight, MessageSquare, Users } from 'lucide-react';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { Reveal } from '@/components/motion/Reveal';
import { Card } from '@/components/ui/Card';
import { Footprints } from '@/components/brand/Icons';
import { useSettings } from '@/hooks/useSettings';

const RULES = [
  'Sapa member lain dengan sopan dan bahasa yang jelas.',
  'Bahasa Indonesia di utas utama; istilah teknis boleh apa adanya.',
  'Jangan membagikan data Gmail, password, atau data pribadi siapa pun.',
  'Tanpa spam, tautan promosi, dan ajakan transaksi di luar platform.',
  'Laporkan kendala akun lewat halaman Laporan, bukan di grup.',
];

export default function CommunityPage() {
  const { settings } = useSettings();
  const open = settings ? settings.communityOpen : true;
  const waUrl = settings?.waChannelUrl?.trim() ?? '';

  return (
    <PanelMotion className="space-y-6">
      <Reveal>
        <header className="rounded-card glass p-5 sm:p-6">
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.2em] text-ink-soft">
            <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Komunitas
          </p>
          <div className="mt-3 flex items-center gap-3">
            <span
              aria-hidden
              className="grid size-11 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Users className="size-5" />
            </span>
            <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">Komunitas Tre-x Gmail</h1>
          </div>
          <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
            Tempat member berbagi pengalaman setoran dan bertanya soal alur aplikasi.
          </p>
        </header>
      </Reveal>

      {!open && (
        <div role="status" className="flex items-start gap-2 rounded-[12px] border border-trex-blush-line bg-trex-blush p-3">
          <AlertCircle className="mt-0.5 size-4 shrink-0 text-danger" aria-hidden />
          <p className="text-sm font-medium text-danger">
            Komunitas sedang ditutup. {settings?.communityClosedReason || 'Silakan kembali lagi nanti.'}
          </p>
        </div>
      )}

      <Reveal delay={0.06}>
        <div className="grid gap-4 lg:grid-cols-[minmax(0,1.2fr)_minmax(0,1fr)]">
          <Card className="space-y-4">
            <div className="flex items-start gap-3">
              <span className="grid size-11 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime">
                <Users className="size-5" aria-hidden />
              </span>
              <div className="min-w-0">
                <h2 className="font-display text-lg font-bold tracking-tight text-ink">Grup dan kanal</h2>
                <p className="mt-1 text-sm text-ink-soft">Satu kanal resmi dari admin. Selain tautan ini, bukan kanal Tre-x Gmail.</p>
              </div>
            </div>

            {waUrl ? (
              <a
                href={waUrl}
                target="_blank"
                rel="noopener noreferrer"
                className="group flex min-h-[56px] items-center justify-between gap-3 rounded-btn glass-strong px-4 font-display font-semibold text-ink transition-colors duration-300 ease-tide hover:border-trex-fern/60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
              >
                {settings?.supportLabel || 'Kanal komunitas'}
                <ArrowRight className="size-4 shrink-0 text-trex-forest transition-transform duration-300 ease-tide group-hover:translate-x-1 dark:text-trex-lime" aria-hidden />
              </a>
            ) : (
              <p className="rounded-btn glass-strong p-4 text-sm text-ink-soft">
                Tautan grup belum diatur admin. Simpan halaman ini dan cek lagi nanti.
              </p>
            )}

            {settings?.tutorialVideoUrl ? (
              <a
                href={settings.tutorialVideoUrl}
                target="_blank"
                rel="noopener noreferrer"
                className="group flex min-h-[56px] items-center justify-between gap-3 rounded-btn glass-strong px-4 font-display font-semibold text-ink transition-colors duration-300 ease-tide hover:border-trex-fern/60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
              >
                Video tutorial
                <ArrowRight className="size-4 shrink-0 text-trex-forest transition-transform duration-300 ease-tide group-hover:translate-x-1 dark:text-trex-lime" aria-hidden />
              </a>
            ) : null}

            <Link
              href="/member/laporan"
              className="flex min-h-[44px] items-center gap-2 rounded-btn px-1 font-display text-sm font-semibold text-trex-forest underline underline-offset-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
            >
              <MessageSquare className="size-4" aria-hidden />
              Butuh bantuan? Kirim laporan ke admin
            </Link>
          </Card>

          <Card className="space-y-3">
            <h2 className="font-display text-lg font-bold tracking-tight text-ink">Aturan singkat</h2>
            <ul className="space-y-2 text-sm leading-relaxed text-ink-soft">
              {RULES.map((rule) => (
                <li key={rule} className="flex gap-2">
                  <span aria-hidden className="mt-2 size-1.5 shrink-0 rounded-full bg-trex-fern" />
                  <span>{rule}</span>
                </li>
              ))}
            </ul>
            <Link
              href="/rules"
              className="inline-flex min-h-[44px] items-center gap-2 rounded-btn font-display text-sm font-semibold text-trex-forest underline underline-offset-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
            >
              Baca aturan lengkap
              <ArrowRight className="size-4" aria-hidden />
            </Link>
          </Card>
        </div>
      </Reveal>
    </PanelMotion>
  );
}
