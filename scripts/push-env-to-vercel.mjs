#!/usr/bin/env node
/**
 * push-env-to-vercel.mjs
 * ---------------------------------------------------------------------------
 * Mendorong variabel environment dari file lokal (default: .env.local)
 * ke Environment Variables sebuah project Vercel via Vercel REST API.
 *
 * Tanpa dependensi tambahan. Butuh Node.js 18+.
 *
 * SETUP (sekali saja):
 *   1. Buat token: https://vercel.com/account/tokens
 *   2. Set di terminal:
 *        export VERCEL_TOKEN="xxxxxxxx"
 *        export VERCEL_PROJECT="tre-x-gmail"        # nama atau ID project
 *        export VERCEL_TEAM_ID="team_xxxx"          # opsional, hanya jika project di Team
 *
 * CONTOH:
 *   node scripts/push-env-to-vercel.mjs --dry-run
 *   node scripts/push-env-to-vercel.mjs
 *   node scripts/push-env-to-vercel.mjs --file .env.production --env production
 *   node scripts/push-env-to-vercel.mjs --only SUPABASE_SERVICE_ROLE_KEY,CHECKER_API_KEY
 *   node scripts/push-env-to-vercel.mjs --skip SUPABASE_URL
 *
 * OPSI:
 *   --file <path>     File sumber (default: .env.local)
 *   --env <list>      Target, dipisah koma: production,preview,development
 *                     (default: production,preview)
 *   --only <list>     Hanya kirim key tertentu
 *   --skip <list>     Lewati key tertentu
 *   --dry-run         Tampilkan apa yang akan dikirim, tanpa mengirim ke Vercel
 *   --help            Tampilkan bantuan
 *
 * PERILAKU:
 *   - Pakai upsert: key yang sudah ada akan DIPERBARUI, tidak duplikat.
 *   - Nilai kosong dan baris komentar (#) dilewati.
 *   - CHECKER_API_KEY dilewati secara default (key dibuat otomatis lewat
 *     CHECKER_KEY_URL / key.php). Paksa kirim dengan --only CHECKER_API_KEY.
 *   - Key NEXT_PUBLIC_* dikirim sebagai "plain" (memang terekspos ke browser).
 *     Key lain dikirim sebagai "encrypted".
 *   - Nilai TIDAK pernah dicetak utuh ke terminal (hanya ditampilkan sebagian).
 *   - Memberi peringatan jika nilai mengandung "localhost" (salah untuk production).
 * ---------------------------------------------------------------------------
 */

import { readFileSync, existsSync } from 'node:fs';
import { resolve } from 'node:path';

const API = 'https://api.vercel.com';
const VALID_TARGETS = ['production', 'preview', 'development'];

// ---------------------------------------------------------------- helpers ---

function usage() {
  const text = readFileSync(new URL(import.meta.url), 'utf8');
  const block = text.split('/**')[1].split('*/')[0];
  console.log(block.replace(/^ \* ?/gm, '').trim());
}

function parseArgs(argv) {
  const opts = {
    file: '.env.local',
    targets: ['production', 'preview'],
    only: null,
    skip: new Set(),
    dryRun: false,
  };
  const list = (v) => v.split(',').map((s) => s.trim()).filter(Boolean);

  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    const next = () => {
      const v = argv[++i];
      if (v === undefined) throw new Error(`Opsi ${a} butuh nilai`);
      return v;
    };
    switch (a) {
      case '--file': opts.file = next(); break;
      case '--env': opts.targets = list(next()); break;
      case '--only': opts.only = new Set(list(next())); break;
      case '--skip': opts.skip = new Set(list(next())); break;
      case '--dry-run': opts.dryRun = true; break;
      case '--help': case '-h': usage(); process.exit(0); break;
      default: throw new Error(`Opsi tidak dikenal: ${a} (lihat --help)`);
    }
  }

  const bad = opts.targets.filter((t) => !VALID_TARGETS.includes(t));
  if (bad.length) throw new Error(`Target env tidak valid: ${bad.join(', ')}`);
  return opts;
}

/** Parser .env sederhana: mendukung komentar, "export ", dan tanda kutip. */
function parseEnvFile(path) {
  const abs = resolve(path);
  if (!existsSync(abs)) throw new Error(`File tidak ditemukan: ${abs}`);

  const out = new Map();
  const lines = readFileSync(abs, 'utf8').split(/\r?\n/);
  for (const raw of lines) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const m = line.match(/^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/);
    if (!m) continue;
    const key = m[1];
    let value = m[2];
    // Buang komentar di akhir baris untuk nilai tanpa kutip: KEY=abc # catatan
    if (!/^["']/.test(value)) value = value.replace(/\s+#.*$/, '');
    value = value.trim();
    if ((value.startsWith('"') && value.endsWith('"')) ||
        (value.startsWith("'") && value.endsWith("'"))) {
      value = value.slice(1, -1);
    }
    out.set(key, value); // baris terakhir menang (sama seperti dotenv)
  }
  return out;
}

function mask(value) {
  if (value.length <= 8) return '********';
  return `${value.slice(0, 4)}…${value.slice(-4)} (${value.length} karakter)`;
}

function buildEndpoint() {
  const project = process.env.VERCEL_PROJECT;
  const teamId = process.env.VERCEL_TEAM_ID;
  const qs = new URLSearchParams({ upsert: 'true' });
  if (teamId) qs.set('teamId', teamId);
  return `${API}/v10/projects/${encodeURIComponent(project)}/env?${qs}`;
}

async function pushOne({ key, value, targets }) {
  const type = key.startsWith('NEXT_PUBLIC_') ? 'plain' : 'encrypted';
  const res = await fetch(buildEndpoint(), {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${process.env.VERCEL_TOKEN}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ key, value, type, target: targets }),
  });

  let body = null;
  try { body = await res.json(); } catch { /* respons kosong */ }

  if (!res.ok) {
    const msg = body?.error?.message || res.statusText;
    throw new Error(`HTTP ${res.status}: ${msg}`);
  }
  return type;
}

// ------------------------------------------------------------------- main ---

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const env = parseEnvFile(opts.file);

  // Kumpulkan key yang akan dikirim.
  const plan = [];
  const skipped = [];
  for (const [key, value] of env) {
    if (opts.only && !opts.only.has(key)) continue;
    if (opts.skip.has(key)) { skipped.push(`${key} (--skip)`); continue; }
    if (value === '') { skipped.push(`${key} (kosong)`); continue; }
    // CHECKER_API_KEY sengaja tidak dikirim: bila kosong, app/api/checker memanggil
    // CHECKER_KEY_URL (key.php) otomatis untuk membuat key baru tiap request.
    // Key statis akan menimpa otomatisasi itu dan bisa kedaluwarsa.
    // Paksa kirim dengan: --only CHECKER_API_KEY
    if (key === 'CHECKER_API_KEY' && !(opts.only && opts.only.has(key))) {
      skipped.push(`${key} (otomatis via CHECKER_KEY_URL)`); continue;
    }
    plan.push({ key, value, targets: opts.targets });
  }
  // Key yang diminta lewat --only tetapi tidak ada di file.
  if (opts.only) {
    for (const k of opts.only) if (!env.has(k)) skipped.push(`${k} (tidak ada di file)`);
  }

  console.log(`File sumber : ${resolve(opts.file)}`);
  console.log(`Target      : ${opts.targets.join(', ')}`);
  console.log(`Akan dikirim: ${plan.length} variabel`);
  if (skipped.length) console.log(`Dilewati    : ${skipped.join(', ')}`);
  console.log('');

  // Peringatan keamanan / kesalahan umum.
  const warnings = [];
  for (const p of plan) {
    if (/localhost|127\.0\.0\.1/.test(p.value) && p.targets.includes('production')) {
      warnings.push(`${p.key} berisi localhost tetapi target production — periksa lagi.`);
    }
    if (/SERVICE_ROLE/i.test(p.key) && p.key.startsWith('NEXT_PUBLIC_')) {
      warnings.push(`${p.key} memakai prefix NEXT_PUBLIC_ — service role TIDAK boleh ke browser!`);
    }
  }
  if (!env.get('SUPABASE_SERVICE_ROLE_KEY') && (!opts.only || opts.only.has('SUPABASE_SERVICE_ROLE_KEY'))) {
    warnings.push('SUPABASE_SERVICE_ROLE_KEY kosong/tidak ada — fitur server yang butuh service role akan gagal.');
  }
  for (const w of warnings) console.log(`⚠  ${w}`);
  if (warnings.length) console.log('');

  if (plan.length === 0) {
    console.log('Tidak ada variabel untuk dikirim.');
    return;
  }

  if (opts.dryRun) {
    for (const p of plan) {
      const type = p.key.startsWith('NEXT_PUBLIC_') ? 'plain' : 'encrypted';
      console.log(`[dry-run] ${p.key.padEnd(34)} ${type.padEnd(10)} ${mask(p.value)}`);
    }
    console.log('\nDry-run selesai. Tidak ada yang dikirim.');
    return;
  }

  if (!process.env.VERCEL_TOKEN || !process.env.VERCEL_PROJECT) {
    throw new Error('Set VERCEL_TOKEN dan VERCEL_PROJECT dulu (lihat bagian SETUP di atas).');
  }

  let ok = 0;
  const failed = [];
  for (const p of plan) {
    try {
      const type = await pushOne(p);
      ok++;
      console.log(`✔ ${p.key.padEnd(34)} ${type.padEnd(10)} ${mask(p.value)}`);
    } catch (err) {
      failed.push(p.key);
      console.log(`✘ ${p.key.padEnd(34)} ${err.message}`);
    }
  }

  console.log(`\nSelesai: ${ok} berhasil, ${failed.length} gagal.`);
  if (failed.length) {
    console.log(`Gagal: ${failed.join(', ')}`);
    process.exitCode = 1;
  } else {
    console.log('Catatan: redeploy project agar env baru aktif (Vercel → Deployments → Redeploy).');
  }
}

main().catch((err) => {
  console.error(`\nError: ${err.message}`);
  process.exit(1);
});
