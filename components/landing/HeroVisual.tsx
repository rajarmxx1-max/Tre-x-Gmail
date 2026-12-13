'use client';

import dynamic from 'next/dynamic';
import Image from 'next/image';
import { Component, useEffect, useState, type ReactNode } from 'react';
import { TrexWorldStatic } from '@/components/motion/ScrollTideStatic';

const HeroScene = dynamic(() => import('./HeroScene').then((module) => module.HeroScene), {
  ssr: false,
  loading: () => <SceneSkeleton />,
});

/** Kerangka kaca selagi bundel three diunduh. */
function SceneSkeleton() {
  return (
    <div aria-hidden className="absolute inset-0 overflow-hidden rounded-[22px] glass">
      <div className="absolute inset-0 bg-[linear-gradient(160deg,#2B1F06,#6E4C00_58%,#9A6C00)] opacity-80" />
      <span className="absolute inset-y-0 -left-1/3 w-1/3 animate-shimmer bg-gradient-to-r from-transparent via-white/25 to-transparent" />
      <span className="absolute left-1/2 top-1/2 size-24 -translate-x-1/2 -translate-y-1/2 rounded-full border border-trex-sage/30" />
    </div>
  );
}

/** Gambar diam: dunia SVG ditambah maskot resmi di medali kaca. */
function StaticWorld() {
  return (
    <div aria-hidden className="absolute inset-0">
      <TrexWorldStatic />
      <div className="absolute inset-0 grid place-items-center p-8">
        <div className="relative size-32 overflow-hidden rounded-full glass-dark p-3 shadow-lift md:size-36">
          <Image
            src="/brand/tre-x-512.png"
            alt="Maskot Tre-x Gmail"
            fill
            priority
            sizes="(min-width: 768px) 144px, 128px"
            className="object-contain p-2"
          />
        </div>
      </div>
    </div>
  );
}

/** Canvas yang gagal (konteks WebGL hilang, shader error) jatuh ke gambar diam. */
class SceneBoundary extends Component<{ fallback: ReactNode; children: ReactNode }, { failed: boolean }> {
  state = { failed: false };

  static getDerivedStateFromError() {
    return { failed: true };
  }

  render() {
    return this.state.failed ? this.props.fallback : this.props.children;
  }
}

function supportsWebGL(): boolean {
  try {
    const canvas = document.createElement('canvas');
    const context =
      canvas.getContext('webgl2') ||
      canvas.getContext('webgl') ||
      canvas.getContext('experimental-webgl');
    return Boolean(context);
  } catch {
    return false;
  }
}

/**
 * Pemuat scene hero. Scene 3D hanya dipasang bila WebGL tersedia dan pengguna
 * tidak meminta gerak dikurangi; selain itu tampil dunia statis yang sama.
 */
export function HeroVisual() {
  const [webgl, setWebgl] = useState<boolean | null>(null);
  const [motion, setMotion] = useState<'pending' | 'full' | 'reduced'>('pending');
  const [compact, setCompact] = useState(false);

  useEffect(() => {
    setWebgl(supportsWebGL());

    const compactQuery = window.matchMedia('(max-width: 767px)');
    const motionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');

    const sync = () => {
      setCompact(compactQuery.matches);
      setMotion(motionQuery.matches ? 'reduced' : 'full');
    };
    sync();
    compactQuery.addEventListener('change', sync);
    motionQuery.addEventListener('change', sync);
    return () => {
      compactQuery.removeEventListener('change', sync);
      motionQuery.removeEventListener('change', sync);
    };
  }, []);

  const live = webgl === true && motion === 'full';

  return (
    <div aria-hidden className="relative aspect-square w-full overflow-hidden rounded-[22px] bg-trex-jungle">
      <div className="absolute inset-0 bg-[linear-gradient(160deg,#2B1F06,#6E4C00_58%,#9A6C00)]" />

      {webgl === null || motion === 'pending' ? (
        <SceneSkeleton />
      ) : live ? (
        <SceneBoundary fallback={<StaticWorld />}>
          <HeroScene compact={compact} />
        </SceneBoundary>
      ) : (
        <StaticWorld />
      )}

      <div className="grain pointer-events-none absolute inset-0 opacity-[0.07]" />
      <div className="pointer-events-none absolute inset-0 rounded-[22px] ring-1 ring-inset ring-white/10" />
    </div>
  );
}
