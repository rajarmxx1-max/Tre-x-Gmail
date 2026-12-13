import { supabase } from './supabase';

/** Error yang pesannya sudah ramah dan siap ditampilkan ke pengguna. */
export class AppError extends Error {}

const KNOWN: Array<[RegExp, string]> = [
  [/invalid login credentials/i, 'Email atau password salah.'],
  [/email not confirmed/i, 'Email belum dikonfirmasi. Cek kotak masuk kamu lalu klik tautan konfirmasi.'],
  [/already (registered|exists)/i, 'Email ini sudah terdaftar. Silakan masuk.'],
  [/password.*(least|minimal)/i, 'Password minimal 8 karakter.'],
  [/rate limit|too many requests|over_email_send_rate_limit/i, 'Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.'],
  [/belum login|jwt|not authenticated/i, 'Sesi kamu sudah habis. Silakan masuk lagi.'],
  [/permission denied|forbidden|not allowed/i, 'Kamu tidak punya akses ke fitur ini.'],
  [/failed to fetch|network/i, 'Koneksi bermasalah. Periksa internet kamu lalu coba lagi.'],
];

function rawMessage(raw: unknown): string {
  if (typeof raw === 'string') return raw;
  const m = (raw as { message?: unknown })?.message;
  return typeof m === 'string' ? m : '';
}

/** Ubah error mentah (Supabase/RPC) menjadi pesan Bahasa Indonesia yang ramah. */
export function friendlyError(raw: unknown): string {
  const msg = rawMessage(raw);
  for (const [re, text] of KNOWN) if (re.test(msg)) return text;
  // Pesan Indonesia dari fungsi SQL (mis. "Format foto tidak valid...") boleh diteruskan.
  if (/[a-zA-Z]/.test(msg) && /tidak|gagal|wajib|harus|minimal|maksimal|sudah|belum|format|diblokir|ditutup|telah|hanya|bukan|tidak aktif|ditemukan/i.test(msg)) return msg;
  return 'Terjadi kendala. Coba lagi sebentar.';
}

/** Pesan untuk UI: AppError sudah ramah, error lain diterjemahkan. */
export function toUserMessage(err: unknown): string {
  if (err instanceof AppError) return err.message;
  return friendlyError(err);
}

type Params = Record<string, unknown>;

/** Satu-satunya pintu penulisan data. Semua logika bisnis tetap di RPC Supabase. */
export async function rpc<T>(fn: string, params: Params = {}): Promise<T> {
  const { data, error } = await supabase.rpc(fn, params);
  if (error) {
    console.warn(`[rpc:${fn}]`, error.message);
    throw new AppError(friendlyError(error));
  }
  return data as T;
}

export type DeviceAccess = { banned: boolean; reason?: string; label?: string; banned_at?: string };
export type SiteStatus = { maintenanceMode: boolean; maintenanceMessage: string; webName: string };
export type Profile = {
  id: string;
  email: string;
  username: string;
  dana: string;
  balance: number;
  blocked: boolean;
  photo: string | null;
  created_at: string;
};

/** Wrapper RPC bertipe untuk fase 1 (auth, perangkat, status situs). */
export const api = {
  isAdmin: () => rpc<boolean>('is_admin'),
  isSuperAdmin: () => rpc<boolean>('is_super_admin'),
  publicSiteStatus: () => rpc<SiteStatus>('public_site_status'),
  checkDeviceAccess: (fp: string) => rpc<DeviceAccess>('check_device_access', { p_fp: fp }),
  reportMyDevice: (fp: string, ua: string, label: string) =>
    rpc<boolean>('report_my_device', { p_fp: fp, p_ua: ua, p_label: label }),
  ensureMyProfile: (username?: string, dana?: string) =>
    rpc<Profile>('ensure_my_profile', { p_username: username ?? null, p_dana: dana ?? '' }),
  recordReferral: (ref: string) => rpc<boolean>('record_referral', { p_ref: ref }),
  logClientError: (message: string, stack?: string, context?: Params) =>
    rpc<number>('cg_log_client_error', { p_message: message, p_stack: stack ?? null, p_context: context ?? {} }),
};
