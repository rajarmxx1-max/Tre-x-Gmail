'use client';

import { useState, type FormEvent } from 'react';
import { Save } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Input } from '@/components/ui/Input';
import { useToast } from '@/components/ui/Toast';
import { useRoleContext } from '@/components/guards/AccessGate';
import { memberApi } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { formatDate, formatRupiah } from '@/lib/format';
import { isValidDana, isValidUsername } from '@/lib/validate';

/** Form profil member: username dan nomor DANA bisa diubah, email tetap. */
export function ProfileForm() {
  const { profile, refreshProfile, reload } = useRoleContext();
  const toast = useToast();

  const [username, setUsername] = useState(profile?.username ?? '');
  const [dana, setDana] = useState(profile?.dana ?? '');
  const [touched, setTouched] = useState({ username: false, dana: false });
  const [submitted, setSubmitted] = useState(false);
  const [saving, setSaving] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);

  if (!profile) {
    return (
      <Card className="space-y-3">
        <h2 className="font-display text-lg font-bold text-ink">Profil belum termuat</h2>
        <p className="text-sm text-ink-soft">Data profil kamu belum bisa dibaca. Coba muat ulang sebentar lagi.</p>
        <Button variant="outline" onClick={reload}>
          Muat ulang
        </Button>
      </Card>
    );
  }

  const danaDigits = dana.replace(/[\s-]/g, '');
  const usernameError = !username.trim()
    ? 'Username wajib diisi.'
    : !isValidUsername(username)
      ? 'Username 3–24 karakter, hanya huruf, angka, dan garis bawah.'
      : undefined;
  const danaError =
    danaDigits.length > 0 && !isValidDana(danaDigits)
      ? 'Nomor DANA harus diawali 08 dan terdiri dari 10–13 digit angka.'
      : undefined;

  const dirty = username.trim() !== profile.username || danaDigits !== (profile.dana ?? '');
  const showUsername = submitted || touched.username;
  const showDana = submitted || touched.dana;
  const initial = (profile.username || profile.email || '?').trim().charAt(0).toUpperCase();

  async function save(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setSubmitted(true);
    setFormError(null);
    if (usernameError || danaError || !dirty || saving) return;

    setSaving(true);
    try {
      await memberApi.updateMyProfile(username.trim(), danaDigits);
      await refreshProfile();
      toast('Profil tersimpan.', 'ok');
      setSubmitted(false);
      setTouched({ username: false, dana: false });
    } catch (err) {
      const message = toUserMessage(err);
      setFormError(message);
      toast(message, 'error');
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="grid gap-6 lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)]">
      <Card>
        <form onSubmit={save} noValidate className="space-y-5">
          <div className="flex items-center gap-4 border-b border-line/50 pb-5">
            <span
              aria-hidden
              className="grid size-14 shrink-0 place-items-center rounded-full bg-trex-deep/10 font-display text-xl font-bold text-trex-deep dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              {initial}
            </span>
            <div className="min-w-0">
              <p className="truncate font-display text-lg font-bold text-ink">{profile.username}</p>
              <p className="truncate text-sm text-ink-soft">{profile.email}</p>
            </div>
          </div>

          <Input
            label="Username"
            name="username"
            value={username}
            onChange={(e) => setUsername(e.target.value)}
            onBlur={() => setTouched((t) => ({ ...t, username: true }))}
            error={showUsername ? usernameError : undefined}
            hint="Dipakai di leaderboard, referral, dan riwayat setoran."
            autoComplete="username"
            maxLength={24}
            required
          />

          <Input
            label="Email"
            name="email"
            value={profile.email}
            readOnly
            hint="Email akun tidak bisa diubah."
          />

          <Input
            label="Nomor DANA"
            name="dana"
            value={dana}
            onChange={(e) => setDana(e.target.value)}
            onBlur={() => setTouched((t) => ({ ...t, dana: true }))}
            error={showDana ? danaError : undefined}
            hint="Diawali 08, 10–13 digit. Boleh dikosongkan bila belum ada."
            inputMode="numeric"
            autoComplete="tel"
            placeholder="08xxxxxxxxxx"
          />

          {formError && (
            <p role="alert" className="text-sm font-medium text-danger">
              {formError}
            </p>
          )}

          <div className="flex flex-wrap items-center gap-3">
            <Button type="submit" loading={saving} disabled={!dirty || saving} icon={<Save className="size-4" />}>
              Simpan perubahan
            </Button>
            <p className="text-sm text-ink-soft" aria-live="polite">
              {dirty ? 'Ada perubahan yang belum disimpan.' : 'Tidak ada perubahan.'}
            </p>
          </div>
        </form>
      </Card>

      <Card className="space-y-5">
        <h2 className="font-display text-lg font-bold text-ink">Ringkasan akun</h2>
        <dl className="space-y-4 text-sm">
          <div>
            <dt className="text-ink-soft">Saldo</dt>
            <dd className="mt-0.5 font-display text-2xl font-bold tabular text-ink">{formatRupiah(profile.balance)}</dd>
          </div>
          <div>
            <dt className="text-ink-soft">Nomor DANA tersimpan</dt>
            <dd className="mt-0.5 font-mono font-semibold text-ink">{profile.dana || 'Belum diisi'}</dd>
          </div>
          <div>
            <dt className="text-ink-soft">Status akun</dt>
            <dd className="mt-0.5 font-semibold text-ink">Aktif</dd>
          </div>
          <div>
            <dt className="text-ink-soft">Member sejak</dt>
            <dd className="mt-0.5 font-semibold text-ink">{formatDate(profile.created_at)}</dd>
          </div>
        </dl>
        <p className="rounded-[12px] glass-strong p-3 text-sm text-ink-soft">
          Perubahan username ikut mengubah kode referral kamu.
        </p>
      </Card>
    </div>
  );
}
