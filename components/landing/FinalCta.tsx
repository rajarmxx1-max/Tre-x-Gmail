import Link from 'next/link';
import { LineReveal } from '@/components/landing/LineReveal';
import { Magnetic } from '@/components/ui/Magnetic';
import { Spotlight } from '@/components/ui/Spotlight';
import { ArrowRight, ToothEdge } from '@/components/brand/Icons';

export function FinalCta() {
  return (
    <section aria-label="Mulai dari satu akun" className="relative bg-bg pb-24 md:pb-32">
      <div className="mx-auto max-w-6xl px-5 md:px-8">
        <Spotlight className="relative overflow-hidden rounded-bento glass-tint-green">
          <div className="relative p-8 md:p-16">
            <ToothEdge className="absolute inset-x-0 top-0 h-3 w-full text-trex-forest/15" />
            <LineReveal
              lines={['Mulai dari satu akun.']}
              className="max-w-[16ch] font-display text-[clamp(2.4rem,6vw,4.6rem)] font-bold leading-[0.98] tracking-[-0.03em] text-ink"
            />
            <p className="mt-5 max-w-xl text-lg leading-relaxed text-ink-soft">
              Buat akun, baca aturannya, lalu setor akun pertama kamu. Tidak ada biaya pendaftaran.
            </p>
            <div className="mt-9 flex flex-wrap items-center gap-3">
              <Magnetic>
                <Link
                  href="/auth/daftar"
                  className="inline-flex min-h-[48px] items-center gap-2 rounded-btn bg-trex-forest px-6 font-display text-base font-bold text-white shadow-sheen transition-transform duration-300 ease-tide hover:-translate-y-px hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-bg"
                >
                  Daftar gratis
                  <ArrowRight aria-hidden className="size-4" />
                </Link>
              </Magnetic>
              <Link
                href="/rules"
                className="inline-flex min-h-[48px] items-center rounded-btn px-5 font-semibold text-ink ring-1 ring-trex-forest/30 transition-colors hover:ring-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
              >
                Baca aturan dulu
              </Link>
            </div>
          </div>
        </Spotlight>
      </div>
    </section>
  );
}
