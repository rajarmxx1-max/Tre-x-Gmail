'use client';

/**
 * Google OAuth callback. Path wajib: /v1/callback
 * Daftarkan Redirect URI ini di Google Cloud dan Supabase Auth providers.
 */
import { Suspense, useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import { useRouter, useSearchParams } from 'next/navigation';
import { RotateCw, ShieldCheck } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { finishSignIn, safeNext } from '@/lib/auth';
import { AuthNotice } from '@/components/auth/AuthNotice';
import { authErrorMessage, oauthErrorMessage } from '@/components/auth/auth-errors';
import { Footprint } from '@/components/brand/Footprint';
import { Wordmark } from '@/components/brand/Wordmark';

type Phase = 'working' | 'done' | 'error';

function Panel({ children }: { children: React.ReactNode }) {
  return (
    <div className="relative isolate flex min-h-dvh items-center justify-center overflow-hidden bg-trex-jungle px-5 py-12 text-trex-paper">
      <div
        aria-hidden
        className="absolute inset-0 bg-[linear-gradient(158deg,#2B1F06_0%,#6E4C00_58%,#9A6C00_100%)]"
      />
      <div aria-hidden className="absolute -left-20 top-0 size-72 rounded-full bg-trex-fern/25 blur-[90px]" />
      <div aria-hidden className="absolute -bottom-24 -right-16 size-64 rounded-full bg-trex-lime/15 blur-[100px]" />
      <div aria-hidden className="scale-field absolute inset-0 opacity-20" />
      <div aria-hidden className="grain absolute inset-0 opacity-[0.06]" />
      <Footprint className="pointer-events-none absolute bottom-6 left-6 size-20 text-trex-paper/[0.08]" rotate={-14} />

      <div className="relative z-10 w-full max-w-sm rounded-bento glass-strong p-7 text-ink shadow-glass">
        <div className="mb-5 flex items-center justify-between gap-3">
          <Wordmark className="text-lg" />
          <ShieldCheck aria-hidden className="size-5 text-ink-soft" />
        </div>
        {children}
      </div>
    </div>
  );
}

function CallbackInner() {
  const router = useRouter();
  const params = useSearchParams();
  const started = useRef(false);
  const [phase, setPhase] = useState<Phase>('working');
  const [message, setMessage] = useState('Menyelesaikan login Google...');

  const nextParam = params.get('next');
  const nextPath = safeNext(nextParam, '/member/dashboard');
  const loginHref = nextParam ? `/auth?next=${encodeURIComponent(nextParam)}` : '/auth';
  const providerError = params.get('error_description') || params.get('error');

  useEffect(() => {
    if (started.current) return;
    started.current = true;

    let cancelled = false;
    const code = params.get('code');

    async function run() {
      if (providerError) {
        setPhase('error');
        setMessage(oauthErrorMessage(providerError));
        return;
      }

      try {
        if (code) {
          const { error } = await supabase.auth.exchangeCodeForSession(code);
          if (error) {
            // detectSessionInUrl mungkin sudah menukar kode ini lebih dulu.
            const { data } = await supabase.auth.getSession();
            if (!data.session) throw error;
          }
        } else {
          const { data, error } = await supabase.auth.getSession();
          if (error) throw error;
          if (!data.session) {
            await new Promise((resolve) => setTimeout(resolve, 600));
            const again = await supabase.auth.getSession();
            if (!again.data.session) throw new Error('Sesi Google tidak ditemukan. Coba masuk lagi.');
          }
        }

        if (cancelled) return;
        await finishSignIn();
        if (cancelled) return;

        setPhase('done');
        setMessage('Berhasil masuk. Mengalihkan ke dashboard...');
        router.replace(nextPath);
      } catch (err) {
        if (cancelled) return;
        setPhase('error');
        setMessage(authErrorMessage(err));
      }
    }

    run();

    return () => {
      cancelled = true;
    };
  }, [params, nextPath, providerError, router]);

  return (
    <Panel>
      <div aria-live="polite" className="flex flex-col items-center gap-3 text-center">
        {phase === 'working' ? (
          <span
            aria-hidden
            className="size-10 animate-spin rounded-full border-[3px] border-line/60 border-t-trex-forest"
          />
        ) : phase === 'done' ? (
          <ShieldCheck aria-hidden className="size-10 text-trex-forest dark:text-trex-lime" />
        ) : null}

        <h1 className="font-display text-lg font-bold tracking-tight text-ink">
          {phase === 'error' ? 'Login Google gagal' : 'Login Google'}
        </h1>
        <p className="text-sm leading-relaxed text-ink-soft">{message}</p>
      </div>

      {phase === 'error' ? (
        <div className="mt-5 flex flex-col gap-3">
          <AuthNotice
            tone="warn"
            title="Sesi Google belum jadi"
            text="Kamu tetap bisa masuk memakai email dan password, atau ulangi login Google."
          />
          <Link
            href={loginHref}
            className="inline-flex min-h-[48px] w-full items-center justify-center rounded-btn bg-trex-forest px-5 font-display text-[15px] font-semibold text-trex-paper transition-colors duration-300 ease-tide hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-transparent"
          >
            Masuk dengan email
          </Link>
          <button
            type="button"
            onClick={() => window.location.reload()}
            className="inline-flex min-h-[48px] w-full items-center justify-center gap-2 rounded-btn border border-line/65 bg-surface/55 px-5 text-[15px] font-semibold text-ink transition-colors duration-300 ease-tide hover:border-trex-fern/70 hover:bg-surface/80 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-transparent"
          >
            <RotateCw aria-hidden className="size-4" />
            Coba lagi
          </button>
        </div>
      ) : null}
    </Panel>
  );
}

export default function GoogleOAuthCallbackPage() {
  return (
    <Suspense
      fallback={
        <Panel>
          <div className="flex flex-col items-center gap-3 text-center">
            <span aria-hidden className="size-10 animate-spin rounded-full border-[3px] border-line/60 border-t-trex-forest" />
            <p className="text-sm text-ink-soft">Memuat halaman login Google...</p>
          </div>
        </Panel>
      }
    >
      <CallbackInner />
    </Suspense>
  );
}
