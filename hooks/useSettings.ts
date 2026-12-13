'use client';

import { useEffect, useState } from 'react';
import { DEFAULT_SETTINGS, fetchSettings, type Settings } from '@/lib/settings';

export function useSettings() {
  const [settings, setSettings] = useState<Settings | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let alive = true;
    fetchSettings()
      .then((s) => {
        if (alive) setSettings(s);
      })
      .catch(() => {
        if (!alive) return;
        setFailed(true);
        setSettings(DEFAULT_SETTINGS);
      });
    return () => {
      alive = false;
    };
  }, []);

  return { settings, loaded: settings !== null, failed };
}
