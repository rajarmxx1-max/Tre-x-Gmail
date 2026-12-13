'use client';

import { useCallback, useEffect, useState } from 'react';
import Link from 'next/link';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, CalendarDays, Clock, Coins, RefreshCw, UserX, Users, Wallet } from 'lucide-react';
import { Card } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Skeleton } from '@/components/ui/Skeleton';
import { formatRupiah } from '@/lib/format';
import { easeTide } from '@/lib/motion';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

interface DashboardStats {
  pendingSubmissions: number;
  todaySubmissions: number;
  pendingWithdrawals: number;
  totalBalance: number;
  activeMembers: number;
  blockedMembers: number;
}

const REFRESH_MS = 30_000;
/** Batas halaman saat menjumlah saldo; 1 halaman = 1000 profil. */
const MAX_BALANCE_PAGES = 50;

/** Awal hari ini menurut WIB (UTC+7 tetap, tanpa DST). */
function startOfTodayWib(): string {
  const day = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Jakarta' }).format(new Date());
  return new Date(`${day}T00:00:00+07:00`).toISOString();
}

async function countSubmissions(extra?: { status?: string; since?: string }): Promise<number> {
  let query = supabase.from('submissions').select('id', { count: 'exact', head: true });
  if (extra?.status) query = query.eq('status', extra.status);
  if (extra?.since) query = query.gte('created_at', extra.since);
  const { count, error } = await query;
  if (error) throw error;
  return count ?? 0;
}

async function countWithdrawals(status: string): Promise<number> {
  const { count, error } = await supabase
    .from('withdrawals')
    .select('id', { count: 'exact', head: true })
    .eq('status', status);
  if (error) throw error;
  return count ?? 0;
}

async function countProfiles(blocked?: boolean): Promise<number> {
  let query = supabase.from('profiles').select('id', { count: 'exact', head: true });
  if (blocked !== undefined) query = query.eq('blocked', blocked);
  const { count, error } = await query;
  if (error) throw error;
  return count ?? 0;
}

/** Jumlahkan profiles.balance lewat paginasi agar tidak terpotong batas baris PostgREST. */
async function sumBalances(): Promise<number> {
  let total = 0;
  for (let page = 0; page < MAX_BALANCE_PAGES; page += 1) {
    const { data, error } = await supabase
      .from('profiles')
      .select('balance')
      .range(page * 1000, page * 1000 + 999);
    if (error) throw error;
    const rows = (data ?? []) as Array<{ balance: number | null }>;
    total += rows.reduce((sum, row) => sum + Number(row.balance ?? 0), 0);
    if (rows.length < 1000) break;
  }
  return total;
}

export function AdminDashboardStats() {
  const reduce = useReducedMotion();
  const [stats, setStats] = useState<DashboardStats | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [updatedAt, setUpdatedAt] = useState<Date | null>(null);

  const loadStats = useCallback(async (silent = false) => {
    if (silent) setRefreshing(true);
    else setLoading(true);
    setError(null);
    try {
      const since = startOfTodayWib();
      const [pendingSubmissions, todaySubmissions, pendingWithdrawals, activeMembers, blockedMembers, totalBalance] =
        await Promise.all([
          countSubmissions({ status: 'pending' }),
          countSubmissions({ since }),
          countWithdrawals('Diproses Admin'),
          countProfiles(false),
          countProfiles(true),
          sumBalances(),
        ]);

      setStats({
        pendingSubmissions,
        todaySubmissions,
        pendingWithdrawals,
        totalBalance,
        activeMembers,
        blockedMembers,
      });
      setUpdatedAt(new Date());
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => {
    loadStats();
    const interval = setInterval(() => loadStats(true), REFRESH_MS);
    return () => clearInterval(interval);
  }, [loadStats]);

  if (loading && !stats) {
    return (
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3" aria-busy>
        <span className="sr-only">Memuat ringkasan…</span>
        {[0, 1, 2, 3, 4, 5].map((i) => (
          <Skeleton key={i} className="h-28 w-full" />
        ))}
      </div>
    );
  }

  if (error && !stats) {
    return (
      <div className="space-y-3">
        <p role="alert" className="flex items-center gap-2 rounded-card glass-tint-red p-4 text-sm font-medium text-danger">
          <AlertCircle className="size-4 shrink-0" aria-hidden />
          {error}
        </p>
        <Button
          type="button"
          variant="outline"
          size="sm"
          icon={<RefreshCw className="size-4" aria-hidden />}
          onClick={() => loadStats()}
        >
          Coba lagi
        </Button>
      </div>
    );
  }

  const cards = [
    {
      label: 'Setoran menunggu',
      value: String(stats?.pendingSubmissions ?? 0),
      hint: 'Status pending, perlu diperiksa admin',
      icon: Clock,
      href: '/admin/setoran',
    },
    {
      label: 'Setoran hari ini',
      value: String(stats?.todaySubmissions ?? 0),
      hint: 'Masuk sejak 00.00 WIB',
      icon: CalendarDays,
      href: '/admin/setoran',
    },
    {
      label: 'Penarikan menunggu',
      value: String(stats?.pendingWithdrawals ?? 0),
      hint: 'Status Diproses Admin',
      icon: Wallet,
      href: '/admin/penarikan',
    },
    {
      label: 'Total saldo member',
      value: formatRupiah(stats?.totalBalance ?? 0),
      hint: 'Jumlah seluruh profiles.balance',
      icon: Coins,
      href: '/admin/user',
    },
    {
      label: 'Member aktif',
      value: (stats?.activeMembers ?? 0).toLocaleString('id-ID'),
      hint: 'Profil yang tidak diblokir',
      icon: Users,
      href: '/admin/user',
    },
    {
      label: 'Member diblokir',
      value: (stats?.blockedMembers ?? 0).toLocaleString('id-ID'),
      hint: 'Profil dengan blocked = true',
      icon: UserX,
      href: '/admin/user',
    },
  ];

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <p className="text-xs text-ink-soft" aria-live="polite">
          {updatedAt ? `Diperbarui ${updatedAt.toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' })} WIB` : 'Memuat…'}
          {' · '}menyegarkan otomatis tiap 30 detik
        </p>
        <Button
          type="button"
          variant="outline"
          size="sm"
          loading={refreshing}
          icon={<RefreshCw className="size-4" aria-hidden />}
          onClick={() => loadStats(true)}
        >
          Segarkan
        </Button>
      </div>

      {error && (
        <p role="alert" className="flex items-center gap-2 rounded-card glass-tint-red p-4 text-sm font-medium text-danger">
          <AlertCircle className="size-4 shrink-0" aria-hidden />
          {error}
        </p>
      )}

      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {cards.map((card, idx) => {
          const Icon = card.icon;
          return (
            <motion.div
              key={card.label}
              initial={reduce ? false : { opacity: 0, y: 16 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ delay: Math.min(idx * 0.05, 0.3), duration: 0.4, ease: easeTide }}
            >
              <Link
                href={card.href}
                className="block h-full rounded-card focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[rgb(var(--focus))] focus-visible:ring-offset-2 focus-visible:ring-offset-bg"
              >
                <Card className="h-full transition-colors duration-300 ease-tide hover:border-trex-fern/50">
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0">
                      <p className="text-[11px] font-semibold uppercase tracking-[0.16em] text-ink-soft">{card.label}</p>
                      <p className="mt-2 break-words font-display text-2xl font-bold tabular-nums text-ink">{card.value}</p>
                      <p className="mt-1 text-xs text-ink-soft">{card.hint}</p>
                    </div>
                    <span
                      aria-hidden
                      className="grid size-10 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
                    >
                      <Icon className="size-5" />
                    </span>
                  </div>
                </Card>
              </Link>
            </motion.div>
          );
        })}
      </div>
    </div>
  );
}
