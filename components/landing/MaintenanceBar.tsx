'use client';

import { useSiteStatus } from '@/hooks/useSiteStatus';
import { ShieldCheck } from '@/components/brand/Icons';

/** Bar pemeliharaan melayang di bawah; hanya tampil bila `public_site_status` menandai maintenance. */
export function MaintenanceBar() {
  const site = useSiteStatus();
  if (!site.maintenance) return null;
  return (
    <div
      role="status"
      aria-live="polite"
      className="fixed inset-x-3 bottom-3 z-50 mx-auto flex max-w-xl items-center gap-3 rounded-btn glass-tint-red px-4 py-3 text-sm font-semibold text-danger shadow-glass-sm md:bottom-5"
    >
      <ShieldCheck aria-hidden className="size-5 shrink-0" />
      <span>{site.message || 'Situs sedang maintenance. Coba lagi nanti.'}</span>
    </div>
  );
}
