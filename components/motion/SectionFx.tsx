'use client';

import { useEffect } from 'react';
import gsap from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';

/**
 * Transisi scroll landing, dipasang lewat atribut data-*:
 *  data-fx-hero / -hero-copy / -hero-visual : hero memudar dan visual membesar saat keluar layar
 *  data-fx="rise"                           : section naik, clip-path membuka dari kartu ke lebar penuh
 *  data-fx-item                             : anak section masuk berurutan
 */
export function SectionFx() {
  useEffect(() => {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    gsap.registerPlugin(ScrollTrigger);

    const ctx = gsap.context(() => {
      const hero = { trigger: '[data-fx-hero]', start: 'top top', end: 'bottom top', scrub: 0.6 };
      gsap.to('[data-fx-hero-visual]', { scale: 1.12, rotate: 2, yPercent: -6, ease: 'none', scrollTrigger: hero });
      gsap.to('[data-fx-hero-copy]', { opacity: 0.1, yPercent: -10, ease: 'none', scrollTrigger: hero });

      gsap.utils.toArray<HTMLElement>('[data-fx="rise"]').forEach((el) => {
        gsap.fromTo(
          el,
          { clipPath: 'inset(6% 5% 0% 5% round 40px)', yPercent: 5 },
          {
            // Nilai akhir negatif supaya bayangan dan hover anak tidak terpotong.
            clipPath: 'inset(-10% -3% -10% -3% round 0px)',
            yPercent: 0,
            ease: 'none',
            scrollTrigger: { trigger: el, start: 'top 95%', end: 'top 35%', scrub: 0.6 },
          },
        );
        const items = el.querySelectorAll('[data-fx-item]');
        if (items.length) {
          gsap.from(items, {
            y: 40,
            opacity: 0,
            duration: 0.9,
            ease: 'power3.out',
            stagger: 0.08,
            scrollTrigger: { trigger: el, start: 'top 70%', once: true },
          });
        }
      });
    });
    return () => ctx.revert();
  }, []);
  return null;
}
