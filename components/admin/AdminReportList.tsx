'use client';

import { useCallback, useEffect, useState } from 'react';
import { Loader2 } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { supabase } from '@/lib/supabase';
import { adminApi } from '@/lib/admin-api';
import { toUserMessage } from '@/lib/rpc';
import { formatDateTime, wibLabel } from '@/lib/format';

type Report = {
  id: string;
  user_email: string;
  username: string;
  subject: string;
  message: string;
  status: string;
  admin_reply: string | null;
  replied_at: string | null;
  created_at: string;
};

const LIMIT = 30;
const STATUS_LABEL: Record<string, string> = {
  baru: 'Baru',
  dibalas: 'Sudah dibalas',
};

const STATUS_CLASS: Record<string, string> = {
  baru: 'bg-trex-sage/20 text-trex-deep dark:text-trex-sage',
  dibalas: 'bg-trex-forest/10 text-trex-deep dark:bg-trex-lime/15 dark:text-trex-lime',
};

/**
 * Daftar laporan member untuk admin.
 * Membaca tabel reports (kebijakan RLS mengizinkan admin) dan membalas lewat reply_report.
 */
export function AdminReportList() {
  const [rows, setRows] = useState<Report[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [filter, setFilter] = useState<'semua' | 'baru' | 'dibalas'>('semua');

  const [openId, setOpenId] = useState<string | null>(null);
  const [replyText, setReplyText] = useState('');
  const [busyId, setBusyId] = useState<string | null>(null);
  const [replyError, setReplyError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    let query = supabase
      .from('reports')
      .select('id,user_email,username,subject,message,status,admin_reply,replied_at,created_at')
      .order('created_at', { ascending: false })
      .limit(LIMIT);
    if (filter !== 'semua') query = query.eq('status', filter);

    const { data, error: err } = await query;
    if (err) {
      setError(toUserMessage(err));
      setRows([]);
    } else {
      setRows((data ?? []) as Report[]);
    }
    setLoading(false);
  }, [filter]);

  useEffect(() => {
    void load();
  }, [load]);

  function openReply(row: Report) {
    setOpenId(row.id);
    setReplyText(row.admin_reply ?? '');
    setReplyError(null);
  }

  async function send(row: Report) {
    const text = replyText.trim();
    setReplyError(null);
    if (text.length === 0) {
      setReplyError('Balasan tidak boleh kosong.');
      return;
    }
    setBusyId(row.id);
    try {
      await adminApi.replyReport(row.id, text, wibLabel());
      setRows((list) =>
        list.map((r) =>
          r.id === row.id ? { ...r, admin_reply: text, status: 'dibalas', replied_at: new Date().toISOString() } : r,
        ),
      );
      setOpenId(null);
      setReplyText('');
    } catch (e) {
      setReplyError(toUserMessage(e));
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end gap-4">
        <div>
          <label htmlFor="admin-report-filter" className="mb-2 block text-xs font-semibold text-ink">
            Status
          </label>
          <select
            id="admin-report-filter"
            value={filter}
            onChange={(e) => setFilter(e.target.value as 'semua' | 'baru' | 'dibalas')}
            className="min-h-[44px] rounded-input glass-strong px-3 text-sm text-ink outline-none focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.4)]"
          >
            <option value="semua">Semua</option>
            <option value="baru">Belum dibalas</option>
            <option value="dibalas">Sudah dibalas</option>
          </select>
        </div>
      </div>

      {error && (
        <p role="alert" className="rounded-card glass-tint-red p-4 text-sm font-medium text-danger">
          {error}
        </p>
      )}

      {loading ? (
        <div className="flex justify-center py-12">
          <Loader2 className="size-6 animate-spin text-trex-forest dark:text-trex-lime" aria-label="Memuat laporan" />
        </div>
      ) : rows.length === 0 ? (
        <Card>
          <p className="text-center text-sm text-ink-soft">Tidak ada laporan ditemukan.</p>
        </Card>
      ) : (
        <ul className="space-y-3">
          {rows.map((row) => (
            <li key={row.id}>
              <Card className="space-y-3">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="min-w-0">
                    <h2 className="font-display text-base font-bold text-ink">{row.subject}</h2>
                    <p className="mt-0.5 break-all text-xs text-ink-soft">
                      {row.username || 'Tanpa username'} · {row.user_email} · {formatDateTime(row.created_at)}
                    </p>
                  </div>
                  <span
                    className={`shrink-0 rounded-full px-2.5 py-1 text-xs font-semibold ${
                      STATUS_CLASS[row.status] ?? 'bg-trex-sage/20 text-trex-deep dark:text-trex-sage'
                    }`}
                  >
                    {STATUS_LABEL[row.status] ?? row.status}
                  </span>
                </div>

                <p className="whitespace-pre-wrap break-words text-sm text-ink">{row.message}</p>

                {row.admin_reply && openId !== row.id && (
                  <div className="rounded-input bg-trex-forest/5 p-3">
                    <p className="text-xs font-semibold text-ink-soft">
                      Balasan admin · {formatDateTime(row.replied_at)}
                    </p>
                    <p className="mt-1 whitespace-pre-wrap break-words text-sm text-ink">{row.admin_reply}</p>
                  </div>
                )}

                {openId === row.id ? (
                  <div className="space-y-2">
                    <label htmlFor={`reply-${row.id}`} className="block text-sm font-semibold text-ink">
                      Balasan
                    </label>
                    <textarea
                      id={`reply-${row.id}`}
                      rows={4}
                      maxLength={2000}
                      value={replyText}
                      onChange={(e) => setReplyText(e.target.value)}
                      className="w-full resize-y rounded-input glass-strong p-3 text-sm text-ink outline-none transition-[border-color,box-shadow] duration-300 ease-tide focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.45)]"
                    />
                    {replyError && (
                      <p role="alert" className="text-sm font-medium text-danger">
                        {replyError}
                      </p>
                    )}
                    <div className="flex flex-wrap gap-2">
                      <Button size="sm" loading={busyId === row.id} onClick={() => send(row)}>
                        Kirim balasan
                      </Button>
                      <Button
                        size="sm"
                        variant="ghost"
                        onClick={() => {
                          setOpenId(null);
                          setReplyError(null);
                        }}
                      >
                        Batal
                      </Button>
                    </div>
                  </div>
                ) : (
                  <Button size="sm" variant="outline" onClick={() => openReply(row)}>
                    {row.admin_reply ? 'Ubah balasan' : 'Balas'}
                  </Button>
                )}
              </Card>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
