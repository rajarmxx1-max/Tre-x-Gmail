'use client';

import { useState } from 'react';
import { signInWithGoogle } from '@/lib/auth';
import { authErrorMessage } from './auth-errors';

/**
 * Tombol Google OAuth dengan status loading sendiri.
 * Rute tujuan disimpan di ?next= dan dibaca lagi oleh /v1/callback.
 */
export function GoogleButton({
  next,
  disabled = false,
  onError,
}: {
  next: string;
  disabled?: boolean;
  onError?: (message: string) => void;
}) {
  const [busy, setBusy] = useState(false);

  async function handleClick() {
    if (busy) return;
    setBusy(true);
    try {
      await signInWithGoogle(next);
      // Halaman dialihkan ke Google; state loading dibiarkan sampai peramban pindah.
    } catch (err) {
      setBusy(false);
      onError?.(authErrorMessage(err));
    }
  }

  return (
    <button
      type="button"
      onClick={handleClick}
      disabled={disabled || busy}
      aria-busy={busy || undefined}
      className="inline-flex min-h-[48px] w-full items-center justify-center gap-2.5 rounded-btn border border-line/65 bg-surface/55 px-5 text-[15px] font-semibold text-ink transition-[background-color,border-color] duration-300 ease-tide hover:border-trex-fern/70 hover:bg-surface/80 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-transparent disabled:pointer-events-none disabled:opacity-60"
    >
      {busy ? (
        <span aria-hidden className="size-4 animate-spin rounded-full border-2 border-current border-r-transparent" />
      ) : (
        <svg aria-hidden viewBox="0 0 24 24" className="size-5 shrink-0" fill="currentColor">
          <path d="M12.48 10.92v3.28h7.84c-.24 1.84-.853 3.187-1.787 4.133-1.147 1.147-2.933 2.4-6.053 2.4-4.827 0-8.6-3.893-8.6-8.72s3.773-8.72 8.6-8.72c2.6 0 4.507 1.027 5.907 2.347l2.307-2.307C18.747 1.44 16.133 0 12.48 0 5.867 0 .307 5.387.307 12s5.56 12 12.173 12c3.573 0 6.267-1.173 8.373-3.36 2.16-2.16 2.84-5.213 2.84-7.667 0-.76-.053-1.467-.173-2.053H12.48z" />
        </svg>
      )}
      <span>{busy ? 'Membuka Google...' : 'Lanjutkan dengan Google'}</span>
    </button>
  );
}
