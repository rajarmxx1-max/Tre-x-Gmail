'use client';

import { useEffect, useState } from 'react';
import { api, type SiteStatus } from '@/lib/rpc';

/** Status publik situs (maintenance, nama web). Bisa dibaca tamu. */
export function useSiteStatus() {
  const [site, setSite] = useState<SiteStatus | null>(null);

  useEffect(() => {
    let alive = true;
    api
      .publicSiteStatus()
      .then((s) => {
        if (alive) setSite(s);
      })
      .catch(() => {
        /* status gagal dibaca: anggap situs normal */
      });
    return () => {
      alive = false;
    };
  }, []);

  return {
    loaded: site !== null,
    maintenance: !!site?.maintenanceMode,
    message: site?.maintenanceMessage ?? '',
    webName: site?.webName ?? 'Tre-x Gmail',
  };
}
