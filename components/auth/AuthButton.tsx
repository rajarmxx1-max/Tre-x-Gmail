'use client';

import type { ButtonHTMLAttributes, ReactNode } from 'react';

type Props = ButtonHTMLAttributes<HTMLButtonElement> & {
  loading?: boolean;
  loadingText?: string;
  icon?: ReactNode;
};

const base =
  'inline-flex min-h-[48px] w-full select-none items-center justify-center gap-2 rounded-btn px-5 font-display text-[15px] font-semibold tracking-tight transition-[background-color,transform,border-color] duration-300 ease-tide active:scale-[0.99] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-transparent disabled:pointer-events-none disabled:opacity-60';

/** Tombol utama auth. Saat loading: disabled + spinner + teks proses. */
export function AuthButton({ loading = false, loadingText = 'Memproses...', icon, children, className = '', ...rest }: Props) {
  return (
    <button
      aria-busy={loading || undefined}
      disabled={rest.disabled || loading}
      className={`${base} bg-trex-forest text-trex-paper hover:bg-trex-deep ${className}`}
      {...rest}
    >
      {loading ? (
        <span aria-hidden className="size-4 animate-spin rounded-full border-2 border-current border-r-transparent" />
      ) : (
        icon
      )}
      <span>{loading ? loadingText : children}</span>
    </button>
  );
}
