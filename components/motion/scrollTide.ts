/**
 * Sinyal scroll bersama untuk scene 3D dan lapisan parallax.
 *
 * Satu loop requestAnimationFrame, satu listener scroll passive, nilai
 * dihaluskan (damping eksponensial) supaya gerak tidak mengikuti angka mentah.
 * Pembaca menerima nilai lewat callback, bukan state React, jadi scroll tidak
 * memicu render ulang dan tidak menyentuh layout.
 */

export type TideListener = (value: number) => void;

type Track = {
  el: HTMLElement | null;
  target: number;
  value: number;
  listeners: Set<TideListener>;
};

const PAGE_KEY: object = Object.freeze({ track: 'trex-scroll-tide-page' });
const tracks = new Map<object, Track>();

let frameId = 0;
let lastTime = 0;
let dirty = true;
let listening = false;

const clamp01 = (n: number) => (n < 0 ? 0 : n > 1 ? 1 : n);

function prefersReducedMotion(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false;
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}

function readPage(): number {
  if (typeof window === 'undefined') return 0;
  const doc = document.documentElement;
  const max = doc.scrollHeight - window.innerHeight;
  return max > 0 ? clamp01(window.scrollY / max) : 0;
}

function readElement(el: HTMLElement): number {
  if (typeof window === 'undefined') return 0;
  const rect = el.getBoundingClientRect();
  const viewport = window.innerHeight;
  const span = rect.height - viewport;
  // Bagian pendek: progres diukur saat elemen melintasi viewport.
  if (span <= 0) return clamp01((viewport - rect.top) / Math.max(1, viewport + rect.height));
  return clamp01(-rect.top / span);
}

function readTrack(track: Track): number {
  return track.el ? readElement(track.el) : readPage();
}

function schedule() {
  if (frameId || typeof window === 'undefined') return;
  frameId = window.requestAnimationFrame(tick);
}

function tick(now: number) {
  frameId = 0;
  const dt = lastTime ? Math.min(0.064, (now - lastTime) / 1000) : 1 / 60;
  lastTime = now;

  if (dirty) {
    tracks.forEach((track) => {
      track.target = readTrack(track);
    });
    dirty = false;
  }

  const settle = prefersReducedMotion();
  // Setara ease-tide: cepat di awal, tidak pernah melewati target.
  const factor = 1 - Math.exp(-dt * 7.5);
  let moving = false;

  tracks.forEach((track) => {
    const previous = track.value;
    track.value = settle ? track.target : previous + (track.target - previous) * factor;
    if (Math.abs(track.target - track.value) < 0.0004) track.value = track.target;
    if (track.value !== previous) {
      moving = true;
      track.listeners.forEach((listener) => listener(track.value));
    }
  });

  if (moving) schedule();
}

function markDirty() {
  dirty = true;
  schedule();
}

function onVisibility() {
  if (!document.hidden) markDirty();
}

function bind() {
  if (listening || typeof window === 'undefined') return;
  listening = true;
  window.addEventListener('scroll', markDirty, { passive: true });
  window.addEventListener('resize', markDirty, { passive: true });
  window.addEventListener('orientationchange', markDirty, { passive: true });
  document.addEventListener('visibilitychange', onVisibility);
}

function unbind() {
  if (!listening || typeof window === 'undefined') return;
  listening = false;
  window.removeEventListener('scroll', markDirty);
  window.removeEventListener('resize', markDirty);
  window.removeEventListener('orientationchange', markDirty);
  document.removeEventListener('visibilitychange', onVisibility);
}

function subscribeTrack(key: object, el: HTMLElement | null, listener: TideListener): () => void {
  if (typeof window === 'undefined') return () => {};

  let track = tracks.get(key);
  if (!track) {
    const initial = el ? readElement(el) : readPage();
    track = { el, target: initial, value: initial, listeners: new Set() };
    tracks.set(key, track);
  }

  track.listeners.add(listener);
  bind();
  listener(track.value);
  markDirty();

  return () => {
    const current = tracks.get(key);
    if (!current) return;
    current.listeners.delete(listener);
    if (current.listeners.size > 0) return;
    tracks.delete(key);
    if (tracks.size > 0) return;
    unbind();
    if (frameId && typeof window !== 'undefined') {
      window.cancelAnimationFrame(frameId);
      frameId = 0;
    }
  };
}

/** Progres scroll seluruh halaman, 0 sampai 1, sudah dihaluskan. */
export function subscribeScrollTide(listener: TideListener): () => void {
  return subscribeTrack(PAGE_KEY, null, listener);
}

/** Progres scroll satu elemen: 0 saat tepi atas menyentuh atas viewport, 1 saat selesai. */
export function subscribeElementTide(el: HTMLElement, listener: TideListener): () => void {
  return subscribeTrack(el, el, listener);
}
