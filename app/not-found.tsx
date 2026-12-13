import Link from 'next/link';
import Image from 'next/image';
import { Aurora } from '@/components/ui/Aurora';
import { Footprints } from '@/components/brand/Icons';

export default function NotFound() {
  return (
    <section className="relative grid min-h-dvh place-items-center overflow-hidden bg-trex-jungle bg-gradient-to-br from-trex-jungle via-trex-deep to-trex-forest px-6 text-trex-paper">
      <Aurora />
      <div aria-hidden className="grain pointer-events-none absolute inset-0 opacity-[0.07]" />
      <div aria-hidden className="fossil-cracks pointer-events-none absolute inset-0 opacity-40" />
      <div className="relative w-full max-w-md rounded-bento glass-dark p-8 text-center">
        <Image
          src="/brand/tre-x-192.png"
          alt="Ilustrasi karakter Tre-x Gmail dengan ikon Gmail"
          width={96}
          height={96}
          className="mx-auto size-24 rounded-[16px] object-cover ring-1 ring-white/20"
          priority
        />
        <p aria-hidden className="mt-6 font-display text-7xl font-bold tabular text-trex-sage/40">
          404
        </p>
        <h1 className="mt-4 font-display text-2xl font-bold tracking-tight">Halaman ini tidak ditemukan</h1>
        <p className="mt-2 text-trex-paper/80">Mungkin tautannya salah atau halamannya sudah dipindahkan.</p>
        <div className="mt-8 flex flex-wrap justify-center gap-3">
          <Link
            href="/"
            className="inline-flex min-h-[48px] items-center rounded-btn bg-trex-forest px-6 font-semibold text-white shadow-sheen hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle"
          >
            Kembali ke beranda
          </Link>
          <Link
            href="/rules"
            className="inline-flex min-h-[48px] items-center gap-2 rounded-btn px-5 font-semibold text-trex-paper ring-1 ring-trex-paper/40 hover:bg-trex-paper/10 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle"
          >
            <Footprints aria-hidden className="size-4" />
            Aturan main
          </Link>
        </div>
      </div>
    </section>
  );
}
