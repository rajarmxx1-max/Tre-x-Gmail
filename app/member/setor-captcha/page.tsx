'use client';

import { ScanLine, ShieldCheck } from 'lucide-react';
import { SetorCaptchaForm } from '@/components/member/SetorCaptchaForm';
import { MemberGuard } from '@/components/guards/MemberGuard';
import { MemberShell } from '@/components/member/MemberShell';
import { Footprints } from '@/components/brand/Icons';

const TIPS = [
  'Pilih room Captcha yang sedang dibuka admin.',
  'Masukkan email satu per baris atau dipisah koma.',
  'Format salah dan duplikat di dalam daftar ditandai sebelum dikirim.',
  'Harga per email mengikuti pengaturan admin.',
];

export default function SetorCaptchaPage() {
  return (
    <MemberGuard>
      <MemberShell>
        <div className="space-y-6">
          <header className="rounded-card glass-tint-green p-6 md:p-8">
            <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.2em] text-ink-soft">
              <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
              Setoran
            </p>
            <div className="mt-3 flex items-center gap-3">
              <span
                aria-hidden
                className="grid size-11 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
              >
                <ScanLine className="size-5" />
              </span>
              <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">Room Captcha</h1>
            </div>
            <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
              Kirim daftar email untuk Room Captcha. Room dan harga diatur admin, dan status room selalu ditampilkan
              sebelum kamu mengirim.
            </p>
          </header>

          <div className="grid gap-6 lg:grid-cols-3">
            <section aria-label="Form setor Room Captcha" className="lg:col-span-2">
              <SetorCaptchaForm />
            </section>

            <aside aria-labelledby="ketentuan-room-captcha" className="space-y-4">
              <div className="rounded-card glass p-5">
                <h2
                  id="ketentuan-room-captcha"
                  className="flex items-center gap-2 font-display text-lg font-bold text-ink"
                >
                  <ShieldCheck aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
                  Ketentuan
                </h2>
                <ul className="mt-4 space-y-3">
                  {TIPS.map((t) => (
                    <li key={t} className="flex gap-2.5 text-sm leading-relaxed text-ink-soft">
                      <Footprints
                        aria-hidden
                        className="mt-0.5 size-3.5 shrink-0 text-trex-forest/60 dark:text-trex-lime/60"
                      />
                      <span>{t}</span>
                    </li>
                  ))}
                </ul>
              </div>
            </aside>
          </div>
        </div>
      </MemberShell>
    </MemberGuard>
  );
}
