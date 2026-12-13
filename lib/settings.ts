import { supabase } from './supabase';

export type Settings = {
  webName: string;
  pengumuman: string;
  announcementEnabled: boolean;
  captchaPrice: number;
  khususPrice: number;
  roomCaptchaOpen: boolean;
  roomKhususOpen: boolean;
  communityOpen: boolean;
  communityClosedReason: string;
  withdrawOpen: boolean;
  gmailTarget: number;
  generatorEnabled: boolean;
  stockReturnMinutes: number;
  minWithdraw: number;
  leaderboardLimit: number;
  waChannelUrl: string;
  tutorialVideoUrl: string;
  supportLabel: string;
  maintenanceMode: boolean;
  maintenanceMessage: string;
  welcomeEnabled: boolean;
  welcomeText: string;
  welcomeReturnText: string;
  passwordRooms: Record<string, string>;
  referralBonus: number;
  referralTarget: number;
  referralMinAccepted: number;
};

// Nilai cadangan bila pengaturan belum ada. RPC tetap menjadi penegak aturan.
export const DEFAULT_SETTINGS: Settings = {
  webName: 'Tre-x Gmail',
  pengumuman: '',
  announcementEnabled: true,
  captchaPrice: 1000,
  khususPrice: 1500,
  roomCaptchaOpen: true,
  roomKhususOpen: true,
  communityOpen: true,
  communityClosedReason: '',
  withdrawOpen: true,
  gmailTarget: 0,
  generatorEnabled: true,
  stockReturnMinutes: 150,
  minWithdraw: 1000, // TODO(K2): minimum penarikan dari setting `minWithdraw`.
  leaderboardLimit: 10,
  waChannelUrl: '',
  tutorialVideoUrl: '',
  supportLabel: 'Bantuan',
  maintenanceMode: false,
  maintenanceMessage: '',
  welcomeEnabled: true,
  welcomeText: '',
  welcomeReturnText: '',
  passwordRooms: {},
  referralBonus: 15000, // TODO(K7): target 15 sesuai default usulan.
  referralTarget: 15,
  referralMinAccepted: 1,
};

function bool(raw: Record<string, unknown>, key: string, fallback = true): boolean {
  // Sama dengan setting_not_false() di SQL: terbuka kecuali diset false.
  // `fallback` dipakai hanya jika key belum ada sama sekali (mis. nama setting lama).
  const v = raw[key];
  if (v === undefined || v === null) return fallback;
  return v !== false && v !== 'false';
}

function num(raw: Record<string, unknown>, key: string, fallback: number): number {
  const v = raw[key];
  if (v === undefined || v === null || v === '') return fallback;
  const n = Number(v);
  return Number.isFinite(n) ? n : fallback;
}

function text(raw: Record<string, unknown>, key: string, fallback: string): string {
  return typeof raw[key] === 'string' ? (raw[key] as string) : fallback;
}

export function parseSettings(raw: Record<string, unknown>): Settings {
  const rooms = raw.passwordRooms;
  return {
    webName: text(raw, 'webName', DEFAULT_SETTINGS.webName) || DEFAULT_SETTINGS.webName,
    pengumuman: text(raw, 'announcementText', text(raw, 'pengumuman', '')),
    announcementEnabled: bool(raw, 'announcementEnabled'),
    captchaPrice: num(raw, 'captchaPrice', DEFAULT_SETTINGS.captchaPrice),
    // Database membaca `generatePrice` / `roomGenerateOpen` (save_settings, submit_emails).
    khususPrice: num(raw, 'generatePrice', num(raw, 'khususPrice', DEFAULT_SETTINGS.khususPrice)),
    roomCaptchaOpen: bool(raw, 'roomCaptchaOpen'),
    roomKhususOpen: bool(raw, 'roomGenerateOpen', bool(raw, 'roomKhususOpen')),
    communityOpen: bool(raw, 'communityOpen'),
    communityClosedReason: text(raw, 'communityClosedReason', ''),
    withdrawOpen: bool(raw, 'withdrawOpen'),
    gmailTarget: num(raw, 'gmailTarget', 0),
    generatorEnabled: bool(raw, 'generatorEnabled'),
    stockReturnMinutes: num(raw, 'stockReturnMinutes', 150),
    minWithdraw: num(raw, 'minWithdraw', DEFAULT_SETTINGS.minWithdraw),
    leaderboardLimit: num(raw, 'leaderboardLimit', 10),
    waChannelUrl: text(raw, 'waChannelUrl', ''),
    tutorialVideoUrl: text(raw, 'tutorialVideoUrl', ''),
    supportLabel: text(raw, 'supportLabel', 'Bantuan'),
    maintenanceMode: bool(raw, 'maintenanceMode'),
    maintenanceMessage: text(raw, 'maintenanceMessage', ''),
    welcomeEnabled: bool(raw, 'welcomeEnabled'),
    welcomeText: text(raw, 'welcomeText', ''),
    welcomeReturnText: text(raw, 'welcomeReturnText', ''),
    passwordRooms: rooms && typeof rooms === 'object' ? (rooms as Record<string, string>) : {},
    referralBonus: num(raw, 'referralBonus', 15000),
    referralTarget: num(raw, 'referralTarget', 15),
    referralMinAccepted: num(raw, 'referralMinAccepted', 1),
  };
}

export async function fetchSettings(): Promise<Settings> {
  const { data, error } = await supabase.from('app_settings').select('data').eq('id', 'global').maybeSingle();
  if (error) throw error;
  return parseSettings(((data?.data as Record<string, unknown> | null) ?? {}) as Record<string, unknown>);
}
