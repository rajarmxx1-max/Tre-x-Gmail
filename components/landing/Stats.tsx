import { Reveal } from '@/components/motion/Reveal';
import { LineReveal } from '@/components/landing/LineReveal';
import { CountUp } from '@/components/ui/CountUp';
import { Clock, ToothEdge } from '@/components/brand/Icons';

// Angka di sini adalah aturan tetap sistem (PRD1.md §7.2 butir 6), bukan data live.
const ITEMS = [
  { to: 3, suffix: '', label: 'metode penarikan: DANA, GoPay, dan SeaBank' },
  { to: 30, suffix: 'jam', label: 'estimasi terlama pemeriksaan setoran' },
  { to: 5000, suffix: '', label: 'email paling banyak dalam satu kali setor' },
];

export function Stats() {
  return (
    <section aria-label="Aturan sistem" className="relative bg-bg pb-24 md:pb-32">
      <div className="mx-auto max-w-6xl px-5 md:px-8">
        <div className="relative overflow-hidden rounded-bento glass-dark p-7 text-trex-paper md:p-12">
          <ToothEdge className="absolute inset-x-0 top-0 h-3 w-full text-trex-paper/15" />
          <div aria-hidden className="scale-field pointer-events-none absolute inset-0 opacity-40" />
          <div className="relative">
            <Reveal>
              <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-trex-sage">Aturan sistem</p>
            </Reveal>
            <LineReveal
              as="h2"
              lines={['Aturannya dihitung sistem,', 'bukan tebakan.']}
              className="mt-3 max-w-[24ch] font-display text-3xl font-bold leading-[1.05] tracking-tight md:text-4xl"
            />

            <dl className="mt-10 grid gap-8 sm:grid-cols-3 sm:gap-6">
              {ITEMS.map((it, i) => (
                <Reveal
                  key={it.label}
                  delay={i * 0.08}
                  className="flex flex-col-reverse gap-3 border-t border-trex-sage/40 pt-5"
                >
                  <dt className="max-w-[26ch] leading-relaxed text-trex-paper/75">{it.label}</dt>
                  <dd className="flex items-baseline gap-1 font-display text-[clamp(3rem,7vw,5rem)] font-bold leading-none tabular">
                    <CountUp to={it.to} />
                    {it.suffix && <span className="text-2xl font-semibold text-trex-sage">{it.suffix}</span>}
                  </dd>
                </Reveal>
              ))}
            </dl>

            <p className="mt-8 flex items-center gap-2 text-sm text-trex-paper/70">
              <Clock aria-hidden className="size-4 text-trex-lime" />
              Estimasi pemeriksaan mengikuti antrean admin, bukan janji waktu pasti.
            </p>
          </div>
        </div>
      </div>
    </section>
  );
}
