import type { CSSProperties } from 'react';

/**
 * Dunia T-Rex statis: gambar cadangan saat WebGL tidak tersedia, saat
 * prefers-reduced-motion aktif, dan skeleton isi sebelum canvas siap.
 * Hanya memakai palet T-Rex; tidak ada dependensi three di sini.
 */

type FrondProps = {
  x: number;
  y: number;
  angle: number;
  scale: number;
  color: string;
  opacity: number;
  width?: number;
};

/** Satu daun pakis: batang melengkung dengan anak daun di kedua sisi. */
function Frond({ x, y, angle, scale, color, opacity, width = 4 }: FrondProps) {
  const leaflets = Array.from({ length: 7 }, (_, i) => {
    const t = (i + 1) / 8;
    return {
      px: 78 * t,
      py: -152 * t + 46 * t * t,
      size: 27 * (1 - t * 0.55),
    };
  });

  return (
    <g
      transform={`translate(${x} ${y}) rotate(${angle}) scale(${scale})`}
      fill="none"
      stroke={color}
      strokeWidth={width}
      strokeLinecap="round"
      opacity={opacity}
    >
      <path d="M0 0 C 16 -58 40 -104 78 -152" />
      {leaflets.map((leaflet, i) => (
        <g key={i}>
          <path d={`M${leaflet.px} ${leaflet.py} l ${-leaflet.size} ${-leaflet.size * 0.55}`} />
          <path d={`M${leaflet.px} ${leaflet.py} l ${leaflet.size} ${-leaflet.size * 0.5}`} />
        </g>
      ))}
    </g>
  );
}

const FOOTPRINT_TRAIL = [
  { x: 118, y: 566, rotate: -14, scale: 1.05, opacity: 0.34 },
  { x: 176, y: 512, rotate: -10, scale: 0.88, opacity: 0.28 },
  { x: 228, y: 464, rotate: -6, scale: 0.72, opacity: 0.22 },
  { x: 272, y: 424, rotate: -2, scale: 0.58, opacity: 0.17 },
  { x: 308, y: 392, rotate: 2, scale: 0.46, opacity: 0.13 },
];

export function TrexWorldStatic({ className = '', style }: { className?: string; style?: CSSProperties }) {
  return (
    <svg
      aria-hidden
      focusable="false"
      viewBox="0 0 640 640"
      preserveAspectRatio="xMidYMid slice"
      className={`block h-full w-full ${className}`}
      style={style}
    >
      <defs>
        <linearGradient id="trex-world-sky" x1="0" y1="0" x2="0.65" y2="1">
          <stop offset="0%" stopColor="#2B1F06" />
          <stop offset="52%" stopColor="#6E4C00" />
          <stop offset="100%" stopColor="#9A6C00" />
        </linearGradient>
        <radialGradient id="trex-world-sun" cx="50%" cy="50%" r="50%">
          <stop offset="0%" stopColor="#E0A526" stopOpacity="0.5" />
          <stop offset="55%" stopColor="#E0A526" stopOpacity="0.18" />
          <stop offset="100%" stopColor="#E0A526" stopOpacity="0" />
        </radialGradient>
        <g id="trex-world-foot">
          <ellipse cx="0" cy="10" rx="25" ry="20" />
          <ellipse cx="-21" cy="-21" rx="8.5" ry="17" transform="rotate(-30 -21 -21)" />
          <ellipse cx="0" cy="-29" rx="8.5" ry="18" />
          <ellipse cx="21" cy="-21" rx="8.5" ry="17" transform="rotate(30 21 -21)" />
        </g>
      </defs>

      <rect width="640" height="640" fill="url(#trex-world-sky)" />
      <circle cx="438" cy="196" r="196" fill="url(#trex-world-sun)" />
      <circle cx="438" cy="196" r="54" fill="#E0A526" opacity="0.16" />

      {/* Lapisan kabut belakang. */}
      <path
        d="M0 336 C 92 300 152 326 216 296 C 288 262 342 308 422 288 C 502 268 566 296 640 264 L640 420 L0 420 Z"
        fill="#6E4C00"
        opacity="0.8"
      />
      <path
        d="M0 388 C 96 352 168 380 242 352 C 320 322 386 368 470 344 C 546 322 596 348 640 334 L640 470 L0 470 Z"
        fill="#2B1F06"
        opacity="0.72"
      />

      {/* Pakis jauh. */}
      <g>
        <Frond x={44} y={470} angle={-16} scale={1.22} color="#D4A017" opacity={0.3} width={3} />
        <Frond x={-16} y={452} angle={-36} scale={0.92} color="#D4A017" opacity={0.22} width={3} />
        <Frond x={604} y={438} angle={12} scale={1.05} color="#D4A017" opacity={0.24} width={3} />
        <Frond x={640} y={474} angle={30} scale={1.3} color="#F5D76E" opacity={0.14} width={3} />
      </g>

      {/* Rusuk fosil: tulang punggung dan lengkung iga. */}
      <g transform="translate(392 350) rotate(-9)" stroke="#F4EFE0" fill="none" strokeLinecap="round">
        <path d="M0 -132 C 16 -136 30 -128 32 -112 L38 126" strokeWidth="11" opacity="0.72" />
        {Array.from({ length: 6 }, (_, i) => (
          <path
            key={i}
            d={`M33 ${-92 + i * 38} C 98 ${-104 + i * 38} 140 ${-74 + i * 38} 128 ${-28 + i * 38}`}
            strokeWidth="7"
            opacity={0.56 - i * 0.06}
          />
        ))}
        {Array.from({ length: 4 }, (_, i) => (
          <path
            key={`b-${i}`}
            d={`M34 ${-70 + i * 38} C -22 ${-82 + i * 38} -58 ${-58 + i * 38} -50 ${-18 + i * 38}`}
            strokeWidth="5"
            opacity={0.2 - i * 0.03}
          />
        ))}
      </g>

      {/* Jejak kaki menuju kabut. */}
      <g fill="#F5D76E">
        {FOOTPRINT_TRAIL.map((step, i) => (
          <use
            key={i}
            href="#trex-world-foot"
            transform={`translate(${step.x} ${step.y}) rotate(${step.rotate}) scale(${step.scale})`}
            opacity={step.opacity}
          />
        ))}
      </g>

      {/* Pakis depan sebagai bingkai. */}
      <g>
        <Frond x={12} y={648} angle={-8} scale={2.1} color="#2B1F06" opacity={0.9} width={5} />
        <Frond x={104} y={664} angle={-24} scale={1.5} color="#6E4C00" opacity={0.75} width={5} />
        <Frond x={636} y={660} angle={18} scale={2} color="#2B1F06" opacity={0.88} width={5} />
        <Frond x={556} y={672} angle={38} scale={1.4} color="#6E4C00" opacity={0.7} width={5} />
      </g>

      {/* Debu amber tipis. */}
      <g fill="#E0A526" opacity="0.35">
        <circle cx="150" cy="214" r="2.4" />
        <circle cx="214" cy="286" r="1.6" />
        <circle cx="312" cy="182" r="2" />
        <circle cx="356" cy="252" r="1.4" />
        <circle cx="520" cy="320" r="2.2" />
        <circle cx="470" cy="128" r="1.5" />
      </g>
    </svg>
  );
}
