import { supabase } from './supabase';
import type { CheckResponse } from './checker-core';

export { CHECK_MAX, badgeTone, chunkSize, normalizeCheckEmail } from './checker-core';
export type { CheckResponse, CheckStatus } from './checker-core';

/** Panggil Route Handler checker dengan token sesi member/admin. */
export async function checkEmails(emails: string[]): Promise<CheckResponse> {
  const { data } = await supabase.auth.getSession();
  const token = data.session?.access_token;
  if (!token) throw new Error('Sesi kamu sudah habis. Silakan masuk lagi.');
  const res = await fetch('/api/checker', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ emails }),
  });
  const body = (await res.json().catch(() => ({}))) as Partial<CheckResponse> & { error?: string };
  if (!res.ok) throw new Error(body.error || 'Cek email gagal. Coba lagi.');
  return body as CheckResponse;
}
