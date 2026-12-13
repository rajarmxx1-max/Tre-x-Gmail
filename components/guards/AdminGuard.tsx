'use client';

import type { ReactNode } from 'react';
import { AccessGate, useRoleContextOptional } from './AccessGate';

/**
 * Penjaga area admin. Otorisasi memakai tabel admins / is_admin() lewat AccessGate,
 * bukan user_metadata. Halaman di dalam layout panel sudah berada di AccessGate,
 * jadi penjaga ini hanya meneruskan children.
 */
export function AdminGuard({ children }: { children: ReactNode }) {
  const ctx = useRoleContextOptional();
  if (ctx) return <>{children}</>;
  return <AccessGate area="admin">{children}</AccessGate>;
}
