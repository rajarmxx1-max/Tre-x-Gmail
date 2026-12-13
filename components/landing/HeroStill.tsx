import Image from 'next/image';

/**
 * Cadangan statis untuk bingkai hero saat modul 3D masih dimuat atau WebGL tidak ada.
 * Ukuran dan radius sama dengan bingkai `HeroVisual` supaya tidak ada pergeseran tata letak.
 */
export function HeroStill() {
  return (
    <div className="relative aspect-square w-full overflow-hidden rounded-[22px] bg-trex-jungle">
      <Image
        src="/brand/tre-x-512.png"
        alt="Maskot Tre-x Gmail dengan ikon Gmail di latar hutan"
        fill
        priority
        sizes="(min-width: 768px) 44vw, 92vw"
        className="rounded-[22px] object-cover"
      />
      <div aria-hidden className="scale-field pointer-events-none absolute inset-0 opacity-25" />
      <div aria-hidden className="pointer-events-none absolute inset-0 bg-gradient-to-t from-trex-jungle/80 to-transparent" />
    </div>
  );
}
