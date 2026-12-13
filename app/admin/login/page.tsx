import type { Metadata } from 'next';
import { AuthShell } from '@/components/auth/AuthShell';
import { AdminLoginForm } from '@/components/auth/AdminLoginForm';

export const metadata: Metadata = {
  title: 'Masuk admin',
  description: 'Masuk ke panel admin Tre-x Gmail.',
  robots: { index: false, follow: false },
};

export default function AdminLoginPage() {
  return (
    <AuthShell
      variant="admin"
      panelTitle="Panel admin Tre-x Gmail"
      panelText="Periksa setoran, proses penarikan, atur harga room, dan pantau aktivitas member dari satu tempat."
    >
      <div className="mb-6">
        <h1 id="auth-heading" className="font-display text-2xl font-bold tracking-tight text-ink">
          Masuk sebagai admin
        </h1>
        <p className="mt-1.5 text-sm leading-relaxed text-ink-soft">
          Gunakan akun admin yang diberikan pemilik platform.
        </p>
      </div>

      <AdminLoginForm />
    </AuthShell>
  );
}
