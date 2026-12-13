'use client';

import type { ReactNode } from 'react';
import { AccessGate, useRoleContextOptional } from './AccessGate';

/**
 * Penjaga area member. Bila sudah berada di dalam AccessGate (layout panel),
 * komponen ini meneruskan children tanpa memeriksa ulang. Halaman di luar panel
 * yang memasang penjaganya sendiri tetap mendapat pemeriksaan AccessGate.
 */
export function MemberGuard({ children }: { children: ReactNode }) {
  const ctx = useRoleContextOptional();
  if (ctx) return <>{children}</>;
  return <AccessGate area="member">{children}</AccessGate>;
}
