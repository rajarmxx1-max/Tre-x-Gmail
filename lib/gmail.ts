// Normalisasi sama dengan normalize_gmail() di SQL: titik dan +alias dihapus untuk gmail/googlemail.
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function normalizeGmail(raw: string): string {
  const l = raw.trim().toLowerCase();
  const at = l.lastIndexOf('@');
  if (at < 0) return l;
  let loc = l.slice(0, at);
  const dom = l.slice(at);
  if (dom === '@gmail.com' || dom === '@googlemail.com') {
    loc = loc.split('+')[0].replace(/\./g, '');
  }
  return loc + dom;
}

/** Pisahkan teks bebas (baris, koma, spasi) menjadi email valid, format salah, dan duplikat di dalam input. */
export function parseEmailList(text: string) {
  const tokens = text
    .split(/[\s,;]+/)
    .map((t) => t.trim())
    .filter(Boolean);
  const seen = new Set<string>();
  const emails: string[] = [];
  const invalid: string[] = [];
  let inputDup = 0;
  for (const t of tokens) {
    if (!EMAIL_RE.test(t)) {
      invalid.push(t);
      continue;
    }
    const key = normalizeGmail(t);
    if (seen.has(key)) {
      inputDup++;
      continue;
    }
    seen.add(key);
    emails.push(t.toLowerCase());
  }
  return { emails, invalid, inputDup, total: tokens.length };
}
