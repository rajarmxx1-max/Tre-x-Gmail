import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@supabase/supabase-js';
import {
  CHECK_MAX,
  chunkSize,
  normalizeCheckEmail,
  type CheckResponse,
  type CheckStatus,
} from '@/lib/checker-core';

export const runtime = 'nodejs';
export const maxDuration = 120;

const CHECK_URL =
  process.env.CHECKER_API_URL || 'https://gmailver.com/php/check1.php';
const KEY_URL =
  process.env.CHECKER_KEY_URL || 'https://gmailver.com/php/key.php';
/** API key upstream: set di Vercel / .env (server only). */
const API_KEY = process.env.CHECKER_API_KEY || '';
/** Opsional: service role tidak dipakai di checker; secret Supabase = SUPABASE_SERVICE_ROLE_KEY di env. */

const UA =
  'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36';

function mapStatus(raw: string): CheckStatus {
  const s = (raw || '').toLowerCase().trim();
  if (s === 'live' || s === 'ok' || s === 'valid') return 'live';
  if (s === 'disabled' || s === 'disable' || s === 'suspend') return 'disabled';
  if (s === 'unregistered' || s === 'not exist' || s === 'not_exist' || s === 'invalid')
    return 'unregistered';
  if (s === 'verify' || s === 'verification' || s === 'captcha') return 'verify';
  if (s === 'failed' || s === 'error') return 'failed';
  return 'unknown';
}

function supabaseFromAuth(authHeader: string | null) {
  const url =
    process.env.NEXT_PUBLIC_SUPABASE_URL ||
    process.env.SUPABASE_URL ||
    'https://mckfredrznpytybmoxjz.supabase.co';
  const key =
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY ||
    process.env.SUPABASE_ANON_KEY ||
    '';
  const client = createClient(url, key, {
    global: { headers: authHeader ? { Authorization: authHeader } : {} },
  });
  return client;
}

async function obtainKey(emails: string[]): Promise<string> {
  // Jika CHECKER_API_KEY sudah diisi, pakai langsung sebagai key body check1.
  if (API_KEY) return API_KEY;

  const res = await fetch(KEY_URL, {
    method: 'POST',
    headers: {
      Accept: 'application/json, text/plain, */*',
      'Content-Type': 'application/json;charset=utf-8',
      'User-Agent': UA,
      Referer: 'https://gmailver.com/',
    },
    body: JSON.stringify({ mail: emails.slice(0, 50), member_token: '' }),
  });
  const text = await res.text();
  let data: unknown;
  try {
    data = JSON.parse(text);
  } catch {
    throw new Error('Upstream key.php tidak mengembalikan JSON valid.');
  }
  const obj = data as Record<string, unknown>;
  const key =
    (typeof obj.key === 'string' && obj.key) ||
    (typeof obj.data === 'string' && obj.data) ||
    (obj.data && typeof (obj.data as { key?: string }).key === 'string'
      ? (obj.data as { key: string }).key
      : '');
  if (!key) throw new Error('Gagal memperoleh key dari upstream.');
  return key;
}

async function checkChunk(
  emails: string[],
  key: string,
  guestId: string,
  fastCheck: boolean,
): Promise<{ email: string; status: CheckStatus }[]> {
  const res = await fetch(CHECK_URL, {
    method: 'POST',
    headers: {
      Accept: 'application/json, text/plain, */*',
      'Content-Type': 'application/json;charset=utf-8',
      'User-Agent': UA,
      Referer: 'https://gmailver.com/',
    },
    body: JSON.stringify({
      mail: emails,
      key,
      fastCheck,
      member_token: '',
      guest_id: guestId,
    }),
  });

  const text = await res.text();
  let body: {
    status?: boolean;
    message?: string;
    data?: { email: string; status: string; index?: number }[];
  };
  try {
    body = JSON.parse(text);
  } catch {
    throw new Error('Upstream check1.php tidak mengembalikan JSON valid.');
  }
  if (!res.ok || body.status === false) {
    throw new Error(body.message || `Upstream error HTTP ${res.status}`);
  }
  const rows = Array.isArray(body.data) ? body.data : [];
  return rows.map((r) => ({
    email: normalizeCheckEmail(r.email || ''),
    status: mapStatus(r.status),
  }));
}

export async function POST(req: NextRequest) {
  const t0 = Date.now();
  try {
    const auth = req.headers.get('authorization');
    if (!auth?.startsWith('Bearer ')) {
      return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
    }

    const supabase = supabaseFromAuth(auth);
    const { data: userData, error: userErr } = await supabase.auth.getUser();
    if (userErr || !userData.user) {
      return NextResponse.json({ error: 'Sesi tidak valid.' }, { status: 401 });
    }

    if (!API_KEY) {
      console.warn('[checker] CHECKER_API_KEY belum di-set: akan coba key.php');
    }

    const body = (await req.json()) as {
      emails?: string[];
      fastCheck?: boolean;
    };
    const raw = Array.isArray(body.emails) ? body.emails : [];
    if (raw.length === 0) {
      return NextResponse.json({ error: 'Daftar email kosong.' }, { status: 400 });
    }
    if (raw.length > CHECK_MAX) {
      return NextResponse.json(
        { error: `Maksimal ${CHECK_MAX} email per permintaan.` },
        { status: 400 },
      );
    }

    const emails = [...new Set(raw.map(normalizeCheckEmail).filter(Boolean))];
    const fastCheck = Boolean(body.fastCheck);
    const guestId = `gm${userData.user.id.replace(/-/g, '').slice(0, 16)}`;

    const key = await obtainKey(emails);
    const size = chunkSize(emails.length);
    const results: { email: string; status: CheckStatus }[] = [];

    for (let i = 0; i < emails.length; i += size) {
      const chunk = emails.slice(i, i + size);
      const part = await checkChunk(chunk, key, guestId, fastCheck);
      results.push(...part);
      // jeda singkat antar chunk agar tidak 429
      if (i + size < emails.length) {
        await new Promise((r) => setTimeout(r, 350));
      }
    }

    // Lengkapi email yang tidak ada di response
    const seen = new Set(results.map((r) => r.email));
    for (const e of emails) {
      if (!seen.has(e)) results.push({ email: e, status: 'unknown' });
    }

    const live: string[] = [];
    const reject: { email: string; status: CheckStatus }[] = [];
    const recheck: string[] = [];

    for (const r of results) {
      if (r.status === 'live') live.push(r.email);
      else if (r.status === 'failed' || r.status === 'unknown') recheck.push(r.email);
      else reject.push(r);
    }

    const response: CheckResponse = {
      live,
      reject,
      recheck,
      total: emails.length,
      fastCheck,
      credits: null,
      meta: {
        cached: 0,
        checked: results.length,
        durationMs: Date.now() - t0,
      },
    };

    return NextResponse.json(response);
  } catch (err) {
    console.error('[checker]', err);
    return NextResponse.json(
      { error: err instanceof Error ? err.message : 'Internal server error' },
      { status: 500 },
    );
  }
}
