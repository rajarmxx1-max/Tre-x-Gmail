'use client';

import { useEffect } from 'react';
import { useRouter } from 'next/navigation';
import { useSession } from '@/hooks/useSession';
import { finishSignIn, safeNext } from '@/lib/auth';

/**
 * Dipasang di halaman auth member. Bila sesi sudah ada, profil diselesaikan lalu
 * pengguna diarahkan ke ?next= atau ke beranda member.
 */
export function SignedInRedirect({ fallback = '/member/dashboard' }: { fallback?: string }) {
  const session = useSession();
  const router = useRouter();
  const userId = session.session?.user.id ?? null;

  useEffect(() => {
    if (!session.ready || !userId) return;
    let alive = true;

    (async () => {
      try {
        await finishSignIn();
      } catch {
        // Profil bisa diselesaikan lagi di halaman member; jangan tahan pengguna di sini.
      }
      if (!alive) return;
      const next = new URLSearchParams(window.location.search).get('next');
      router.replace(safeNext(next, fallback));
    })();

    return () => {
      alive = false;
    };
  }, [session.ready, userId, fallback, router]);

  return null;
}
