'use client';

import { Button } from '@/components/ui/Button';
import { Sheet } from '@/components/ui/Sheet';
import { Footprints } from '@/components/brand/Icons';

export const RULES = [
  'Hanya menerima alamat @gmail.com yang valid.',
  'Satu baris hanya boleh berisi 1 alamat Gmail.',
  'Spasi di awal dan akhir dihapus otomatis. Gmail duplikat dihapus otomatis.',
  'Huruf besar dan kecil dianggap sama (case insensitive).',
  'Dilarang dot-trick (a.b@gmail.com) dan plus-alias (a+b@gmail.com). Otomatis ditolak sistem.',
  'Jika Rules Suffix aktif, Gmail wajib memakai suffix yang ditentukan admin.',
  'Jika Rules Angka aktif, Gmail wajib diakhiri angka sesuai ketentuan admin.',
  'Nama Gmail hasil Room Khusus wajib didaftarkan dulu, lalu disetor sama persis dengan hasil di website.',
  'Gunakan password wajib yang tertera di halaman Stor untuk setiap Gmail yang disetor.',
  'Status awal setiap setoran adalah Pending. Estimasi pengecekan sekitar 24–30 jam.',
  'Hanya Gmail berstatus Diterima yang mendapat pembayaran.',
  'Akun dengan penolakan mencapai batas maksimal akan otomatis terblokir.',
  'Dilarang menyetor Gmail palsu, milik orang lain tanpa izin, atau menyalahgunakan sistem.',
];

export const PERATURAN = [
  'Setoran Captcha dan Room Khusus harus akun yang masih fresh.',
  'Dilarang menyetor email duplikat. Otomatis ditolak sistem.',
  'Dilarang dot-trick. Otomatis ditolak sistem.',
  'Dilarang plus-alias. Otomatis ditolak sistem.',
  'Pilih label room yang sesuai dengan opsi aktif.',
  'Akun dengan statistik penolakan mencapai batas akan otomatis terblokir.',
  'Penarikan saldo diproses sesuai antrean admin ke nomor DANA (atau metode lain yang aktif).',
  'Harga setoran yang masih pending atau sedang dicek akan mengikuti rate terbaru bila admin mengubah rate.',
];

/** Modal aturan setoran dan peraturan dashboard. */
export function RulesSheet({ open, onClose }: { open: boolean; onClose: () => void }) {
  return (
    <Sheet open={open} onClose={onClose} title="Aturan dan peraturan">
      <section className="space-y-3">
        <h3 className="font-display text-lg font-bold text-ink">Aturan setoran</h3>
        <ol className="space-y-2.5 text-sm leading-relaxed text-ink-soft">
          {RULES.map((r) => (
            <li key={r} className="flex gap-2.5">
              <Footprints className="mt-0.5 size-3.5 shrink-0 text-trex-forest/60" />
              <span>{r}</span>
            </li>
          ))}
        </ol>
      </section>
      <section className="mt-6 space-y-3">
        <h3 className="font-display text-lg font-bold text-ink">Peraturan dashboard</h3>
        <ol className="space-y-2.5 text-sm leading-relaxed text-ink-soft">
          {PERATURAN.map((r) => (
            <li key={r} className="flex gap-2.5">
              <Footprints className="mt-0.5 size-3.5 shrink-0 text-trex-forest/60" />
              <span>{r}</span>
            </li>
          ))}
        </ol>
      </section>
      <Button type="button" className="mt-6 w-full" onClick={onClose}>
        Saya paham dan setuju
      </Button>
    </Sheet>
  );
}
