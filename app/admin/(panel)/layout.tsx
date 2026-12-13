'use client';

import type { ReactNode } from 'react';
import { AccessGate } from '@/components/guards/AccessGate';
import { AdminShell } from '@/components/admin/AdminShell';

export default function AdminLayout({ children }: { children: ReactNode }) {
  return (
    <AccessGate area="admin">
      <AdminShell>{children}</AdminShell>
    </AccessGate>
  );
}
