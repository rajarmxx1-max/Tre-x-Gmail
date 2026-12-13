import { Check, Clock, Close } from '@/components/brand/Icons';

type Tone = 'process' | 'ok' | 'bad' | 'neutral';

const TONE: Record<Tone, string> = {
  process: 'bg-trex-fern/20 text-ink ring-1 ring-trex-fern/40',
  ok: 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35',
  bad: 'bg-trex-blush text-danger ring-1 ring-trex-blush-line',
  neutral: 'glass text-ink',
};

// Kunci mengikuti nilai kolom withdrawals.status apa adanya.
const STATUS: Record<string, { label: string; tone: Tone; icon: typeof Clock }> = {
  'Diproses Admin': { label: 'Diproses admin', tone: 'process', icon: Clock },
  'Berhasil Cair': { label: 'Berhasil cair', tone: 'ok', icon: Check },
  Ditolak: { label: 'Ditolak', tone: 'bad', icon: Close },
};

/** Lencana status penarikan: selalu ikon + teks, tidak pernah warna saja. */
export function WithdrawalBadge({ status }: { status: string }) {
  const s = STATUS[status] ?? { label: status, tone: 'neutral' as Tone, icon: Clock };
  const Icon = s.icon;
  return (
    <span className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-semibold ${TONE[s.tone]}`}>
      <Icon className="size-3.5 shrink-0" />
      {s.label}
    </span>
  );
}
