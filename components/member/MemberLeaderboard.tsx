'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, RefreshCw, Trophy } from 'lucide-react';
import { memberApi, type LeaderRow } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { easeTide } from '@/lib/motion';
import { useRoleContextOptional } from '@/components/guards/AccessGate';
import { useSettings } from '@/hooks/useSettings';
import { Skeleton } from '@/components/ui/Skeleton';

/** Peringkat dari RPC get_leaderboard: jumlah setoran berstatus diterima/selesai. */
export function MemberLeaderboard() {
  const ctx = useRoleContextOptional();
  const myId = ctx?.profile?.id ?? null;
  const { settings } = useSettings();
  const reduce = useReducedMotion();
  const limit = Math.max(3, Math.min(100, settings?.leaderboardLimit ?? 10));

  const [rows, setRows] = useState<LeaderRow[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setError(null);
    try {
      const data = await memberApi.leaderboard(limit);
      setRows(data ?? []);
    } catch (e) {
      setError(toUserMessage(e));
    }
  }, [limit]);

  useEffect(() => {
    load();
  }, [load]);

  if (rows === null && !error) {
    return (
      <div className="space-y-3" aria-busy="true">
        {[0, 1, 2, 3, 4].map((i) => (
          <Skeleton key={i} className="h-[76px]" />
        ))}
      </div>
    );
  }

  if (error) {
    return (
      <div role="alert" className="flex flex-wrap items-center justify-between gap-3 rounded-card border border-trex-blush-line bg-trex-blush p-4">
        <p className="flex items-center gap-2 text-sm font-medium text-danger">
          <AlertCircle className="size-4 shrink-0" aria-hidden />
          {error}
        </p>
        <button
          type="button"
          onClick={load}
          className="inline-flex min-h-[44px] cursor-pointer items-center gap-1.5 rounded-btn px-3 text-sm font-semibold text-danger underline underline-offset-2 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))]"
        >
          <RefreshCw className="size-4" aria-hidden />
          Coba lagi
        </button>
      </div>
    );
  }

  if (!rows || rows.length === 0) {
    return <p className="rounded-card glass p-6 text-sm text-ink-soft">Belum ada setoran yang diterima. Peringkat muncul setelah setoran pertama disetujui.</p>;
  }

  return (
    <ol className="space-y-2">
      {rows.map((row, index) => {
        const rank = index + 1;
        const mine = row.user_id === myId;
        const initial = (row.username || '?').trim().charAt(0).toUpperCase();
        return (
          <motion.li
            key={row.user_id}
            initial={reduce ? false : { opacity: 0, y: 12 }}
            animate={{ opacity: 1, y: 0 }}
            transition={reduce ? { duration: 0 } : { duration: 0.4, delay: Math.min(index, 8) * 0.04, ease: easeTide }}
            className={`flex items-center gap-3 rounded-card p-4 ${
              mine ? 'glass-tint-green ring-1 ring-trex-fern/50' : 'glass'
            }`}
            aria-current={mine ? 'true' : undefined}
          >
            <span className="grid size-9 shrink-0 place-items-center rounded-full bg-trex-forest/12 text-sm font-bold tabular text-ink">
              {rank <= 3 ? <Trophy className="size-4 text-trex-forest dark:text-trex-lime" aria-hidden /> : rank}
            </span>

            <span
              aria-hidden
              className="grid size-10 shrink-0 place-items-center rounded-full bg-trex-deep/10 font-display text-base font-bold text-trex-deep dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              {initial}
            </span>

            <span className="min-w-0 flex-1">
              <span className="flex flex-wrap items-center gap-2">
                <span className="truncate font-semibold text-ink">{row.username || 'Tanpa nama'}</span>
                {mine && (
                  <span className="rounded-full bg-trex-forest/15 px-2 py-0.5 text-[11px] font-bold uppercase tracking-wide text-ink">
                    Kamu
                  </span>
                )}
              </span>
              <span className="mt-0.5 block text-sm text-ink-soft">{row.total_accepted} setoran diterima</span>
            </span>

            <span className="shrink-0 text-right font-display text-sm font-bold tabular text-ink">#{rank}</span>
          </motion.li>
        );
      })}
    </ol>
  );
}
