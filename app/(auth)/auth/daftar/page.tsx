import type { Metadata } from 'next';
import { AuthShell } from '@/components/auth/AuthShell';
import { RegisterForm } from '@/components/auth/RegisterForm';
import { SignedInRedirect } from '@/components/auth/SignedInRedirect';

export const metadata: Metadata = {
  title: 'Daftar',
  description: 'Buat akun Tre-x Gmail dan mulai setor akun Gmail untuk penghasilan sampingan.',
};

export default function RegisterPage() {
  return (
    <AuthShell
      panelTitle="Mulai setor, mulai dapat saldo"
      panelText="Satu akun untuk setor Gmail, memantau pemeriksaan admin, dan menarik saldo ke dompet digital."
    >
      <SignedInRedirect fallback="/member/dashboard" />

      <div className="mb-6">
        <h1 id="auth-heading" className="font-display text-2xl font-bold tracking-tight text-ink">
          Daftar akun Tre-x Gmail
        </h1>
        <p className="mt-1.5 text-sm leading-relaxed text-ink-soft">
          Isi data di bawah, lalu konfirmasi lewat email.
        </p>
      </div>

      <RegisterForm />
    </AuthShell>
  );
}
