import { KeyRound, ShieldCheck } from 'lucide-react';
import { SetorKhususForm } from '@/components/member/SetorKhususForm';
import { Footprints } from '@/components/brand/Icons';

const TIPS = [
  'Ambil Gmail dari stok, lalu daftarkan di Google.',
  'Setor daftar email yang sama persis dengan hasil di website.',
  'Gmail yang tidak Live dalam batas waktu kembali ke stok.',
  'Harga per email mengikuti pengaturan admin.',
];

export default function SetorKhususPage() {
  return (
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
            <KeyRound className="size-5" />
          </span>
          <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">Room Khusus</h1>
        </div>
        <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
          Ambil Gmail dari stok admin, daftarkan, lalu setor daftar yang sama. Room ini dibuka dan ditutup oleh admin.
        </p>
      </header>

      <div className="grid gap-6 lg:grid-cols-3">
        <section aria-label="Form setor Room Khusus" className="lg:col-span-2">
          <SetorKhususForm />
        </section>

        <aside aria-labelledby="ketentuan-room-khusus" className="space-y-4">
          <div className="rounded-card glass p-5">
            <h2
              id="ketentuan-room-khusus"
              className="flex items-center gap-2 font-display text-lg font-bold text-ink"
            >
              <ShieldCheck className="size-4 text-trex-forest dark:text-trex-lime" />
              Ketentuan
            </h2>
            <ul className="mt-4 space-y-3">
              {TIPS.map((t) => (
                <li key={t} className="flex gap-2.5 text-sm leading-relaxed text-ink-soft">
                  <Footprints aria-hidden className="mt-0.5 size-3.5 shrink-0 text-trex-forest/60 dark:text-trex-lime/60" />
                  <span>{t}</span>
                </li>
              ))}
            </ul>
          </div>
        </aside>
      </div>
    </div>
  );
}
