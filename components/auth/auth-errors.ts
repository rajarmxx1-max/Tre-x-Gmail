import { AppError, friendlyError } from '@/lib/rpc';

/**
 * Terjemahan error auth Supabase ke kalimat Indonesia yang bisa dibaca member.
 * Dipakai form login, daftar, admin, dan callback Google.
 */
const AUTH_KNOWN: Array<[RegExp, string]> = [
  [/invalid login credentials/i, 'Email atau password salah. Periksa lagi penulisannya.'],
  [/email not confirmed/i, 'Email belum dikonfirmasi. Buka tautan konfirmasi di kotak masuk kamu, lalu masuk lagi.'],
  [/already (registered|exists)|user already/i, 'Email ini sudah terdaftar. Coba masuk memakai email tersebut.'],
  [
    /for security purposes|only request this after|rate limit|too many requests|over_email_send_rate_limit/i,
    'Terlalu banyak percobaan. Tunggu sekitar satu menit, lalu coba lagi.',
  ],
  [/password should be at least|password.*(least|minimal)|weak password/i, 'Password terlalu pendek. Pakai minimal 8 karakter.'],
  [/signups? not allowed|signup is disabled/i, 'Pendaftaran akun sedang ditutup. Coba lagi nanti.'],
  [/invalid email|unable to validate email|email address .* is invalid/i, 'Alamat email tidak valid. Periksa penulisannya.'],
  [/provider is not enabled|unsupported provider/i, 'Login Google belum aktif di server. Pakai email dan password dulu.'],
  [/failed to fetch|network|load failed|timeout/i, 'Koneksi bermasalah. Periksa internet kamu, lalu coba lagi.'],
  [/auth session missing|jwt|session not found/i, 'Sesi kamu sudah berakhir. Silakan masuk lagi.'],
];

function rawText(err: unknown): string {
  if (typeof err === 'string') return err;
  if (err instanceof Error) return err.message;
  if (err && typeof err === 'object') {
    const message = (err as { message?: unknown }).message;
    if (typeof message === 'string') return message;
  }
  return '';
}

export function authErrorMessage(err: unknown): string {
  const raw = rawText(err);
  for (const [pattern, text] of AUTH_KNOWN) {
    if (pattern.test(raw)) return text;
  }
  // AppError dari lib/rpc sudah ramah; pakai pesannya apa adanya.
  if (err instanceof AppError && err.message) return err.message;
  return friendlyError(err);
}

/** Error dari penyedia OAuth (query string Google) belum tentu berbentuk Error. */
export function oauthErrorMessage(raw: string): string {
  if (/access_denied|cancel|denied/i.test(raw)) return 'Kamu membatalkan proses login Google. Silakan coba lagi bila berubah pikiran.';
  if (/invalid_request|redirect_uri|mismatch/i.test(raw)) {
    return 'Alamat callback Google tidak cocok. Hubungi admin supaya rute /v1/callback didaftarkan.';
  }
  if (/server_error|temporarily_unavailable/i.test(raw)) {
    return 'Server Google sedang sibuk. Tunggu sebentar, lalu coba masuk lagi.';
  }
  return authErrorMessage(new Error(raw));
}
