import Link from 'next/link';
import { Reveal } from '@/components/motion/Reveal';
import { LineReveal } from '@/components/landing/LineReveal';
import { GridCell, GridStagger } from '@/components/landing/GridStagger';
import { TiltCard } from '@/components/landing/TiltCard';
import { Spotlight } from '@/components/ui/Spotlight';
import { ArrowRight, KeyRound, Layers, MessageSquare, Trophy, Users, Wallet } from '@/components/brand/Icons';

const TILES = [
  {
    title: 'Setor Captcha',
    text: 'Room utama. Tempel banyak email sekaligus, format dan duplikat dicek sebelum dikirim ke admin.',
    icon: Layers,
    span: 'md:col-span-3 md:row-span-2',
    big: true,
  },
  {
    title: 'Room Khusus',
    text: 'Room dengan harga sendiri. Admin membuka dan menutupnya; saat tertutup, pengiriman setoran baru dimatikan.',
    icon: KeyRound,
    span: 'md:col-span-3',
    big: false,
  },
  {
    title: 'Penarikan ke dompet',
    text: 'DANA, GoPay, dan SeaBank. Satu penarikan aktif dalam satu waktu, diproses sesuai antrean.',
    icon: Wallet,
    span: 'md:col-span-3',
    big: false,
  },
  {
    title: 'Referral',
    text: 'Ajak teman dan pantau bonus referral yang sudah cair.',
    icon: Users,
    span: 'md:col-span-2',
    big: false,
  },
  {
    title: 'Leaderboard',
    text: 'Peringkat setoran bulan ini, dihitung dari data yang sama dengan riwayatmu.',
    icon: Trophy,
    span: 'md:col-span-2',
    big: false,
  },
  {
    title: 'Komunitas dan laporan',
    text: 'Buka komunitas member dan kirim laporan langsung ke admin.',
    icon: MessageSquare,
    span: 'md:col-span-2',
    big: false,
  },
];

export function Bento() {
  return (
    <section id="fitur" className="relative bg-bg">
      <div className="mx-auto max-w-6xl px-5 py-24 md:px-8 md:py-32">
        <Reveal>
          <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-ink-soft">Fitur</p>
        </Reveal>
        <LineReveal
          lines={['Setor, cek, dan tarik.', 'Semua di satu tempat.']}
          className="mt-3 max-w-[22ch] font-display text-4xl font-bold leading-[1.02] tracking-tight text-ink md:text-5xl"
        />

        <GridStagger className="mt-12 grid gap-4 md:auto-rows-[minmax(168px,auto)] md:grid-cols-6">
          {TILES.map((t) => {
            const Icon = t.icon;
            return (
              <GridCell key={t.title} className={t.span}>
                <Spotlight
                  className={`h-full rounded-card ${t.big ? 'glass-tint-green text-ink' : 'glass text-ink'} glass-lift`}
                >
                  <TiltCard className="h-full">
                    <div className={`flex h-full flex-col justify-between gap-6 p-6 ${t.big ? 'md:p-8' : ''}`}>
                      <span className="grid size-11 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime">
                        <Icon aria-hidden className="size-5" />
                      </span>
                      <div>
                        <h3
                          className={`font-display font-bold tracking-tight text-ink ${
                            t.big ? 'text-3xl md:text-4xl' : 'text-xl'
                          }`}
                        >
                          {t.title}
                        </h3>
                        <p className="mt-2.5 max-w-[46ch] leading-relaxed text-ink-soft">{t.text}</p>
                      </div>
                    </div>
                  </TiltCard>
                </Spotlight>
              </GridCell>
            );
          })}
        </GridStagger>

        <Reveal delay={0.1}>
          <Link
            href="/rules"
            className="mt-8 inline-flex min-h-[44px] items-center gap-2 text-sm font-bold text-trex-forest underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
          >
            Baca aturan setoran lengkap
            <ArrowRight aria-hidden className="size-4" />
          </Link>
        </Reveal>
      </div>
    </section>
  );
}
