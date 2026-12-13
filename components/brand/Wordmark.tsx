import Image from 'next/image';

/** Logo + nama. Gambar asli dari `public/brand/tre-x-192.png` (karakter, bukan footprint). */
export function Wordmark({ className = '', mark = false }: { className?: string; mark?: boolean }) {
  return (
    <span className={`inline-flex items-center gap-2 font-display font-bold tracking-tight ${className}`}>
      <Image
        src="/brand/tre-x-192.png"
        alt=""
        aria-hidden
        width={40}
        height={40}
        className="size-9 shrink-0 rounded-[10px] object-cover ring-1 ring-trex-forest/25"
      />
      {!mark && (
        <span>
          Tre-<span className="text-trex-red-ink dark:text-trex-red">x</span> Gmail
        </span>
      )}
    </span>
  );
}
