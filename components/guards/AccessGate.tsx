'use client';

import { createContext, useContext, useEffect, type ReactNode } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import { useRole, type RoleState } from '@/hooks/useRole';
import { useSiteStatus } from '@/hooks/useSiteStatus';
import { Button } from '@/components/ui/Button';
import { signOutEverywhere } from '@/lib/auth';

type Ready = Extract<RoleState, { status: 'ready' }> & { reload: () => void; refreshProfile: () => Promise<void> };
const RoleContext = createContext<Ready | null>(null);

/** Dipakai di dalam panel: berisi isAdmin dan profil yang sudah pasti valid. */
export function useRoleContext(): Ready {
  const ctx = useContext(RoleContext);
  if (!ctx) throw new Error('useRoleContext harus dipakai di dalam AccessGate.');
  return ctx;
}

/** Versi longgar: null bila komponen tidak berada di dalam AccessGate. */
export function useRoleContextOptional(): Ready | null {
  return useContext(RoleContext);
}

/**
 * Penjaga area. Belum login: ke /auth atau /admin/login dengan ?next=path.
 * Member yang membuka /admin: ke dashboard member. Admin yang membuka /member: ke panel admin.
 */
export function AccessGate({ area, children }: { area: 'member' | 'admin'; children: ReactNode }) {
  const role = useRole();
  const site = useSiteStatus();
  const router = useRouter();
  const path = usePathname();

  const wrongArea = role.status === 'ready' && (area === 'member' ? role.isAdmin : !role.isAdmin);

  useEffect(() => {
    if (role.status === 'anon') {
      const next = encodeURIComponent(path || '/');
      router.replace(area === 'admin' ? `/admin/login?next=${next}` : `/auth?next=${next}`);
    } else if (wrongArea) {
      router.replace(area === 'member' ? '/admin/ringkasan' : '/member/dashboard');
    }
  }, [role.status, wrongArea, area, path, router]);

  if (role.status === 'ready' && area === 'member' && site.maintenance && !role.isAdmin) {
    return <MaintenanceNotice message={site.message} />;
  }
  if (role.status === 'blocked') return <BlockedNotice />;
  if (role.status === 'error') return <ErrorNotice message={role.message} onRetry={role.reload} />;
  if (role.status !== 'ready' || wrongArea) return <GateSkeleton />;

  return <RoleContext.Provider value={role}>{children}</RoleContext.Provider>;
}

function GateSkeleton() {
  return (
    <div role="status" aria-label="Memeriksa akun" className="grid min-h-[60dvh] place-items-center">
      <div className="h-1.5 w-44 overflow-hidden rounded-full bg-line/50">
        <div className="h-full w-1/3 rounded-full bg-trex-forest animate-trex-slide" />
      </div>
    </div>
  );
}

function MaintenanceNotice({ message }: { message: string }) {
  return (
    <div className="mx-auto mt-16 max-w-md rounded-[14px] border border-line bg-surface p-7">
      <h1 className="font-display text-2xl font-bold text-ink">Situs sedang maintenance</h1>
      <p className="mt-2 text-ink-soft">{message || 'Silakan coba lagi nanti.'}</p>
    </div>
  );
}

function BlockedNotice() {
  return (
    <div className="mx-auto mt-16 max-w-md rounded-[14px] border border-trex-red/60 bg-surface p-7">
      <h1 className="font-display text-2xl font-bold text-ink">Akun kamu sedang diblokir</h1>
      <p className="mt-2 text-ink-soft">Hubungi admin Tre-x untuk info lebih lanjut.</p>
      <Button className="mt-6" onClick={() => signOutEverywhere()}>
        Keluar
      </Button>
    </div>
  );
}

function ErrorNotice({ message, onRetry }: { message: string; onRetry: () => void }) {
  return (
    <div className="mx-auto mt-16 max-w-md rounded-[14px] border border-line bg-surface p-7">
      <h1 className="font-display text-2xl font-bold text-ink">Akun belum bisa dibuka</h1>
      <p className="mt-2 text-ink-soft">{message}</p>
      <Button variant="outline" className="mt-6" onClick={onRetry}>
        Coba lagi
      </Button>
    </div>
  );
}
