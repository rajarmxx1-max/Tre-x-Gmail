export type CheckStatus = 'live' | 'verify' | 'unregistered' | 'disabled' | 'failed' | 'unknown';

export type CheckResponse = {
  live: string[];
  reject: { email: string; status: CheckStatus }[];
  recheck: string[];
  total: number;
  fastCheck: boolean;
  credits: number | null;
  meta: { cached: number; checked: number; durationMs: number; warning?: string };
};

export const CHECK_MAX = 1000;

/** Kunci cache sama dengan email_norm_key() untuk gmail: titik dan +alias digabung. */
export function normalizeCheckEmail(raw: string): string {
  const e = raw.trim().toLowerCase();
  const at = e.lastIndexOf('@');
  if (at < 0) return e;
  const loc = e.slice(0, at);
  const dom = e.slice(at);
  if (dom === '@gmail.com' || dom === '@googlemail.com') return `${loc.split('+')[0].replace(/\./g, '')}@gmail.com`;
  return e;
}

/** Ukuran chunk adaptif sesuai PRD 6.15. */
export function chunkSize(total: number): number {
  if (total <= 50) return 25;
  if (total <= 200) return 50;
  if (total <= 500) return 80;
  return 100;
}

export function badgeTone(score: number, green: number, orange: number): 'green' | 'orange' | 'red' {
  if (score >= green) return 'green';
  if (score >= orange) return 'orange';
  return 'red';
}
