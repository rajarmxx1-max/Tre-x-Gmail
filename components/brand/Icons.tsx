import { useId, type SVGProps } from 'react';

/**
 * Ikon garis buatan sendiri (bukan emoji, bukan set ikon pihak ketiga).
 * Ukuran mengikuti teks; warna mengikuti `currentColor`.
 */
type IconProps = SVGProps<SVGSVGElement>;

function Svg({ children, ...props }: IconProps & { children: React.ReactNode }) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.7}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden
      focusable="false"
      {...props}
    >
      {children}
    </svg>
  );
}

export function ArrowRight(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M4 12h15M13 6l6 6-6 6" />
    </Svg>
  );
}

export function ArrowDown(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M12 4v15M6 13l6 6 6-6" />
    </Svg>
  );
}

/** Jejak kaki tiga jari: motif T-Rex. */
export function Footprints(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M9 20c-2.2 0-3.6-1.4-3.6-3.4 0-1.9 1.4-3.3 3.6-3.3s3.6 1.4 3.6 3.3C12.6 18.6 11.2 20 9 20z" />
      <path d="M5.6 12.6 4.2 7.4M9 12V6M12.4 12.6l1.4-5.2" />
      <path d="M18 10.5c-1.4 0-2.3-.9-2.3-2.1S16.6 6.3 18 6.3s2.3.9 2.3 2.1S19.4 10.5 18 10.5z" />
    </Svg>
  );
}

export function ShieldCheck(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M12 3l7 3v5.5c0 4.3-2.9 7.7-7 9.5-4.1-1.8-7-5.2-7-9.5V6z" />
      <path d="M8.8 12l2.2 2.2 4.2-4.4" />
    </Svg>
  );
}

export function Wallet(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M3.5 8.5A2.5 2.5 0 0 1 6 6h11.5A2.5 2.5 0 0 1 20 8.5v8A2.5 2.5 0 0 1 17.5 19H6a2.5 2.5 0 0 1-2.5-2.5z" />
      <path d="M3.5 9.5h17M16 14h2" />
    </Svg>
  );
}

export function KeyRound(props: IconProps) {
  return (
    <Svg {...props}>
      <circle cx="8" cy="12" r="3.4" />
      <path d="M11.4 12H21M17.5 12v3M20 12v2.2" />
    </Svg>
  );
}

export function Mail(props: IconProps) {
  return (
    <Svg {...props}>
      <rect x="3" y="5.5" width="18" height="13" rx="2.5" />
      <path d="M3.6 7l7.3 5.4a2 2 0 0 0 2.2 0L20.4 7" />
    </Svg>
  );
}

export function Users(props: IconProps) {
  return (
    <Svg {...props}>
      <circle cx="9" cy="8" r="3.4" />
      <path d="M2.8 19.5a6.2 6.2 0 0 1 12.4 0M16 5.2a3.4 3.4 0 0 1 0 6.6M18 14.2a5.6 5.6 0 0 1 3.2 5" />
    </Svg>
  );
}

export function Trophy(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M8 4h8v4.5a4 4 0 0 1-8 0z" />
      <path d="M8 5.5H5.2v1.6A3.2 3.2 0 0 0 8.4 10.3M16 5.5h2.8v1.6a3.2 3.2 0 0 1-3.2 3.2" />
      <path d="M12 12.5V16M9 20h6M10 16h4l.6 4h-5.2z" />
    </Svg>
  );
}

export function MessageSquare(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M4 5.5h16v11H9.5L5 20v-3.5H4z" />
      <path d="M8.5 10h7M8.5 13h4.5" />
    </Svg>
  );
}

export function Layers(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M12 3.5 21 8l-9 4.5L3 8z" />
      <path d="M3 12l9 4.5 9-4.5M3 16l9 4.5 9-4.5" />
    </Svg>
  );
}

export function Clock(props: IconProps) {
  return (
    <Svg {...props}>
      <circle cx="12" cy="12" r="8.4" />
      <path d="M12 7.4V12l3 2" />
    </Svg>
  );
}

export function Check(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M5 12.5l4.4 4.4L19 7" />
    </Svg>
  );
}

export function Close(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M6 6l12 12M18 6L6 18" />
    </Svg>
  );
}

export function Lock(props: IconProps) {
  return (
    <Svg {...props}>
      <rect x="5" y="10.5" width="14" height="9.5" rx="2.2" />
      <path d="M8.2 10.5V8a3.8 3.8 0 0 1 7.6 0v2.5M12 14v2.6" />
    </Svg>
  );
}

export function Sparkle(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M12 3.5l1.9 5.1 5.1 1.9-5.1 1.9L12 17.5l-1.9-5.1L5 10.5l5.1-1.9z" />
      <path d="M18.5 16.5l.7 1.8 1.8.7-1.8.7-.7 1.8-.7-1.8-1.8-.7 1.8-.7z" />
    </Svg>
  );
}

/** Garis gigi/taring: pembatas bagian landing. */
export function ToothEdge({ className = '', flip = false }: { className?: string; flip?: boolean }) {
  const pid = `trex-teeth-${useId().replace(/:/g, '')}`;
  return (
    <svg viewBox="0 0 1200 22" preserveAspectRatio="none" aria-hidden className={`${flip ? 'rotate-180' : ''} ${className}`}>
      <pattern id={pid} width="26" height="22" patternUnits="userSpaceOnUse">
        <path d="M0 0h26L13 22z" fill="currentColor" />
      </pattern>
      <rect width="1200" height="22" fill={`url(#${pid})`} />
    </svg>
  );
}

/** Goresan cakar untuk sudut kartu. Dekoratif saja. */
export function ClawMark({ className = '' }: { className?: string }) {
  return (
    <svg viewBox="0 0 64 64" aria-hidden className={className}>
      <g fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round">
        <path d="M8 56C18 44 25 30 30 12" />
        <path d="M22 58C32 46 39 32 44 14" />
        <path d="M38 58C47 47 53 35 57 20" />
      </g>
    </svg>
  );
}
