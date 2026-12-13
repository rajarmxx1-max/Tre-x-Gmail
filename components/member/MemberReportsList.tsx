'use client';

import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { AlertCircle, CheckCircle2, MessageSquare, RefreshCw, Send } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { memberApi, type Report } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { easeTide } from '@/lib/motion';
import { formatDateTime, wibLabel } from '@/lib/format';
import { useRoleContext } from '@/components/guards/AccessGate';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Skeleton } from '@/components/ui/Skeleton';

const STATUS: Record<string, { label: string; cls: string }> = {
  baru: { label: 'Baru', cls: 'bg-trex-sage/20 text-ink ring-1 ring-trex-sage/40' },
  dibalas: { label: 'Dibalas', cls: 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35' },
  selesai: { label: 'Selesai', cls: 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35' },
};

const COLS = 'id,subject,message,status,admin_reply,replied_at,created_at';

/** Laporan member: daftar dari tabel reports (RLS: pemilik saja), kirim lewat RPC submit_report. */
export function MemberReportsList() {
  const { profile } = useRoleContext();
  const reduce = useReducedMotion();

  const [rows, setRows] = useState<Report[] | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);

  const [open, setOpen] = useState(false);
  const [subject, setSubject] = useState('');
  const [message, setMessage] = useState('');
  const [touched, setTouched] = useState(false);
  const [sending, setSending] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);
  const [sent, setSent] = useState(false);

  const userId = profile?.id ?? null;

  const load = useCallback(async () => {
    if (!userId) return;
    setLoadError(null);
    const { data, error } = await supabase
      .from('reports')
      .select(COLS)
      .eq('user_id', userId)
      .order('created_at', { ascending: false })
      .limit(50);
    if (error) {
      setLoadError(toUserMessage(error));
      return;
    }
    setRows((data ?? []) as Report[]);
  }, [userId]);

  useEffect(() => {
    load();
  }, [load]);

  const subjectError = subject.trim().length === 0 ? 'Judul laporan wajib diisi.' : subject.trim().length > 160 ? 'Judul maksimal 160 karakter.' : undefined;
  const messageError = message.trim().length === 0 ? 'Isi laporan wajib diisi.' : message.trim().length > 10000 ? 'Isi laporan maksimal 10.000 karakter.' : undefined;

  async function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setTouched(true);
    setFormError(null);
    if (subjectError || messageError || sending) return;

    setSending(true);
    try {
      await memberApi.submitReport(subject.trim(), message.trim(), wibLabel());
      setSent(true);
      setSubject('');
      setMessage('');
      setTouched(false);
      setOpen(false);
      await load();
    } catch (err) {
      setFormError(toUserMessage(err));
    } finally {
      setSending(false);
    }
  }

  if (rows === null && !loadError) {
    return (
      <div className="space-y-3" aria-busy="true">
        <Skeleton className="h-12" />
        <Skeleton className="h-28" />
        <Skeleton className="h-28" />
      </div>
    );
  }

  return (
    <div className="space-y-5">
      {loadError && (
        <div role="alert" className="flex flex-wrap items-center justify-between gap-3 rounded-[12px] border border-trex-blush-line bg-trex-blush p-3">
          <p className="flex items-center gap-2 text-sm font-medium text-danger">
            <AlertCircle className="size-4 shrink-0" aria-hidden />
            {loadError}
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
      )}

      {sent && (
        <div role="status" className="flex items-start gap-2 rounded-[12px] border border-trex-forest/30 bg-trex-forest/10 p-3">
          <CheckCircle2 className="mt-0.5 size-4 shrink-0 text-trex-deep dark:text-trex-lime" aria-hidden />
          <span className="text-sm font-medium text-ink">Laporan terkirim. Balasan admin muncul di daftar bawah.</span>
        </div>
      )}

      {open ? (
        <form onSubmit={submit} noValidate className="space-y-4 rounded-card glass p-5">
          <h2 className="font-display text-base font-bold tracking-tight text-ink">Buat laporan baru</h2>

          <Input
            label="Judul laporan"
            value={subject}
            onChange={(e) => setSubject(e.target.value)}
            onBlur={() => setTouched(true)}
            error={touched ? subjectError : undefined}
            placeholder="Ringkasan singkat masalah"
            maxLength={160}
            required
          />

          <div className="flex flex-col gap-1.5">
            <label htmlFor="laporan-isi" className="text-sm font-semibold text-ink">
              Isi laporan
            </label>
            <textarea
              id="laporan-isi"
              value={message}
              onChange={(e) => setMessage(e.target.value)}
              onBlur={() => setTouched(true)}
              rows={5}
              maxLength={10000}
              placeholder="Jelaskan masalah, sertakan tanggal dan bukti bila ada."
              aria-invalid={touched && !!messageError}
              className="w-full rounded-input border border-line bg-surface p-3 text-[15px] text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none"
            />
            <p className={`text-sm ${touched && messageError ? 'font-medium text-danger' : 'text-ink-soft'}`}>
              {touched && messageError ? messageError : `${message.length}/10.000 karakter`}
            </p>
          </div>

          {formError && (
            <p role="alert" className="text-sm font-medium text-danger">
              {formError}
            </p>
          )}

          <div className="flex flex-col gap-3 sm:flex-row">
            <Button variant="outline" onClick={() => setOpen(false)} disabled={sending} className="flex-1">
              Batal
            </Button>
            <Button type="submit" loading={sending} disabled={sending} icon={<Send className="size-4" />} className="flex-1">
              Kirim laporan
            </Button>
          </div>
        </form>
      ) : (
        <Button onClick={() => setOpen(true)} icon={<MessageSquare className="size-4" />}>
          Buat laporan baru
        </Button>
      )}

      {rows && rows.length > 0 ? (
        <ul className="space-y-3">
          {rows.map((r, index) => {
            const badge = STATUS[r.status] ?? { label: r.status, cls: 'glass text-ink' };
            return (
              <motion.li
                key={r.id}
                initial={reduce ? false : { opacity: 0, y: 12 }}
                animate={{ opacity: 1, y: 0 }}
                transition={reduce ? { duration: 0 } : { duration: 0.4, delay: Math.min(index, 8) * 0.04, ease: easeTide }}
                className="rounded-card glass p-4"
              >
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <h3 className="min-w-0 font-semibold text-ink">{r.subject}</h3>
                  <span className={`inline-flex rounded-full px-2.5 py-1 text-xs font-semibold ${badge.cls}`}>{badge.label}</span>
                </div>
                <p className="mt-2 whitespace-pre-line text-sm text-ink-soft">{r.message}</p>
                <p className="mt-2 text-sm text-ink-soft">Dikirim {formatDateTime(r.created_at)}</p>

                {r.admin_reply && (
                  <div className="mt-3 rounded-[12px] border-l-2 border-trex-forest bg-trex-forest/5 p-3">
                    <p className="text-xs font-bold uppercase tracking-wide text-ink-soft">Balasan admin</p>
                    <p className="mt-1 whitespace-pre-line text-sm text-ink">{r.admin_reply}</p>
                    {r.replied_at && <p className="mt-2 text-sm text-ink-soft">{formatDateTime(r.replied_at)}</p>}
                  </div>
                )}
              </motion.li>
            );
          })}
        </ul>
      ) : (
        <p className="rounded-card glass p-6 text-sm text-ink-soft">
          Belum ada laporan. Buat laporan bila ada kendala setoran atau saldo.
        </p>
      )}
    </div>
  );
}
