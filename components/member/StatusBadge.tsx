import { Check, Clock, Close, Layers, ArrowRight } from '@/components/brand/Icons';

type Tone = 'neutral' | 'pending' | 'process' | 'ok' | 'bad' | 'batch';

const TONE: Record<Tone, string> = {
  neutral: 'glass text-ink',
  pending: 'bg-trex-sage/20 text-ink ring-1 ring-trex-sage/40',
  process: 'bg-trex-fern/20 text-ink ring-1 ring-trex-fern/40',
  ok: 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35',
  bad: 'bg-trex-blush text-danger ring-1 ring-trex-blush-line',
  batch: 'bg-trex-lime/25 text-ink ring-1 ring-trex-fern/35',
};

// Kunci mengikuti nilai database apa adanya: jangan diganti namanya.
const SUB: Record<string, { label: string; tone: Tone; icon: typeof Clock }> = {
  pending: { label: 'Menunggu', tone: 'pending', icon: Clock },
  tersedia: { label: 'Tersedia', tone: 'neutral', icon: Check },
  belum_distor: { label: 'Belum disetor', tone: 'neutral', icon: Clock },
  di_cek: { label: 'Sedang dicek', tone: 'process', icon: ArrowRight },
  diterima: { label: 'Diterima', tone: 'ok', icon: Check },
  selesai: { label: 'Selesai', tone: 'ok', icon: Check },
  ditolak: { label: 'Ditolak', tone: 'bad', icon: Close },
  batch: { label: 'Gmail Sudah Masuk Ke Dalam Batch', tone: 'batch', icon: Layers },
};

const WD: Record<string, { label: string; tone: Tone; icon: typeof Clock }> = {
  'Diproses Admin': { label: 'Diproses admin', tone: 'process', icon: Clock },
  'Berhasil Cair': { label: 'Berhasil cair', tone: 'ok', icon: Check },
  Ditolak: { label: 'Ditolak', tone: 'bad', icon: Close },
};

/** Lencana status: selalu ikon + teks, tidak pernah warna saja (PRD1.md §2.2). */
function Pill({ label, tone, icon: Icon }: { label: string; tone: Tone; icon: typeof Clock }) {
  return (
    <span className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-semibold ${TONE[tone]}`}>
      <Icon className="size-3.5 shrink-0" />
      {label}
    </span>
  );
}

export function SubmissionBadge({ status }: { status: string }) {
  const s = SUB[status] ?? { label: status, tone: 'neutral' as Tone, icon: Clock };
  return <Pill {...s} />;
}

export function WithdrawalBadge({ status }: { status: string }) {
  const s = WD[status] ?? { label: status, tone: 'neutral' as Tone, icon: Clock };
  return <Pill {...s} />;
}
