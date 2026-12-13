import type { ReactNode } from 'react';

/** Kartu kaca dasar: radius 20, tepi 1 px, sorot atas. */
export function Card({ children, className = '' }: { children: ReactNode; className?: string }) {
  return <div className={`rounded-card glass p-6 text-ink ${className}`}>{children}</div>;
}
