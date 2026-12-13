// Port dari algoritma fingerprint sistem lama (assets/app.js), agar ban perangkat
// yang sudah tersimpan di banned_devices tetap berlaku di Tre-x Gmail.
const SEED_KEY = 'cg_device_seed_v2';

export type DeviceInfo = { fp: string; ua: string; label: string };

function getSeed(): string {
  try {
    let seed = localStorage.getItem(SEED_KEY) || '';
    if (!seed || seed.length < 12) {
      seed = (Date.now().toString(36) + Math.random().toString(36).slice(2) + Math.random().toString(36).slice(2)).slice(0, 24);
      localStorage.setItem(SEED_KEY, seed);
    }
    return seed;
  } catch {
    return 'ns';
  }
}

function labelFor(ua: string): string {
  let label = 'Perangkat tidak dikenal';
  if (/iPhone|iPad|iPod/i.test(ua)) label = 'iOS';
  else if (/Android/i.test(ua)) label = 'Android';
  else if (/Windows/i.test(ua)) label = 'Windows';
  else if (/Mac OS|Macintosh/i.test(ua)) label = 'macOS';
  else if (/Linux/i.test(ua)) label = 'Linux';
  if (/Mobile|Android.*Mobile|iPhone/i.test(ua)) label += ' · Mobile';
  else if (/Tablet|iPad/i.test(ua)) label += ' · Tablet';
  else label += ' · Desktop';
  return label;
}

export function getDeviceInfo(): DeviceInfo {
  if (typeof window === 'undefined') return { fp: '', ua: '', label: '' };
  const ua = navigator.userAgent || '';
  const platform = navigator.platform || '';
  const lang = navigator.language || '';
  const scr = `${screen.width}x${screen.height}x${screen.colorDepth || 0}`;
  let tz = '';
  try {
    tz = Intl.DateTimeFormat().resolvedOptions().timeZone || '';
  } catch {
    tz = '';
  }
  const raw = ua || `unknown|${platform}`;
  const material = [raw.slice(0, 220), platform, scr, tz, lang, getSeed()].join('|');
  let fp: string;
  try {
    let h = 5381;
    for (let i = 0; i < material.length; i++) h = ((h << 5) + h) ^ material.charCodeAt(i);
    const hex = (h >>> 0).toString(16).padStart(8, '0');
    fp = (btoa(unescape(encodeURIComponent(material.slice(0, 120)))).replace(/[^a-zA-Z0-9]/g, '') + hex).slice(0, 64);
  } catch {
    fp = `${material.length}_${labelFor(raw).replace(/\s+/g, '_').slice(0, 40)}`;
  }
  return { fp, ua: raw.slice(0, 280), label: labelFor(raw) };
}
