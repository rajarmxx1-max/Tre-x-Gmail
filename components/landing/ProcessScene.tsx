import { Reveal } from '@/components/motion/Reveal';
import { ScrollScene, type SceneStep } from '@/components/motion/ScrollScene';
import { ScrollTideLayers } from '@/components/motion/ScrollTideLayers';
import { ToothEdge } from '@/components/brand/Icons';

const STEPS: SceneStep[] = [
  {
    title: 'Daftar dan masuk',
    text: 'Buat akun dengan email dan password, atau masuk dengan Google. Perangkatmu dicek saat masuk.',
  },
  {
    title: 'Setor akun yang lolos aturan',
    text: 'Tempel daftar Captcha atau Gmail Room Khusus. Format dan duplikat dicek sebelum dikirim ke admin.',
  },
  {
    title: 'Admin memeriksa',
    text: 'Setiap setoran diterima atau ditolak, dengan alasan yang bisa kamu lihat di riwayat.',
  },
  {
    title: 'Saldo masuk, lalu ditarik',
    text: 'Saldo bertambah sesuai harga yang berlaku. Tarik ke DANA, GoPay, atau SeaBank setelah mencapai minimal.',
  },
];

export function ProcessScene() {
  return (
    <section id="cara-kerja" className="relative isolate overflow-clip bg-bg pb-10 pt-24 md:pt-32">
      <ScrollTideLayers />
      <ToothEdge className="absolute inset-x-0 top-0 z-10 h-3 w-full rotate-180 text-bg" />
      <div className="relative z-10 mx-auto max-w-6xl px-5 md:px-8">
        <Reveal>
          <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-ink-soft">Cara kerja</p>
          <h2 className="mt-3 max-w-[20ch] font-display text-4xl font-bold leading-[1.02] tracking-tight text-ink md:text-5xl">
            Dari akun sampai saldo, satu jalur.
          </h2>
          <p className="mt-4 max-w-xl text-lg leading-relaxed text-ink-soft">
            Empat langkah, dan setiap perpindahan status terlihat di riwayatmu.
          </p>
        </Reveal>
      </div>
      <ScrollScene steps={STEPS} />
    </section>
  );
}
