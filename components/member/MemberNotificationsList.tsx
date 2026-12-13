'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, Bell, RefreshCw } from 'lucide-react';
import { memberApi, type NotificationRow } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { easeTide } from '@/lib/motion';
import { formatDateTime } from '@/lib/format';
import { useRealtime } from '@/hooks/useRealtime';
import { Skeleton } from '@/components/ui/Skeleton';

/** Daftar notifikasi member: RPC cg_my_notifications_v2 + cg_mark_notification_read. */
export function MemberNotificationsList() {
  const [rows, setRows] = useState<NotificationRow[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const reduce = useReducedMotion();

  const load = useCallback(async () => {
    setError(null);
    try {
      const data = await memberApi.myNotifications(30);
      setRows(data ?? []);
    } catch (e) {
      setError(toUserMessage(e));
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  useRealtime({ table: 'member_notifications', event: 'INSERT', onChange: load });

  async function markRead(id: number) {
    setRows((prev) => (prev ? prev.map((n) => (n.id === id ? { ...n, is_read: true } : n)) : prev));
    try {
      await memberApi.markNotificationRead(id);
    } catch {
      // Gagal menandai: status sebenarnya dikoreksi saat daftar dimuat ulang.
    }
  }

  if (rows === null && !error) {
    return (
      <div className="space-y-3" aria-busy="true">
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} className="h-24" />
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
    return (
      <div className="rounded-card glass p-8 text-center">
        <Bell className="mx-auto size-9 text-ink-soft" aria-hidden />
        <p className="mt-3 text-sm text-ink-soft">Belum ada notifikasi.</p>
      </div>
    );
  }

  return (
    <motion.ul
      initial={reduce ? false : { opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      transition={reduce ? { duration: 0 } : { duration: 0.4, ease: easeTide }}
      className="space-y-3"
    >
      {rows.map((n, i) => (
        <motion.li
          key={n.id}
          initial={reduce ? false : { opacity: 0, x: -16 }}
          animate={{ opacity: 1, x: 0 }}
          transition={{ duration: 0.5, delay: Math.min(i, 8) * 0.06, ease: easeTide }}
        >
          <button
            type="button"
            onClick={() => !n.is_read && markRead(n.id)}
            disabled={n.is_read}
            className={`flex w-full items-start gap-3 rounded-card border p-4 text-left transition-colors duration-300 ease-tide focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] ${
              n.is_read
                ? 'glass cursor-default'
                : 'glass-tint-green cursor-pointer hover:border-trex-fern/60'
            }`}
          >
            <Bell className={`mt-0.5 size-5 shrink-0 ${n.is_read ? 'text-ink-soft' : 'text-trex-forest dark:text-trex-lime'}`} aria-hidden />
            <span className="min-w-0 flex-1">
              <span className="flex items-start justify-between gap-3">
                <span className={`font-semibold ${n.is_read ? 'text-ink-soft' : 'text-ink'}`}>{n.title}</span>
                {!n.is_read && (
                  <span className="mt-1 inline-flex shrink-0 items-center gap-1 rounded-full bg-trex-forest/15 px-2 py-0.5 text-[11px] font-bold uppercase tracking-wide text-ink">
                    Baru
                  </span>
                )}
              </span>
              <span className="mt-1 block whitespace-pre-line text-sm text-ink-soft">{n.body}</span>
              <span className="mt-2 block text-sm text-ink-soft">{formatDateTime(n.created_at)}</span>
            </span>
          </button>
        </motion.li>
      ))}
    </motion.ul>
  );
}
