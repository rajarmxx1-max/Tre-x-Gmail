// Jejak kaki T-Rex: SVG buatan sendiri.
export function Footprint({ rotate = 0, className = '' }: { rotate?: number; className?: string }) {
  return (
    <svg viewBox="0 0 60 65" aria-hidden className={className} fill="currentColor">
      <g transform={`rotate(${rotate} 30 40)`}>
        <ellipse cx="30" cy="48" rx="13" ry="17" />
        <ellipse cx="13" cy="21" rx="4.2" ry="7" />
        <ellipse cx="30" cy="12" rx="4.6" ry="8" />
        <ellipse cx="47" cy="21" rx="4.2" ry="7" />
      </g>
    </svg>
  );
}
