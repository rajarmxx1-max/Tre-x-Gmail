import type { Metadata } from 'next';
import Link from 'next/link';
import { Reveal } from '@/components/motion/Reveal';
import { Stagger, StaggerItem } from '@/components/motion/Stagger';
import { LineReveal } from '@/components/landing/LineReveal';
import { ArrowRight, Footprints, ToothEdge } from '@/components/brand/Icons';

export const metadata: Metadata = { title: 'Aturan main' };

const SECTIONS = [
  {
    id: 'setoran',
    title: 'Setoran Captcha dan Room Khusus',
    items: [
      'Hanya menerima alamat @gmail.com yang valid. Satu baris hanya boleh berisi 1 alamat Gmail.',
      'Spasi di awal maupun akhir dihapus otomatis. Huruf besar dan kecil dianggap sama (case insensitive).',
      'Satu Gmail hanya bisa disetor sekali di seluruh Tre-x. Titik (dot-trick) dan plus-alias dianggap sama, jadi variasi yang sama tetap dihitung duplikat dan otomatis ditolak.',
      'Jika Rules Suffix aktif, Gmail wajib memakai suffix yang ditentukan admin. Jika Rules Angka aktif, Gmail wajib diakhiri angka sesuai ketentuan admin.',
      'Setoran yang tidak sesuai format atau sudah pernah disetor akan ditolak. Alasan penolakan terlihat di Riwayat.',
      'Email dan password yang kamu kirim harus sesuai dengan akun yang disetor. Gunakan password wajib yang tertera di halaman Setor jika ada.',
    ],
  },
  {
    id: 'room-khusus',
    title: 'Room Khusus',
    items: [
      'Nama Gmail hasil Room Khusus wajib didaftarkan dulu, lalu disetor sama persis dengan hasil di website. Setoran yang berbeda akan ditolak.',
      'Room Khusus dibuka dan ditutup oleh admin. Saat room tertutup, pengiriman setoran baru tidak diterima.',
      'Harga Room Khusus ditentukan admin dan bisa berbeda dari Room Captcha.',
    ],
  },
  {
    id: 'penarikan',
    title: 'Penarikan dan saldo',
    items: [
      'Saldo hanya berubah lewat sistem, dan setiap perubahan tercatat.',
      'Saldo dihitung dari jumlah Gmail diterima dikali harga yang berlaku saat verifikasi. Saldo masuk otomatis setelah admin menyetujui.',
      'Setiap member hanya punya satu penarikan aktif dalam satu waktu.',
      'Penarikan hanya bisa dilakukan saat fitur penarikan dibuka admin, dengan metode dan minimal yang berlaku. Diproses sesuai antrean.',
    ],
  },
  {
    id: 'perangkat',
    title: 'Perangkat dan akun',
    items: [
      'Perangkat yang berulang kali setorannya ditolak dapat diblokir otomatis.',
      'Akun dengan penolakan mencapai 10 kali dapat terblokir otomatis.',
      'Admin dapat memblokir akun. Akun yang diblokir tidak bisa masuk.',
      'Dilarang menyetor Gmail palsu, milik orang lain tanpa izin, atau menyalahgunakan sistem.',
    ],
  },
];

const RINGKASAN = [
  'Satu baris, satu alamat @gmail.com',
  'Duplikat dan plus-alias ditolak sistem',
  'Pemeriksaan sekitar 24 sampai 30 jam',
  'Satu penarikan aktif per member',
];

export default function RulesPage() {
  return (
    <article className="relative mx-auto max-w-6xl px-5 pb-32 pt-28 md:px-8 md:pt-36">
      <header className="relative overflow-hidden rounded-bento glass-tint-green p-7 md:p-10">
        <ToothEdge className="absolute inset-x-0 top-0 h-3 w-full text-trex-forest/20" />
        <div aria-hidden className="scale-field pointer-events-none absolute inset-0 opacity-30" />
        <div className="relative">
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.22em] text-ink-soft">
            <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Aturan
          </p>
          <LineReveal
            as="h1"
            lines={['Aturan main']}
            className="mt-3 font-display text-5xl font-bold tracking-tight text-ink md:text-6xl"
          />
          <p className="mt-5 max-w-[62ch] text-lg leading-relaxed text-ink-soft">
            Aturan ini berlaku untuk setoran Captcha, Room Khusus, dan penarikan. Sistem menerapkan aturan yang sama
            untuk semua member. Melanggar aturan dapat menyebabkan Gmail ditolak atau akun diblokir.
          </p>
        </div>
      </header>

      <Stagger className="mt-6 grid gap-3 sm:grid-cols-2 lg:grid-cols-4" delay={0.1}>
        {RINGKASAN.map((item) => (
          <StaggerItem key={item}>
            <div className="flex h-full items-start gap-3 rounded-card glass px-4 py-3 text-sm font-semibold text-ink">
              <Footprints aria-hidden className="mt-0.5 size-4 shrink-0 text-trex-forest dark:text-trex-lime" />
              {item}
            </div>
          </StaggerItem>
        ))}
      </Stagger>

      <div className="mt-10 gap-8 lg:grid lg:grid-cols-[220px_1fr]">
        <nav aria-label="Daftar isi aturan" className="hidden lg:block">
          <div className="sticky top-28 rounded-card glass p-3">
            <p className="px-2 pb-2 font-display text-xs font-bold uppercase tracking-[0.18em] text-ink-soft">
              Daftar isi
            </p>
            <ul>
              {SECTIONS.map((s, i) => (
                <li key={s.id}>
                  <Link
                    href={`#${s.id}`}
                    className="flex min-h-[44px] items-center gap-2 rounded-btn px-2 text-sm font-semibold text-ink-soft transition-colors hover:bg-trex-forest/10 hover:text-ink focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
                  >
                    <span aria-hidden className="tabular text-xs text-ink-soft">
                      {String(i + 1).padStart(2, '0')}
                    </span>
                    {s.title}
                  </Link>
                </li>
              ))}
            </ul>
          </div>
        </nav>

        <div className="min-w-0">
          {SECTIONS.map((s, i) => (
            <Reveal key={s.id} delay={i * 0.04} className="mt-6 first:mt-0 lg:mt-4 lg:first:mt-0">
              <section id={s.id} className="scroll-mt-28 rounded-card glass p-6 md:p-8">
                <h2 className="flex items-baseline gap-3 font-display text-2xl font-bold tracking-tight text-ink">
                  <span aria-hidden className="tabular text-base font-semibold text-ink-soft">
                    {String(i + 1).padStart(2, '0')}
                  </span>
                  {s.title}
                </h2>
                <ul className="mt-5 space-y-4">
                  {s.items.map((item) => (
                    <li key={item} className="flex gap-3 leading-relaxed text-ink">
                      <Footprints aria-hidden className="mt-1 size-4 shrink-0 text-trex-forest/60 dark:text-trex-lime/60" />
                      <span>{item}</span>
                    </li>
                  ))}
                </ul>
              </section>
            </Reveal>
          ))}

          <Reveal delay={0.1} className="mt-8">
            <div className="flex flex-wrap items-center gap-4 rounded-card glass-strong p-6">
              <p className="min-w-[16ch] flex-1 font-semibold text-ink">Sudah paham aturannya?</p>
              <Link
                href="/auth/daftar"
                className="inline-flex min-h-[48px] items-center gap-2 rounded-btn bg-trex-forest px-5 font-display font-bold text-white shadow-sheen transition-transform duration-300 ease-tide hover:-translate-y-px hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-bg"
              >
                Daftar gratis
                <ArrowRight aria-hidden className="size-4" />
              </Link>
              <Link
                href="/terms"
                className="inline-flex min-h-[48px] items-center gap-2 rounded-btn px-4 font-semibold text-ink ring-1 ring-line/60 hover:ring-trex-forest focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
              >
                Syarat dan ketentuan
              </Link>
            </div>
          </Reveal>
        </div>
      </div>
    </article>
  );
}
