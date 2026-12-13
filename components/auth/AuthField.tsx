'use client';

import { useId, useState, type InputHTMLAttributes, type ReactNode } from 'react';
import { AlertCircle, Eye, EyeOff } from 'lucide-react';

type Props = Omit<InputHTMLAttributes<HTMLInputElement>, 'id'> & {
  label: string;
  hint?: string;
  error?: string;
  icon?: ReactNode;
  /** Field password: tampilkan tombol mata untuk melihat isi. */
  revealable?: boolean;
};

const baseField =
  'min-h-[48px] w-full rounded-input border bg-surface/70 text-[15px] text-ink outline-none transition-[border-color,background-color] duration-300 ease-tide placeholder:text-ink-soft/80 focus-visible:border-trex-fern focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-transparent disabled:opacity-60';

/**
 * Satu field auth: label terlihat, ikon kiri, error inline per field.
 * aria-invalid + aria-describedby dipasang di sini supaya semua form konsisten.
 */
export function AuthField({
  label,
  hint,
  error,
  icon,
  revealable = false,
  className = '',
  type = 'text',
  ...rest
}: Props) {
  const autoId = useId();
  const inputId = `f-${autoId}`;
  const descId = `${inputId}-desc`;
  const [revealed, setRevealed] = useState(false);

  const inputType = revealable ? (revealed ? 'text' : 'password') : type;
  const padding = `${icon ? 'pl-11' : 'pl-4'} ${revealable ? 'pr-12' : 'pr-4'}`;

  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={inputId} className="text-sm font-semibold text-ink">
        {label}
      </label>

      <div className="relative">
        {icon ? (
          <span
            aria-hidden
            className="pointer-events-none absolute left-3.5 top-1/2 -translate-y-1/2 text-ink-soft"
          >
            {icon}
          </span>
        ) : null}

        <input
          id={inputId}
          type={inputType}
          aria-invalid={error ? true : undefined}
          aria-describedby={error || hint ? descId : undefined}
          className={`${baseField} ${padding} ${
            error ? 'border-trex-red/70 focus-visible:border-trex-red' : 'border-line/60'
          } ${className}`}
          {...rest}
        />

        {revealable ? (
          <button
            type="button"
            onClick={() => setRevealed((value) => !value)}
            aria-label={revealed ? 'Sembunyikan password' : 'Tampilkan password'}
            aria-pressed={revealed}
            className="absolute right-1 top-1/2 grid size-11 -translate-y-1/2 place-items-center rounded-input text-ink-soft transition-colors duration-200 ease-tide hover:text-ink focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
          >
            {revealed ? <EyeOff aria-hidden className="size-5" /> : <Eye aria-hidden className="size-5" />}
          </button>
        ) : null}
      </div>

      {error ? (
        <p id={descId} className="flex items-start gap-1.5 text-sm font-medium leading-snug text-danger">
          <AlertCircle aria-hidden className="mt-0.5 size-4 shrink-0" />
          <span>{error}</span>
        </p>
      ) : hint ? (
        <p id={descId} className="text-sm leading-snug text-ink-soft">
          {hint}
        </p>
      ) : null}
    </div>
  );
}
