'use client';

import { useEffect } from 'react';
import Link from 'next/link';
import Image from 'next/image';
import { api } from '@/lib/rpc';
import { Aurora } from '@/components/ui/Aurora';

export default function ErrorPage({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  useEffect(() => {
    api
      .logClientError(error.message, error.stack, {
        digest: error.digest ?? null,
        path: window.location.pathname,
      })
      .catch(() => {
        /* log gagal dikirim: tidak perlu mengganggu pengguna */
      });
  }, [error]);

  return (
    <section className="relative grid min-h-dvh place-items-center overflow-hidden bg-trex-jungle bg-gradient-to-br from-trex-jungle via-trex-deep to-trex-forest px-6 text-trex-paper">
      <Aurora />
      <div aria-hidden className="grain pointer-events-none absolute inset-0 opacity-[0.07]" />
      <div className="relative w-full max-w-md rounded-bento glass-dark p-8 text-center">
        <Image
          src="/brand/tre-x-192.png"
          alt="Ilustrasi karakter Tre-x Gmail dengan ikon Gmail"
          width={88}
          height={88}
          className="mx-auto size-20 rounded-[14px] object-cover ring-1 ring-white/20"
        />
        <h1 className="mt-6 font-display text-2xl font-bold tracking-tight">Ada yang belum berjalan</h1>
        <p className="mt-2 text-trex-paper/80">Coba lagi. Jika masih terjadi, muat ulang halamannya.</p>
        <div className="mt-8 flex flex-wrap justify-center gap-3">
          <button
            type="button"
            onClick={reset}
            className="inline-flex min-h-[48px] items-center rounded-btn bg-trex-forest px-6 font-semibold text-white shadow-sheen hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle"
          >
            Coba lagi
          </button>
          <Link
            href="/"
            className="inline-flex min-h-[48px] items-center rounded-btn px-6 font-semibold ring-1 ring-trex-paper/40 hover:bg-trex-paper/10 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-trex-lime focus-visible:ring-offset-2 focus-visible:ring-offset-trex-jungle"
          >
            Beranda
          </Link>
        </div>
      </div>
    </section>
  );
}
