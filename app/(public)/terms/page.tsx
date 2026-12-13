import type { Metadata } from 'next';
import Link from 'next/link';
import { Reveal } from '@/components/motion/Reveal';
import { Stagger, StaggerItem } from '@/components/motion/Stagger';
import { LineReveal } from '@/components/landing/LineReveal';
import { Check, Footprints, ToothEdge } from '@/components/brand/Icons';

export const metadata: Metadata = { title: 'Syarat dan ketentuan' };

const SECTIONS = [
  {
    id: 'kepemilikan',
    title: 'Kepemilikan Gmail',
    text: 'Kamu hanya boleh menyetor Gmail milik sendiri atau yang sudah mendapat izin pemiliknya. Dilarang menyetorkan Gmail milik orang lain tanpa izin. Setoran dilakukan secara sukarela. Tre-x tidak berafiliasi dengan Google.',
  },
  {
    id: 'persetujuan',
    title: 'Persetujuan pengguna',
    text: 'Dengan membuat akun dan melakukan setor Gmail, kamu menyetujui aturan setoran, aturan format Gmail, dan ketentuan penarikan yang berlaku di situs. Seluruh proses dilakukan atas kemauan sendiri tanpa paksaan.',
  },
  {
    id: 'kepatuhan',
    title: 'Kepatuhan',
    text: 'Kamu wajib mengikuti hukum yang berlaku dan tidak memakai Tre-x untuk menyetor akun palsu, akun tanpa izin, atau data yang diperoleh dengan cara melanggar hukum. Pengguna bertanggung jawab penuh atas data yang disetorkan dan wajib mematuhi ketentuan Google maupun peraturan perundang-undangan.',
  },
  {
    id: 'format',
    title: 'Ketentuan format',
    text: 'Gmail wajib memakai domain @gmail.com. Dot-trick dan plus-alias ditolak otomatis. Satu baris hanya boleh berisi 1 alamat Gmail. Spasi di awal/akhir dihapus otomatis. Huruf besar/kecil dianggap sama. Rules Suffix dan Rules Angka dapat diaktifkan atau dinonaktifkan admin kapan saja. Gmail yang tidak sesuai format otomatis ditolak.',
  },
  {
    id: 'verifikasi',
    title: 'Proses verifikasi',
    text: 'Status awal setiap setoran adalah Pending. Estimasi pemeriksaan 24 sampai 30 jam. Setelah diverifikasi, status menjadi Diterima atau Ditolak. Hanya setoran berstatus Diterima yang dibayar. Setoran yang ditolak tidak menambah saldo.',
  },
  {
    id: 'saldo',
    title: 'Saldo',
    text: 'Saldo dihitung dari jumlah Gmail diterima dikali harga yang berlaku saat verifikasi. Saldo masuk otomatis setelah admin menyetujui setoran. Harga setoran pending mengikuti rate terbaru bila admin mengubah rate.',
  },
  {
    id: 'penarikan',
    title: 'Penarikan',
    text: 'Penarikan hanya bisa dilakukan saat fitur penarikan dibuka admin, dengan metode dan minimal yang berlaku. Satu member hanya punya satu penarikan aktif.',
  },
  {
    id: 'larangan',
    title: 'Larangan',
    text: 'Dilarang mengirim Gmail palsu, tidak valid, atau Gmail yang sama berulang kali. Dilarang menyalahgunakan sistem. Akun yang melanggar dapat diblokir beserta perangkatnya tanpa pemberitahuan sebelumnya. Pelanggaran dapat menyebabkan Gmail ditolak, saldo dibatalkan, atau akun diblokir secara permanen.',
  },
  {
    id: 'perubahan',
    title: 'Perubahan ketentuan',
    text: 'Admin boleh mengubah harga, aturan, jadwal, atau fitur sewaktu-waktu tanpa pemberitahuan sebelumnya. Perubahan berlaku sejak diumumkan di situs atau lewat notifikasi.',
  },
  {
    id: 'umum',
    title: 'Ketentuan umum',
    text: 'Pertanyaan dan keluhan disampaikan lewat menu Laporan di dashboard. Saluran WhatsApp hanya untuk info dan pengumuman, bukan layanan pelanggan. Dengan menggunakan website ini dan melakukan setor Gmail, pengguna dianggap telah membaca, memahami, dan menyetujui seluruh Syarat dan Ketentuan yang berlaku di Tre-x Gmail.',
  },
];

const POKOK = ['Gmail milik sendiri atau dengan izin', 'Satu Gmail hanya bisa disetor sekali', 'Tarik hanya saat fitur dibuka admin'];

export default function TermsPage() {
  return (
    <article className="relative mx-auto max-w-6xl px-5 pb-32 pt-28 md:px-8 md:pt-36">
      <header className="relative overflow-hidden rounded-bento glass-tint-green p-7 md:p-10">
        <ToothEdge className="absolute inset-x-0 top-0 h-3 w-full text-trex-forest/20" />
        <div aria-hidden className="scale-field pointer-events-none absolute inset-0 opacity-30" />
        <div className="relative">
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.22em] text-ink-soft">
            <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Ketentuan
          </p>
          <LineReveal
            as="h1"
            lines={['Syarat', 'dan ketentuan']}
            className="mt-3 font-display text-5xl font-bold tracking-tight text-ink md:text-6xl"
          />
          <p className="mt-5 max-w-[62ch] text-lg leading-relaxed text-ink-soft">
            Dengan membuat akun, kamu menyetujui ketentuan berikut.
          </p>
        </div>
      </header>

      <Stagger className="mt-6 grid gap-3 sm:grid-cols-3" delay={0.1}>
        {POKOK.map((item) => (
          <StaggerItem key={item}>
            <div className="flex h-full items-start gap-3 rounded-card glass px-4 py-3 text-sm font-semibold text-ink">
              <Check aria-hidden className="mt-0.5 size-4 shrink-0 text-trex-forest dark:text-trex-lime" />
              {item}
            </div>
          </StaggerItem>
        ))}
      </Stagger>

      <div className="mt-10 gap-8 lg:grid lg:grid-cols-[220px_1fr]">
        <nav aria-label="Daftar isi ketentuan" className="hidden lg:block">
          <div className="sticky top-28 max-h-[70dvh] overflow-y-auto rounded-card glass p-3">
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
            <Reveal key={s.id} delay={Math.min(i, 4) * 0.04} className="mt-4 first:mt-0">
              <section id={s.id} className="scroll-mt-28 rounded-card glass p-6 md:p-8">
                <h2 className="flex items-baseline gap-3 font-display text-2xl font-bold tracking-tight text-ink">
                  <span aria-hidden className="tabular text-base font-semibold text-ink-soft">
                    {String(i + 1).padStart(2, '0')}
                  </span>
                  {s.title}
                </h2>
                <p className="mt-3 leading-relaxed text-ink">{s.text}</p>
              </section>
            </Reveal>
          ))}

          <Reveal delay={0.1} className="mt-8">
            <div className="flex flex-wrap items-center gap-4 rounded-card glass-strong p-6">
              <p className="min-w-[16ch] flex-1 font-semibold text-ink">Baca juga aturan setoran.</p>
              <Link
                href="/rules"
                className="inline-flex min-h-[48px] items-center rounded-btn bg-trex-forest px-5 font-display font-bold text-white shadow-sheen transition-transform duration-300 ease-tide hover:-translate-y-px hover:bg-trex-deep focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-bg"
              >
                Aturan main
              </Link>
            </div>
          </Reveal>
        </div>
      </div>
    </article>
  );
}
