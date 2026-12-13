import { Reveal } from '@/components/motion/Reveal';
import { LineReveal } from '@/components/landing/LineReveal';
import { GridCell, GridStagger } from '@/components/landing/GridStagger';
import { Spotlight } from '@/components/ui/Spotlight';
import { Layers, Lock, ShieldCheck } from '@/components/brand/Icons';

const CARDS = [
  {
    icon: ShieldCheck,
    title: 'Duplikat ditolak otomatis',
    text: 'Satu Gmail hanya bisa disetor sekali. Variasi titik dan plus-alias dihitung sebagai alamat yang sama.',
  },
  {
    icon: Layers,
    title: 'Alasan penolakan terlihat',
    text: 'Setoran yang ditolak menyimpan alasannya di riwayat, jadi kamu tahu apa yang harus diperbaiki.',
  },
  {
    icon: Lock,
    title: 'Penyalahgunaan diblokir',
    text: 'Perangkat yang berulang kali mengirim setoran ditolak dapat diblokir sesuai aturan perangkat.',
  },
];

/** Tiga klaim yang memang dijalankan sistem (PRD1.md §7.2 butir 7). */
export function TrustCards() {
  return (
    <section aria-label="Yang dijaga sistem" className="bg-bg pb-24 md:pb-32">
      <div className="mx-auto max-w-6xl px-5 md:px-8">
        <Reveal>
          <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-ink-soft">Kepercayaan</p>
        </Reveal>
        <LineReveal
          lines={['Yang dijaga sistem,', 'bukan janji di halaman ini.']}
          className="mt-3 max-w-[24ch] font-display text-3xl font-bold leading-[1.05] tracking-tight text-ink md:text-4xl"
        />

        <GridStagger className="mt-10 grid gap-4 md:grid-cols-3">
          {CARDS.map(({ icon: Icon, title, text }) => (
            <GridCell key={title}>
              <Spotlight className="h-full rounded-card glass">
                <div className="flex h-full flex-col p-6">
                  <span className="grid size-10 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime">
                    <Icon aria-hidden className="size-5" />
                  </span>
                  <h3 className="mt-5 font-display text-lg font-bold tracking-tight text-ink">{title}</h3>
                  <p className="mt-2 leading-relaxed text-ink-soft">{text}</p>
                </div>
              </Spotlight>
            </GridCell>
          ))}
        </GridStagger>
      </div>
    </section>
  );
}
