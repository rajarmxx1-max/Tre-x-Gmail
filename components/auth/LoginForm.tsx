'use client';

import { useEffect, useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { Mail, Lock } from 'lucide-react';
import { finishSignIn, safeNext, signInWithEmail } from '@/lib/auth';
import { isValidEmail } from '@/lib/validate';
import { AuthButton } from './AuthButton';
import { AuthField } from './AuthField';
import { AuthNotice } from './AuthNotice';
import { GoogleButton } from './GoogleButton';
import { authErrorMessage } from './auth-errors';

type Values = { email: string; password: string };
type Errors = Partial<Record<keyof Values, string>>;

const MEMBER_HOME = '/member/dashboard';

function validate(values: Values): Errors {
  const errors: Errors = {};
  if (!values.email.trim()) errors.email = 'Email belum diisi.';
  else if (!isValidEmail(values.email)) errors.email = 'Format email belum benar, contoh nama@email.com.';
  if (!values.password) errors.password = 'Password belum diisi.';
  return errors;
}

/** Baca ?next= saat submit. Tidak memakai useSearchParams agar halaman tetap statis. */
function nextTarget(): string {
  if (typeof window === 'undefined') return MEMBER_HOME;
  return safeNext(new URLSearchParams(window.location.search).get('next'), MEMBER_HOME);
}

export function LoginForm() {
  const router = useRouter();
  const [values, setValues] = useState<Values>({ email: '', password: '' });
  const [errors, setErrors] = useState<Errors>({});
  const [notice, setNotice] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [oauthNext, setOauthNext] = useState(MEMBER_HOME);

  // ?next= baru dibaca setelah mount supaya render server dan klien tetap sama.
  useEffect(() => {
    setOauthNext(nextTarget());
  }, []);

  function update(field: keyof Values, value: string) {
    setValues((current) => ({ ...current, [field]: value }));
    setErrors((current) => ({ ...current, [field]: undefined }));
    setNotice(null);
  }

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (loading) return;

    const found = validate(values);
    setErrors(found);
    setNotice(null);
    if (Object.keys(found).length > 0) return;

    setLoading(true);
    try {
      await signInWithEmail(values.email.trim(), values.password);
      await finishSignIn();
      router.replace(nextTarget());
    } catch (err) {
      setNotice(authErrorMessage(err));
    } finally {
      setLoading(false);
    }
  }

  return (
    <form onSubmit={handleSubmit} noValidate className="flex flex-col gap-4">
      {notice ? <AuthNotice tone="warn" title="Gagal masuk" text={notice} /> : null}

      <AuthField
        label="Email"
        name="email"
        type="email"
        inputMode="email"
        autoComplete="email"
        placeholder="nama@email.com"
        icon={<Mail aria-hidden className="size-5" />}
        value={values.email}
        error={errors.email}
        onChange={(event) => update('email', event.target.value)}
      />

      <AuthField
        label="Password"
        name="password"
        type="password"
        revealable
        autoComplete="current-password"
        placeholder="Password akun kamu"
        icon={<Lock aria-hidden className="size-5" />}
        value={values.password}
        error={errors.password}
        onChange={(event) => update('password', event.target.value)}
      />

      <AuthButton type="submit" loading={loading} loadingText="Memeriksa akun...">
        Masuk
      </AuthButton>

      <div className="flex items-center gap-3 py-0.5" aria-hidden>
        <span className="h-px flex-1 bg-line/55" />
        <span className="text-xs font-medium text-ink-soft">atau</span>
        <span className="h-px flex-1 bg-line/55" />
      </div>

      <GoogleButton next={oauthNext} disabled={loading} onError={setNotice} />

      <p className="text-center text-sm text-ink-soft">
        Belum punya akun?{' '}
        <Link
          href="/auth/daftar"
          className="rounded-input font-semibold text-trex-forest underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
        >
          Daftar di sini
        </Link>
      </p>
    </form>
  );
}
