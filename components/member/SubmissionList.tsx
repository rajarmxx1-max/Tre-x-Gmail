'use client';

import { useMemo, useState } from 'react';
import { motion } from 'framer-motion';
import type { Submission } from '@/hooks/useSubmissions';
import { formatDateTime, formatRupiah } from '@/lib/format';
import { SubmissionBadge } from './StatusBadge';

const TABS = [
  { key: 'all', label: 'Semua', statuses: null },
  { key: 'wait', label: 'Menunggu', statuses: ['pending'] },
  { key: 'process', label: 'Diproses', statuses: ['tersedia', 'belum_distor', 'di_cek'] },
  { key: 'accepted', label: 'Diterima', statuses: ['diterima', 'selesai'] },
  { key: 'rejected', label: 'Ditolak', statuses: ['ditolak'] },
] as const;

const PAGE = 100;

export function SubmissionList({ rows }: { rows: Submission[] }) {
  const [tab, setTab] = useState<(typeof TABS)[number]['key']>('all');
  const [q, setQ] = useState('');
  const [limit, setLimit] = useState(PAGE);
  const [from, setFrom] = useState('');

  const filtered = useMemo(() => {
    const t = TABS.find((x) => x.key === tab);
    const term = q.trim().toLowerCase();
    const after = from ? new Date(`${from}T00:00:00+07:00`).getTime() : 0;
    return rows.filter(
      (r) =>
        (!t?.statuses || (t.statuses as readonly string[]).includes(r.status)) &&
        (!term || r.email.includes(term)) &&
        (!after || new Date(r.created_at).getTime() >= after),
    );
  }, [rows, tab, q, from]);

  return (
    <div className="space-y-5">
      <div role="tablist" aria-label="Filter status" className="flex flex-wrap gap-1 rounded-[12px] bg-bg p-1 ring-1 ring-line">
        {TABS.map((t) => {
          const on = t.key === tab;
          return (
            <button
              key={t.key}
              type="button"
              role="tab"
              aria-selected={on}
              onClick={() => {
                setTab(t.key);
                setLimit(PAGE);
              }}
              className="relative rounded-[9px] px-3.5 py-2 text-sm font-semibold"
            >
              {on && <motion.span layoutId="riwayat-tab" className="absolute inset-0 rounded-[9px] bg-trex-forest" transition={{ type: 'spring', stiffness: 380, damping: 32 }} />}
              <span className={`relative ${on ? 'text-white' : 'text-ink'}`}>{t.label}</span>
            </button>
          );
        })}
      </div>

      <div className="flex flex-col gap-3 sm:flex-row">
        <div className="flex-1">
          <label htmlFor="cari-email" className="sr-only">Cari email</label>
          <input
            id="cari-email"
            type="search"
            value={q}
            onChange={(e) => setQ(e.target.value)}
            placeholder="Cari email"
            className="h-11 w-full rounded-[10px] border border-line bg-surface px-4 text-[15px] text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none"
          />
        </div>
        <div>
          <label htmlFor="dari-tanggal" className="sr-only">Dari tanggal</label>
          <input
            id="dari-tanggal"
            type="date"
            value={from}
            onChange={(e) => setFrom(e.target.value)}
            className="h-11 rounded-[10px] border border-line bg-surface px-3 text-sm text-ink"
          />
        </div>
      </div>

      {filtered.length === 0 ? (
        <p className="rounded-[12px] border border-dashed border-line p-8 text-center text-ink-soft">
          Belum ada setoran di kategori ini.
        </p>
      ) : (
        <ul className="divide-y divide-line overflow-hidden rounded-[14px] border border-line bg-surface">
          {filtered.slice(0, limit).map((r) => (
            <li key={r.id} className="flex flex-col gap-2 p-4 sm:flex-row sm:items-center sm:justify-between">
              <div className="min-w-0">
                <p className="truncate font-semibold text-ink">{r.email}</p>
                <p className="mt-1 text-sm text-ink-soft">
                  {r.type === 'gmail' ? 'Gmail' : 'Captcha'} · {formatRupiah(r.price)} · {formatDateTime(r.created_at)}
                </p>
                {r.status === 'ditolak' && r.reason && <p className="mt-1 text-sm font-medium text-trex-red-ink">Alasan: {r.reason}</p>}
              </div>
              <SubmissionBadge status={r.status} />
            </li>
          ))}
        </ul>
      )}

      {filtered.length > limit && (
        <button type="button" onClick={() => setLimit((l) => l + PAGE)} className="mx-auto block h-11 rounded-[10px] px-5 font-semibold text-trex-forest ring-1 ring-line hover:ring-trex-forest">
          Tampilkan lebih banyak
        </button>
      )}
    </div>
  );
}
