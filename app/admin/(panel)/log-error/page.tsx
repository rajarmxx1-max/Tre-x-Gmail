'use client';

import { useCallback, useEffect, useState } from 'react';
import { Bug } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { adminApi, type AdminErrorLog } from '@/lib/admin-api';
import { formatDateTime } from '@/lib/format';
import { toUserMessage } from '@/lib/rpc';

export default function AdminLogErrorPage() {
  const [rows, setRows] = useState<AdminErrorLog[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      const data = await adminApi.listErrors(30);
      setRows(Array.isArray(data) ? data : []);
      setError(null);
    } catch (e) {
      setError(toUserMessage(e));
      setRows([]);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  return (
    <div className="space-y-5">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div className="flex min-w-0 items-start gap-4">
            <span
              aria-hidden
              className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
            >
              <Bug className="size-6" />
            </span>
            <div className="min-w-0">
              <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Log Error</h1>
              <p className="mt-1 max-w-2xl text-sm text-ink-soft">
                Lihat error terbaru dari aplikasi beserta jejak dan konteksnya.
              </p>
            </div>
          </div>
          <Button type="button" variant="outline" onClick={load}>
            Muat ulang
          </Button>
        </div>
      </header>
      {error && (
        <p role="alert" className="text-sm font-medium text-trex-red-ink">
          {error}
        </p>
      )}

      {rows === null ? (
        <p className="text-ink-soft">Memuat log…</p>
      ) : rows.length === 0 ? (
        <p className="rounded-[12px] border border-dashed border-line p-8 text-center text-ink-soft">
          Belum ada error tercatat.
        </p>
      ) : (
        <ul className="space-y-3">
          {rows.map((log) => (
            <li key={log.id}>
              <Card className="space-y-3 p-5">
                <div className="flex flex-wrap items-start justify-between gap-2">
                  <p className="break-words font-semibold text-ink">{log.message}</p>
                  <span className="text-xs text-ink-soft">{formatDateTime(log.created_at)}</span>
                </div>
                {log.stack && (
                  <pre className="max-h-40 overflow-auto rounded-[8px] bg-bg p-3 text-xs text-ink-soft">{log.stack}</pre>
                )}
                {log.context != null && (
                  <pre className="max-h-32 overflow-auto rounded-[8px] bg-bg p-3 text-xs text-ink-soft">
                    {JSON.stringify(log.context, null, 2)}
                  </pre>
                )}
              </Card>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
