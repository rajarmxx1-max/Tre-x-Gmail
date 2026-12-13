'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import { Mail, Lock, ShieldCheck } from 'lucide-react';
import { finishSignIn, signInWithEmail } from '@/lib/auth';
import { api } from '@/lib/rpc';
import { isValidEmail } from '@/lib/validate';
import { AuthButton } from './AuthButton';
import { AuthField } from './AuthField';
import { AuthNotice } from './AuthNotice';
import { authErrorMessage } from './auth-errors';

type Values = { email: string; password: string };
type Errors = Partial<Record<keyof Values, string>>;

function validate(values: Values): Errors {
  const errors: Errors = {};
  if (!values.email.trim()) errors.email = 'Email admin belum diisi.';
  else if (!isValidEmail(values.email)) errors.email = 'Format email belum benar, contoh nama@email.com.';
  if (!values.password) errors.password = 'Password belum diisi.';
  return errors;
}

export function AdminLoginForm() {
  const router = useRouter();
  const [values, setValues] = useState<Values>({ email: '', password: '' });
  const [errors, setErrors] = useState<Errors>({});
  const [notice, setNotice] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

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

      // Gagal memeriksa hak akses tidak boleh mengunci admin yang sah.
      let allowed = true;
      try {
        allowed = await api.isAdmin();
      } catch {
        allowed = true;
      }

      if (!allowed) {
        setNotice('Akun ini masuk, tetapi belum punya akses admin. Hubungi pemilik platform bila ini keliru.');
        return;
      }

      router.replace('/admin');
    } catch (err) {
      setNotice(authErrorMessage(err));
    } finally {
      setLoading(false);
    }
  }

  return (
    <form onSubmit={handleSubmit} noValidate className="flex flex-col gap-4">
      {notice ? <AuthNotice tone="warn" title="Tidak bisa masuk panel admin" text={notice} /> : null}

      <AuthField
        label="Email admin"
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
        placeholder="Password akun admin"
        icon={<Lock aria-hidden className="size-5" />}
        value={values.password}
        error={errors.password}
        onChange={(event) => update('password', event.target.value)}
      />

      <AuthButton type="submit" loading={loading} loadingText="Memeriksa akses..." icon={<ShieldCheck aria-hidden className="size-5" />}>
        Masuk ke panel
      </AuthButton>

      <p className="text-xs leading-relaxed text-ink-soft">
        Halaman ini hanya untuk pengelola. Semua tindakan di panel admin tercatat di Activity Logs.
      </p>
    </form>
  );
}
