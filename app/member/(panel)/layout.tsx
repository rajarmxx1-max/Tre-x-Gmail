'use client';

import type { ReactNode } from 'react';
import { AccessGate } from '@/components/guards/AccessGate';
import { MemberShell } from '@/components/member/MemberShell';

export default function MemberLayout({ children }: { children: ReactNode }) {
  return (
    <AccessGate area="member">
      <MemberShell>{children}</MemberShell>
    </AccessGate>
  );
}
