import type { ButtonHTMLAttributes, ReactNode } from 'react';

type Variant = 'primary' | 'danger' | 'outline' | 'ghost';
type Size = 'sm' | 'md';
type Props = ButtonHTMLAttributes<HTMLButtonElement> & {
  variant?: Variant;
  size?: Size;
  loading?: boolean;
  icon?: ReactNode;
};

const base =
  'inline-flex select-none items-center justify-center gap-2 rounded-btn font-display font-semibold tracking-tight transition-[background-color,border-color,box-shadow,transform,filter] duration-300 ease-tide active:scale-[0.985] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-bg disabled:pointer-events-none disabled:opacity-50';

const variants: Record<Variant, string> = {
  // Hijau pekat, sorot atas tipis, hover naik 1 px + cahaya fern.
  primary:
    'bg-trex-forest text-white shadow-sheen hover:-translate-y-px hover:bg-trex-deep hover:shadow-[0_18px_36px_-18px_rgba(212,160,23,0.8)]',
  // Bahaya: kaca merah samar, teks merah tua yang lolos kontras.
  danger: 'glass-tint-red text-danger hover:-translate-y-px',
  // Sekunder: kaca dengan tepi, teks ink.
  outline: 'glass text-ink hover:-translate-y-px hover:border-trex-fern/50',
  ghost: 'text-trex-forest hover:bg-trex-forest/10 dark:text-trex-lime',
};

const sizes: Record<Size, string> = {
  sm: 'min-h-[44px] px-4 text-sm',
  md: 'min-h-[48px] px-5 text-[15px]',
};

export function Button({
  variant = 'primary',
  size = 'md',
  loading = false,
  icon,
  className = '',
  children,
  disabled,
  type = 'button',
  ...rest
}: Props) {
  return (
    <button
      type={type}
      disabled={disabled || loading}
      aria-busy={loading || undefined}
      className={`${base} ${variants[variant]} ${sizes[size]} ${className}`}
      {...rest}
    >
      {loading ? (
        <span aria-hidden className="size-4 animate-spin rounded-full border-2 border-current border-r-transparent" />
      ) : icon ? (
        <span aria-hidden className="inline-flex">
          {icon}
        </span>
      ) : null}
      <span>{children}</span>
    </button>
  );
}
