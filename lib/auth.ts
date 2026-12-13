import { supabase } from './supabase';
import { api, AppError, friendlyError } from './rpc';
import { getDeviceInfo } from './device';
import { PENDING_SIGNUP_KEY as PENDING_KEY } from './storage-keys';

type Pending = { username?: string; dana?: string; ref?: string };

/** Hanya izinkan path internal untuk parameter ?next=. */
export function safeNext(raw: string | null, fallback: string): string {
  if (!raw || !raw.startsWith('/') || raw.startsWith('//')) return fallback;
  return raw;
}

/** Cek perangkat diblokir. Jika pengecekan itu sendiri gagal, login tetap jalan (dicatat di konsol). */
export async function assertDeviceAllowed(): Promise<void> {
  const { fp } = getDeviceInfo();
  if (!fp) return;
  try {
    const res = await api.checkDeviceAccess(fp);
    if (res?.banned) throw new AppError('Perangkat ini diblokir dari Tre-x. Hubungi admin jika ini keliru.');
  } catch (err) {
    if (err instanceof AppError) throw err;
    console.warn('check_device_access gagal, login dilanjutkan:', err);
  }
}

function readPending(): Pending | null {
  try {
    const raw = localStorage.getItem(PENDING_KEY);
    return raw ? (JSON.parse(raw) as Pending) : null;
  } catch {
    return null;
  }
}

function writePending(p: Pending) {
  try {
    localStorage.setItem(PENDING_KEY, JSON.stringify(p));
  } catch {
    /* penyimpanan penuh atau diblokir: abaikan */
  }
}

function clearPending() {
  try {
    localStorage.removeItem(PENDING_KEY);
  } catch {
    /* abaikan */
  }
}

/** Dipanggil setelah sesi aktif: pastikan profil ada, terapkan referral tertunda, catat perangkat. */
export async function finishSignIn(): Promise<void> {
  const pending = readPending();
  await api.ensureMyProfile(pending?.username, pending?.dana);
  clearPending();
  if (pending?.ref) {
    try {
      await api.recordReferral(pending.ref);
    } catch (e) {
      console.warn('record_referral gagal:', e);
    }
  }
  const info = getDeviceInfo();
  if (info.fp) {
    api.reportMyDevice(info.fp, info.ua, info.label).catch((e) => console.warn('report_my_device gagal:', e));
  }
}

export async function signInWithEmail(email: string, password: string): Promise<void> {
  await assertDeviceAllowed();
  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) throw new AppError(friendlyError(error));
}

export async function signUpMember(input: {
  username: string;
  email: string;
  password: string;
  dana: string;
  referral?: string;
}): Promise<{ needsConfirm: boolean }> {
  await assertDeviceAllowed();
  const ref = input.referral?.trim() || undefined;
  writePending({ username: input.username, dana: input.dana, ref });
  const { data, error } = await supabase.auth.signUp({
    email: input.email,
    password: input.password,
    options: {
      data: { username: input.username, dana: input.dana },
      emailRedirectTo: `${window.location.origin}/auth`,
    },
  });
  if (error) {
    clearPending();
    throw new AppError(friendlyError(error));
  }
  if (!data.session) return { needsConfirm: true };
  await finishSignIn();
  return { needsConfirm: false };
}

export async function signOutEverywhere(): Promise<void> {
  clearPending();
  await supabase.auth.signOut();
}


/** Login / daftar dengan Google OAuth. Callback: /v1/callback */
export async function signInWithGoogle(nextPath = '/member/dashboard'): Promise<void> {
  const origin = typeof window !== 'undefined' ? window.location.origin : '';
  const site = process.env.NEXT_PUBLIC_SITE_URL || origin;
  const redirectTo = `${site.replace(/\/$/, '')}/v1/callback?next=${encodeURIComponent(nextPath)}`;
  const { error } = await supabase.auth.signInWithOAuth({
    provider: 'google',
    options: {
      redirectTo,
      queryParams: { access_type: 'offline', prompt: 'consent' },
    },
  });
  if (error) throw new AppError(friendlyError(error) || error.message || 'Gagal memulai Google login.');
}
