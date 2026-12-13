import { forwardRef, useId, type InputHTMLAttributes } from 'react';

type Props = InputHTMLAttributes<HTMLInputElement> & {
  label: string;
  hint?: string;
  error?: string;
};

/** Input kaca: latar glass-strong, fokus cincin fern 2 px, label di atas. */
export const Input = forwardRef<HTMLInputElement, Props>(function Input(
  { label, hint, error, id, className = '', ...rest },
  ref,
) {
  const auto = useId();
  const inputId = id ?? auto;
  const describedBy = error ? `${inputId}-err` : hint ? `${inputId}-hint` : undefined;

  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={inputId} className="text-sm font-semibold text-ink">
        {label}
      </label>
      <input
        ref={ref}
        id={inputId}
        aria-invalid={!!error}
        aria-describedby={describedBy}
        className={`min-h-[48px] w-full rounded-input glass-strong px-4 text-[15px] text-ink outline-none transition-[border-color,box-shadow] duration-300 ease-tide placeholder:text-ink-soft/70 focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.45)] disabled:opacity-60 ${
          error ? 'border-trex-red' : ''
        } ${className}`}
        {...rest}
      />
      {error ? (
        <p id={`${inputId}-err`} className="flex items-center gap-1.5 text-sm font-medium text-danger">
          <svg viewBox="0 0 24 24" aria-hidden className="size-4 shrink-0" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round">
            <path d="M12 8v5M12 16.5v.5" />
            <circle cx="12" cy="12" r="9" />
          </svg>
          {error}
        </p>
      ) : hint ? (
        <p id={`${inputId}-hint`} className="text-sm text-ink-soft">
          {hint}
        </p>
      ) : null}
    </div>
  );
});
