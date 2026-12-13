import { Hero } from '@/components/landing/Hero';
import { MarqueeBand } from '@/components/landing/MarqueeBand';
import { ProcessScene } from '@/components/landing/ProcessScene';
import { Bento } from '@/components/landing/Bento';
import { Stats } from '@/components/landing/Stats';
import { TrustCards } from '@/components/landing/TrustCards';
import { FinalCta } from '@/components/landing/FinalCta';
import { SmoothScroll } from '@/components/motion/SmoothScroll';
import { SectionFx } from '@/components/motion/SectionFx';

/**
 * Halaman depan disusun dari bagian yang sudah ada (CLAUDE1.md §6):
 * Hero → Pita → Cara kerja (sticky) → Fitur → Angka → Kepercayaan → Ajakan.
 * Header, bar pemeliharaan, dan footer dipasang oleh layout publik.
 */
export function Landing() {
  return (
    <div className="relative overflow-x-clip">
      <SmoothScroll />
      <SectionFx />
      <Hero />
      <MarqueeBand />
      <ProcessScene />
      <div data-fx="rise"><Bento /></div>
      <div data-fx="rise"><Stats /></div>
      <div data-fx="rise"><TrustCards /></div>
      <div data-fx="rise"><FinalCta /></div>
    </div>
  );
}
