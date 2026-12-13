/** Skeleton kaca dengan kilau bergerak; diam bila pengguna meminta gerak dikurangi. */
export function Skeleton({ className = '' }: { className?: string }) {
  return (
    <div aria-hidden className={`relative overflow-hidden rounded-[12px] glass ${className}`}>
      <span className="absolute inset-y-0 -left-1/3 w-1/3 animate-shimmer bg-gradient-to-r from-transparent via-white/40 to-transparent dark:via-white/10" />
    </div>
  );
}
