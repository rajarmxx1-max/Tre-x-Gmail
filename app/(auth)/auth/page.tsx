import type { Metadata } from 'next';
import { AuthShell } from '@/components/auth/AuthShell';
import { LoginForm } from '@/components/auth/LoginForm';
import { SignedInRedirect } from '@/components/auth/SignedInRedirect';

export const metadata: Metadata = {
  title: 'Masuk',
  description: 'Masuk ke akun Tre-x Gmail untuk memantau setoran, saldo, dan penarikan.',
};

export default function LoginPage() {
  return (
    <AuthShell
      panelTitle="Hutan setoranmu menunggu"
      panelText="Masuk untuk melihat status setoran Gmail, saldo yang sudah masuk, dan penarikan ke DANA, GoPay, atau SeaBank."
    >
      <SignedInRedirect />

      <div className="mb-6">
        <h1 id="auth-heading" className="font-display text-2xl font-bold tracking-tight text-ink">
          Masuk ke Tre-x Gmail
        </h1>
        <p className="mt-1.5 text-sm leading-relaxed text-ink-soft">
          Pakai email dan password yang kamu daftarkan.
        </p>
      </div>

      <LoginForm />
    </AuthShell>
  );
}
