'use client';

import { useCallback, useEffect, useState } from 'react';
import Link from 'next/link';
import { AlertCircle, ArrowRight, Footprints, RefreshCw } from 'lucide-react';
import { AdminDashboardStats } from '@/components/admin/AdminDashboardStats';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Skeleton } from '@/components/ui/Skeleton';
import { formatDateTime } from '@/lib/format';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

type Activity = { id: number; type: string; detail: string; actor_email: string; created_at: string };

const ACTIVITY_LIMIT = 8;

export default function AdminRingkasanPage() {
  const [activity, setActivity] = useState<Activity[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);

  const loadActivity = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: err } = await supabase
        .from('admin_activity')
        .select('id,type,detail,actor_email,created_at')
        .order('created_at', { ascending: false })
        .limit(ACTIVITY_LIMIT);
      if (err) throw err;
      setActivity((data ?? []) as Activity[]);
    } catch (e) {
      setActivity([]);
      setError(toUserMessage(e));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadActivity();
  }, [loadActivity]);

  return (
    <div className="space-y-6">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <Footprints className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Ringkasan</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Angka di bawah adalah hitungan langsung dari tabel setoran, penarikan, dan profil member. Tidak ada
              perkiraan.
            </p>
          </div>
        </div>
      </header>

      <AdminDashboardStats />

      <Card className="space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 className="font-display text-lg font-bold tracking-tight text-ink">Aktivitas admin terbaru</h2>
          <div className="flex gap-2">
            <Link
              href="/admin/activity-logs"
              className="inline-flex min-h-[44px] items-center gap-1.5 rounded-btn px-3 text-sm font-semibold text-ink-soft transition-colors duration-300 ease-tide hover:bg-trex-forest/10 hover:text-ink"
            >
              Semua log
              <ArrowRight className="size-4" aria-hidden />
            </Link>
            <Button
              type="button"
              variant="outline"
              size="sm"
              loading={loading}
              icon={<RefreshCw className="size-4" aria-hidden />}
              onClick={loadActivity}
            >
              Muat ulang
            </Button>
          </div>
        </div>

        {error && (
          <p role="alert" className="flex items-center gap-2 rounded-card glass-tint-red p-3 text-sm font-medium text-danger">
            <AlertCircle className="size-4 shrink-0" aria-hidden />
            {error}
          </p>
        )}

        {loading && activity === null ? (
          <div className="space-y-2" aria-busy>
            <span className="sr-only">Memuat aktivitas…</span>
            {[0, 1, 2, 3].map((i) => (
              <Skeleton key={i} className="h-14 w-full" />
            ))}
          </div>
        ) : !activity || activity.length === 0 ? (
          <p className="text-sm text-ink-soft">Belum ada aktivitas admin yang tercatat.</p>
        ) : (
          <ul className="divide-y divide-line">
            {activity.map((a) => (
              <li key={a.id} className="py-3">
                <p className="text-sm font-semibold text-ink">{a.type}</p>
                {a.detail && <p className="mt-0.5 break-words text-sm text-ink-soft">{a.detail}</p>}
                <p className="mt-1 text-xs text-ink-soft">
                  {a.actor_email || 'admin'} · {formatDateTime(a.created_at)}
                </p>
              </li>
            ))}
          </ul>
        )}
      </Card>
    </div>
  );
}
