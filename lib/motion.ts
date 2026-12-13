import type { Transition, Variants } from 'framer-motion';

/**
 * Motion tokens: referensi gaya cinematic scrolltide.co
 * (smooth ease, stagger, soft depth, reduced-motion safe)
 */
export const easeOut: [number, number, number, number] = [0.16, 1, 0.3, 1];
export const easeInOut: [number, number, number, number] = [0.65, 0, 0.35, 1];
export const easeTide: [number, number, number, number] = [0.22, 1, 0.36, 1];

export const durations = {
  micro: 0.18,
  fast: 0.32,
  base: 0.5,
  slow: 0.8,
  cinematic: 1.1,
} as const;

export const spring: Transition = {
  type: 'spring',
  stiffness: 380,
  damping: 32,
  mass: 0.85,
};

export const springSoft: Transition = {
  type: 'spring',
  stiffness: 260,
  damping: 28,
  mass: 1,
};

/** Fade + naik: section / card */
export const fadeUp: Variants = {
  hidden: { opacity: 0, y: 22 },
  show: {
    opacity: 1,
    y: 0,
    transition: { duration: durations.base, ease: easeTide },
  },
};

export const fadeOnly: Variants = {
  hidden: { opacity: 0 },
  show: { opacity: 1, transition: { duration: durations.micro } },
};

/** Scale soft: modal / panel masuk */
export const scaleIn: Variants = {
  hidden: { opacity: 0, scale: 0.96, y: 12 },
  show: {
    opacity: 1,
    scale: 1,
    y: 0,
    transition: { duration: durations.base, ease: easeTide },
  },
};

/** Stagger container untuk grid / list / tabs */
export const staggerContainer: Variants = {
  hidden: { opacity: 0 },
  show: {
    opacity: 1,
    transition: {
      staggerChildren: 0.06,
      delayChildren: 0.04,
    },
  },
};

export const staggerItem: Variants = {
  hidden: { opacity: 0, y: 16 },
  show: {
    opacity: 1,
    y: 0,
    transition: { duration: durations.base, ease: easeTide },
  },
};

/** Transisi halaman (template.tsx) */
export const pageVariants: Variants = {
  initial: { opacity: 0, y: 14, filter: 'blur(4px)' },
  enter: {
    opacity: 1,
    y: 0,
    filter: 'blur(0px)',
    transition: { duration: durations.slow, ease: easeTide },
  },
  exit: {
    opacity: 0,
    y: -8,
    transition: { duration: durations.fast, ease: easeInOut },
  },
};

/** Auth panel: slide dari kanan + depth */
export const authPanel: Variants = {
  hidden: { opacity: 0, x: 28, filter: 'blur(6px)' },
  show: {
    opacity: 1,
    x: 0,
    filter: 'blur(0px)',
    transition: { duration: durations.slow, ease: easeTide },
  },
};

export const authAside: Variants = {
  hidden: { opacity: 0, x: -24 },
  show: {
    opacity: 1,
    x: 0,
    transition: { duration: durations.slow, ease: easeTide, delay: 0.08 },
  },
};

/** Dashboard shell content */
export const dashboardIn: Variants = {
  hidden: { opacity: 0, y: 18 },
  show: {
    opacity: 1,
    y: 0,
    transition: { duration: durations.base, ease: easeTide },
  },
};
