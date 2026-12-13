'use client';

import { Check, Minus } from 'lucide-react';

type Rule = { label: string; passed: boolean };

const FILL = ['bg-trex-red', 'bg-trex-red', 'bg-trex-amber', 'bg-trex-fern', 'bg-trex-forest'];
const LABEL = ['Lemah', 'Lemah', 'Cukup', 'Kuat', 'Sangat kuat'];

function rulesOf(value: string): Rule[] {
  return [
    { label: 'Minimal 8 karakter', passed: value.length >= 8 },
    { label: 'Ada huruf besar dan kecil', passed: /[a-z]/.test(value) && /[A-Z]/.test(value) },
    { label: 'Ada angka', passed: /\d/.test(value) },
    { label: 'Ada simbol, misalnya ! ? @', passed: /[^A-Za-z0-9]/.test(value) },
  ];
}

/**
 * Meter kekuatan password untuk halaman daftar.
 * Skor dari jumlah aturan yang lolos; batang memakai transform scaleX agar animasinya murah.
 */
export function PasswordStrength({ value }: { value: string }) {
  const rules = rulesOf(value);
  const score = rules.filter((rule) => rule.passed).length;
  const fill = FILL[score];

  return (
    <div className="mt-1.5 rounded-input border border-line/45 bg-surface/45 p-3">
      <div className="flex items-center justify-between gap-3">
        <span className="text-xs font-semibold text-ink">Kekuatan password</span>
        <span className="text-xs font-medium text-ink-soft">{LABEL[score]}</span>
      </div>

      <div className="mt-2 flex gap-1" aria-hidden>
        {[0, 1, 2, 3].map((index) => (
          <span key={index} className="h-1.5 flex-1 overflow-hidden rounded-full bg-line/35">
            <span
              className={`block h-full w-full origin-left rounded-full transition-transform duration-500 ease-tide ${fill} ${
                index < score ? 'scale-x-100' : 'scale-x-0'
              }`}
            />
          </span>
        ))}
      </div>

      <ul className="mt-2.5 grid gap-1 sm:grid-cols-2">
        {rules.map((rule) => (
          <li key={rule.label} className="flex items-center gap-1.5 text-xs text-ink-soft">
            {rule.passed ? (
              <Check aria-hidden className="size-3.5 shrink-0 text-trex-forest dark:text-trex-lime" />
            ) : (
              <Minus aria-hidden className="size-3.5 shrink-0 text-ink-soft" />
            )}
            <span>{rule.label}</span>
          </li>
        ))}
      </ul>

      <p className="sr-only" aria-live="polite">
        Kekuatan password: {LABEL[score]}
      </p>
    </div>
  );
}
