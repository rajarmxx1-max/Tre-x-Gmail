'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { motion, useReducedMotion } from 'framer-motion';
import { Mail, Lock, MailCheck, User, Gift } from 'lucide-react';
import { signUpMember } from '@/lib/auth';
import { isValidEmail, isValidUsername } from '@/lib/validate';
import { fadeOnly, fadeUp } from '@/lib/motion';
import { AuthButton } from './AuthButton';
import { AuthField } from './AuthField';
import { AuthNotice } from './AuthNotice';
import { GoogleButton } from './GoogleButton';
import { PasswordStrength } from './PasswordStrength';
import { authErrorMessage } from './auth-errors';

type Values = {
  username: string;
  email: string;
  password: string;
  confirm: string;
  referral: string;
};
type Errors = Partial<Record<keyof Values, string>>;

const MEMBER_HOME = '/member/dashboard';

function validate(values: Values): Errors {
  const errors: Errors = {};

  if (!values.username.trim()) errors.username = 'Username belum diisi.';
  else if (!isValidUsername(values.username)) {
    errors.username = 'Username 3 sampai 24 karakter, hanya huruf, angka, dan garis bawah.';
  }

  if (!values.email.trim()) errors.email = 'Email belum diisi.';
  else if (!isValidEmail(values.email)) errors.email = 'Format email belum benar, contoh nama@email.com.';

  if (!values.password) errors.password = 'Password belum diisi.';
  else if (values.password.length < 8) errors.password = 'Password minimal 8 karakter.';

  if (!values.confirm) errors.confirm = 'Ulangi password kamu.';
  else if (values.confirm !== values.password) errors.confirm = 'Password dan ulangannya belum sama.';

  const referral = values.referral.trim();
  if (referral && !isValidUsername(referral)) {
    errors.referral = 'Kode referral 3 sampai 24 karakter, isinya username temanmu.';
  }

  return errors;
}

export function RegisterForm() {
  const router = useRouter();
  const reduce = useReducedMotion();
  const [values, setValues] = useState<Values>({
    username: '',
    email: '',
    password: '',
    confirm: '',
    referral: '',
  });
  const [errors, setErrors] = useState<Errors>({});
  const [notice, setNotice] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [sentTo, setSentTo] = useState<string | null>(null);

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
      const { needsConfirm } = await signUpMember({
        username: values.username.trim(),
        email: values.email.trim(),
        password: values.password,
        dana: '',
        referral: values.referral.trim() || undefined,
      });

      if (needsConfirm) setSentTo(values.email.trim());
      else router.replace(MEMBER_HOME);
    } catch (err) {
      setNotice(authErrorMessage(err));
    } finally {
      setLoading(false);
    }
  }

  if (sentTo) {
    return (
      <motion.div
        variants={reduce ? fadeOnly : fadeUp}
        initial="hidden"
        animate="show"
        className="flex flex-col items-start gap-3 rounded-card border border-trex-fern/45 bg-trex-fern/10 p-5"
      >
        <MailCheck aria-hidden className="size-9 text-trex-forest dark:text-trex-lime" />
        <div>
          <h2 className="font-display text-lg font-bold text-ink">Cek email untuk konfirmasi</h2>
          <p className="mt-1.5 text-sm leading-relaxed text-ink-soft">
            Kami mengirim tautan konfirmasi ke <span className="font-semibold text-ink">{sentTo}</span>. Klik
            tautan itu, lalu masuk dengan email dan password yang baru kamu buat.
          </p>
          <p className="mt-2 text-sm leading-relaxed text-ink-soft">
            Email belum datang? Tunggu satu menit, lalu periksa folder spam.
          </p>
        </div>
        <Link
          href="/auth"
          className="rounded-input text-sm font-semibold text-trex-forest underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
        >
          Ke halaman masuk
        </Link>
      </motion.div>
    );
  }

  return (
    <form onSubmit={handleSubmit} noValidate className="flex flex-col gap-4">
      {notice ? <AuthNotice tone="warn" title="Pendaftaran gagal" text={notice} /> : null}

      <AuthField
        label="Username"
        name="username"
        autoComplete="username"
        placeholder="misalnya trex_hunter"
        hint="Dipakai teman untuk kode referral kamu."
        icon={<User aria-hidden className="size-5" />}
        value={values.username}
        error={errors.username}
        onChange={(event) => update('username', event.target.value)}
      />

      <AuthField
        label="Email"
        name="email"
        type="email"
        inputMode="email"
        autoComplete="email"
        placeholder="nama@email.com"
        hint="Tautan konfirmasi dikirim ke alamat ini."
        icon={<Mail aria-hidden className="size-5" />}
        value={values.email}
        error={errors.email}
        onChange={(event) => update('email', event.target.value)}
      />

      <div>
        <AuthField
          label="Password"
          name="password"
          type="password"
          revealable
          autoComplete="new-password"
          placeholder="Minimal 8 karakter"
          icon={<Lock aria-hidden className="size-5" />}
          value={values.password}
          error={errors.password}
          onChange={(event) => update('password', event.target.value)}
        />
        {values.password ? <PasswordStrength value={values.password} /> : null}
      </div>

      <AuthField
        label="Ulangi password"
        name="confirm"
        type="password"
        revealable
        autoComplete="new-password"
        placeholder="Ketik ulang password"
        icon={<Lock aria-hidden className="size-5" />}
        value={values.confirm}
        error={errors.confirm}
        onChange={(event) => update('confirm', event.target.value)}
      />

      <AuthField
        label="Kode referral (opsional)"
        name="referral"
        autoComplete="off"
        placeholder="Username teman yang mengundangmu"
        icon={<Gift aria-hidden className="size-5" />}
        value={values.referral}
        error={errors.referral}
        onChange={(event) => update('referral', event.target.value)}
      />

      <AuthButton type="submit" loading={loading} loadingText="Membuat akun...">
        Buat akun
      </AuthButton>

      <div className="flex items-center gap-3 py-0.5" aria-hidden>
        <span className="h-px flex-1 bg-line/55" />
        <span className="text-xs font-medium text-ink-soft">atau</span>
        <span className="h-px flex-1 bg-line/55" />
      </div>

      <GoogleButton next={MEMBER_HOME} disabled={loading} onError={setNotice} />

      <p className="text-xs leading-relaxed text-ink-soft">
        Dengan membuat akun, kamu setuju pada{' '}
        <Link
          href="/rules"
          className="rounded-input font-semibold text-trex-forest underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
        >
          Aturan
        </Link>{' '}
        dan{' '}
        <Link
          href="/terms"
          className="rounded-input font-semibold text-trex-forest underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
        >
          Ketentuan
        </Link>{' '}
        Tre-x Gmail.
      </p>

      <p className="text-center text-sm text-ink-soft">
        Sudah punya akun?{' '}
        <Link
          href="/auth"
          className="rounded-input font-semibold text-trex-forest underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] dark:text-trex-lime"
        >
          Masuk di sini
        </Link>
      </p>
    </form>
  );
}
