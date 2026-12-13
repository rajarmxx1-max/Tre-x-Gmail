import { AlertCircle, Info } from 'lucide-react';

/**
 * Pemberitahuan di dalam panel auth: error masuk, email belum dikonfirmasi, sesi habis.
 * `warn` untuk kegagalan (merah samar), `info` untuk petunjuk (hijau samar).
 */
export function AuthNotice({
  title,
  text,
  tone = 'info',
}: {
  title: string;
  text: string;
  tone?: 'info' | 'warn';
}) {
  const warn = tone === 'warn';
  const Icon = warn ? AlertCircle : Info;

  return (
    <div
      role={warn ? 'alert' : 'status'}
      className={`flex gap-2.5 rounded-input border p-3.5 ${
        warn ? 'border-trex-red/50 bg-trex-red/10' : 'border-trex-fern/45 bg-trex-fern/10'
      }`}
    >
      <Icon aria-hidden className={`mt-0.5 size-5 shrink-0 ${warn ? 'text-danger' : 'text-trex-forest dark:text-trex-lime'}`} />
      <div className="min-w-0">
        <p className="text-sm font-semibold text-ink">{title}</p>
        <p className="mt-0.5 text-sm leading-relaxed text-ink-soft">{text}</p>
      </div>
    </div>
  );
}
