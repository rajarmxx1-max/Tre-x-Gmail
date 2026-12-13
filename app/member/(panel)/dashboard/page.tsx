'use client';

import { useCallback, useEffect, useState } from 'react';
import Link from 'next/link';
import { AlertCircle, ArrowRight, Clock, Layers, RefreshCw, ScanLine, Wallet } from 'lucide-react';
import { useRoleContext } from '@/components/guards/AccessGate';
import { PanelMotion } from '@/components/motion/PanelMotion';
import { Stagger, StaggerItem } from '@/components/motion/Stagger';
import { Reveal } from '@/components/motion/Reveal';
import { Button } from '@/components/ui/Button';
import { Skeleton } from '@/components/ui/Skeleton';
import { Footprints } from '@/components/brand/Icons';
import { formatDateTime, formatRupiah } from '@/lib/format';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';
import { statusLabel } from '@/components/member/RiwayatList';

type LastRow = {
  id: string;
  email: string;
  type: 'gmail' | 'captcha';
  status: string;
  created_at: string;
  price: number;
};

type Counts = { pending: number; process: number; batch: number };

const ROOMS = [
  {
    href: '/member/setor-khusus',
    label: 'Room Khusus',
    desc: 'Ambil Gmail dari stok admin, daftarkan, lalu setor daftar yang sama.',
    icon: Layers,
  },
  {
    href: '/member/setor-captcha',
    label: 'Room Captcha',
    desc: 'Setor daftar email untuk Room Captcha dengan harga dari admin.',
    icon: ScanLine,
  },
];

const TYPE_LABEL: Record<string, string> = { gmail: 'Room Khusus', captcha: 'Room Captcha' };

export default function DashboardPage() {
  const { profile } = useRoleContext();
  const [counts, setCounts] = useState<Counts | null>(null);
  const [last, setLast] = useState<LastRow | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) throw new Error('Sesi kamu tidak ditemukan. Muat ulang halaman lalu masuk lagi.');

      const countOf = (statuses: string[]) =>
        supabase
          .from('submissions')
          .select('id', { count: 'exact', head: true })
          .eq('user_id', user.id)
          .in('status', statuses);

      const [pending, process, batch, lastRes] = await Promise.all([
        countOf(['pending']),
        countOf(['tersedia', 'belum_distor', 'di_cek']),
        countOf(['selesai']),
        supabase
          .from('submissions')
          .select('id,email,type,status,created_at,price')
          .eq('user_id', user.id)
          .order('created_at', { ascending: false })
          .limit(1)
          .maybeSingle(),
      ]);

      if (pending.error) throw pending.error;
      if (process.error) throw process.error;
      if (batch.error) throw batch.error;
      if (lastRes.error) throw lastRes.error;

      setCounts({ pending: pending.count ?? 0, process: process.count ?? 0, batch: batch.count ?? 0 });
      setLast((lastRes.data as LastRow | null) ?? null);
    } catch (e) {
      setCounts(null);
      setLast(null);
      setError(toUserMessage(e));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const stats = [
    { label: 'Saldo', value: formatRupiah(profile?.balance ?? 0) },
    { label: 'Menunggu', value: String(counts?.pending ?? 0) },
    { label: 'Diproses', value: String(counts?.process ?? 0) },
    { label: 'Sudah masuk batch', value: String(counts?.batch ?? 0) },
  ];

  return (
    <PanelMotion className="space-y-8">
      <Reveal>
        <header className="rounded-card glass p-5 sm:p-6">
          <p className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.2em] text-ink-soft">
            <Footprints aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Beranda
          </p>
          <div className="mt-3 flex items-center gap-3">
            <span
              aria-hidden
              className="grid size-11 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Layers className="size-5" />
            </span>
            <h1 className="font-display text-3xl font-bold tracking-tight text-ink md:text-4xl">
              {profile?.username ? `Selamat datang, ${profile.username}` : 'Selamat datang di Tre-x Gmail'}
            </h1>
          </div>
          <p className="mt-3 max-w-xl leading-relaxed text-ink-soft">
            Ada dua room setoran: Room Khusus dan Room Captcha. Pilih room, kirim setoran, lalu pantau statusnya di
            Riwayat.
          </p>
        </header>
      </Reveal>

      {error && (
        <div role="alert" className="rounded-card glass-tint-red p-5">
          <p className="flex items-center gap-2 font-semibold text-danger">
            <AlertCircle aria-hidden className="size-4 shrink-0" />
            Ringkasan gagal dimuat
          </p>
          <p className="mt-1 text-sm text-ink-soft">{error}</p>
          <Button variant="outline" className="mt-4" onClick={load} icon={<RefreshCw className="size-4" />}>
            Coba lagi
          </Button>
        </div>
      )}

      <section aria-label="Ringkasan setoran">
        <Stagger className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {stats.map((s) => (
            <StaggerItem key={s.label}>
              <div className="rounded-card glass p-5">
                <p className="text-[11px] font-semibold uppercase tracking-[0.16em] text-ink-soft">{s.label}</p>
                {loading ? (
                  <Skeleton className="mt-3 h-7 w-24" />
                ) : (
                  <p className="mt-2 font-display text-2xl font-bold tabular-nums text-ink">{s.value}</p>
                )}
              </div>
            </StaggerItem>
          ))}
        </Stagger>
      </section>

      <section aria-labelledby="status-terakhir">
        <h2 id="status-terakhir" className="mb-4 font-display text-lg font-bold tracking-tight text-ink">
          Status setoran terakhir
        </h2>
        {loading ? (
          <Skeleton className="h-24 w-full" />
        ) : last ? (
          <div className="flex flex-wrap items-center justify-between gap-4 rounded-card glass p-5">
            <div className="min-w-0">
              <p className="break-all font-mono text-sm text-ink">{last.email}</p>
              <p className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-xs text-ink-soft">
                <span>{TYPE_LABEL[last.type] ?? last.type}</span>
                <span aria-hidden>·</span>
                <span className="inline-flex items-center gap-1.5">
                  <Clock aria-hidden className="size-3.5" />
                  {formatDateTime(last.created_at)}
                </span>
              </p>
            </div>
            <div className="flex items-center gap-3">
              <span className="inline-flex items-center rounded-full bg-trex-sage/20 px-3 py-1 text-xs font-semibold text-ink ring-1 ring-trex-sage/40">
                {statusLabel(last.status)}
              </span>
              <Link
                href="/member/riwayat"
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-btn px-2 text-sm font-semibold text-trex-forest hover:bg-trex-forest/10 dark:text-trex-lime"
              >
                Lihat riwayat
                <ArrowRight aria-hidden className="size-4" />
              </Link>
            </div>
          </div>
        ) : (
          <div className="rounded-card glass p-8 text-center">
            <Layers aria-hidden className="mx-auto size-10 text-ink-soft/60" />
            <p className="mt-4 font-semibold text-ink">Belum ada setoran</p>
            <p className="mt-1 text-sm text-ink-soft">Setoran pertamamu akan tampil di sini setelah dikirim.</p>
          </div>
        )}
      </section>

      <section aria-labelledby="aksi-cepat">
        <h2 id="aksi-cepat" className="mb-4 font-display text-lg font-bold tracking-tight text-ink">
          Mulai setor
        </h2>
        <Stagger className="grid gap-3 sm:grid-cols-2" delay={0.1}>
          {ROOMS.map((room) => {
            const Icon = room.icon;
            return (
              <StaggerItem key={room.href}>
                <Link
                  href={room.href}
                  className="group flex min-h-[96px] items-center gap-4 rounded-card glass glass-lift p-5 hover:border-trex-fern/50"
                >
                  <span
                    aria-hidden
                    className="grid size-12 shrink-0 place-items-center rounded-full bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
                  >
                    <Icon className="size-5" />
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block font-display font-bold text-ink">{room.label}</span>
                    <span className="mt-1 block text-sm leading-relaxed text-ink-soft">{room.desc}</span>
                  </span>
                  <ArrowRight
                    aria-hidden
                    className="size-5 shrink-0 text-trex-forest transition-transform duration-300 ease-tide group-hover:translate-x-1 dark:text-trex-lime"
                  />
                </Link>
              </StaggerItem>
            );
          })}
        </Stagger>

        <div className="mt-3 flex flex-wrap gap-2">
          <Link
            href="/member/saldo"
            className="inline-flex min-h-[44px] items-center gap-2 rounded-btn glass px-4 text-sm font-semibold text-ink hover:border-trex-fern/50"
          >
            <Wallet aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Tarik saldo
          </Link>
          <Link
            href="/member/cek-email"
            className="inline-flex min-h-[44px] items-center gap-2 rounded-btn glass px-4 text-sm font-semibold text-ink hover:border-trex-fern/50"
          >
            <ScanLine aria-hidden className="size-4 text-trex-forest dark:text-trex-lime" />
            Cek email dulu
          </Link>
        </div>
      </section>
    </PanelMotion>
  );
}
