'use client';

import { useEffect } from 'react';

/** Daftarkan service worker untuk cache aset statis (PWA ringan). */
export function RegisterSW() {
  useEffect(() => {
    if (!('serviceWorker' in navigator)) return;
    const id = window.setTimeout(() => {
      navigator.serviceWorker.register('/sw.js').catch(() => {
        /* registrasi gagal: aplikasi tetap jalan tanpa cache */
      });
    }, 1200);
    return () => window.clearTimeout(id);
  }, []);
  return null;
}
