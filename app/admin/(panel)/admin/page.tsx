'use client';

import { useCallback, useEffect, useState } from 'react';
import { ShieldCheck } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { useToast } from '@/components/ui/Toast';
import { adminApi, type AdminRow } from '@/lib/admin-api';
import { api, toUserMessage } from '@/lib/rpc';
import { formatDate } from '@/lib/format';
import { supabase } from '@/lib/supabase';

export default function AdminManagementPage() {
  const toast = useToast();
  const [rows, setRows] = useState<AdminRow[] | null>(null);
  const [superAdmin, setSuperAdmin] = useState(false);
  const [uid, setUid] = useState('');
  const [email, setEmail] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    const [list, sa] = await Promise.all([
      supabase.from('admins').select('uid,email,role,is_active,created_at').order('created_at'),
      api.isSuperAdmin(),
    ]);
    if (list.error) setError(toUserMessage(list.error));
    setRows((list.data ?? []) as AdminRow[]);
    setSuperAdmin(!!sa);
  }, []);

  useEffect(() => {
    load().catch((e) => setError(toUserMessage(e)));
  }, [load]);

  async function run(label: string, fn: () => Promise<unknown>) {
    setBusy(true);
    setError(null);
    try {
      await fn();
      toast(label, 'ok');
      await load();
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function add() {
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(uid.trim())) {
      return setError('UID harus berupa UUID akun Supabase Auth.');
    }
    await run('Admin ditambahkan.', () => adminApi.addAdmin(uid.trim(), email.trim()));
    setUid('');
    setEmail('');
  }

  return (
    <div className="space-y-5">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <ShieldCheck className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Admin</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Kelola daftar admin beserta hak aksesnya di panel Tre-x Gmail.
            </p>
          </div>
        </div>
      </header>
      {!superAdmin && <p className="text-sm text-ink-soft">Hanya Super Admin yang bisa menambah atau menghapus admin.</p>}
      {error && <p role="alert" className="text-sm font-medium text-trex-red-ink">{error}</p>}

      {superAdmin && (
        <Card className="grid gap-3 sm:grid-cols-[1fr_1fr_auto]">
          <label className="space-y-1 text-sm font-medium text-ink">UID Supabase Auth
            <input value={uid} onChange={(e) => setUid(e.target.value)} className="mt-1 h-11 w-full rounded-[10px] border border-line bg-surface px-3 font-mono text-sm text-ink" />
          </label>
          <label className="space-y-1 text-sm font-medium text-ink">Email
            <input value={email} onChange={(e) => setEmail(e.target.value)} className="mt-1 h-11 w-full rounded-[10px] border border-line bg-surface px-3 text-ink" />
          </label>
          <Button type="button" className="self-end" disabled={busy} onClick={add}>Tambah admin</Button>
        </Card>
      )}

      {rows === null ? (
        <p className="text-ink-soft">Memuat admin…</p>
      ) : (
        <ul className="divide-y divide-line overflow-hidden rounded-[12px] border border-line bg-surface">
          {rows.map((a) => (
            <li key={a.uid} className="flex flex-wrap items-center justify-between gap-2 p-4">
              <div className="min-w-0">
                <p className="break-all font-semibold text-ink">{a.email || a.uid}</p>
                <p className="text-xs text-ink-soft">{a.role} · ditambahkan {formatDate(a.created_at)} · {a.is_active ? 'aktif' : 'nonaktif'}</p>
              </div>
              {superAdmin && (
                <div className="flex gap-2">
                  {a.role !== 'super_admin' && (
                    <>
                      <Button type="button" size="sm" variant="outline" disabled={busy} onClick={() => run('Status admin diubah.', () => adminApi.setAdminActive(a.uid, !a.is_active))}>
                        {a.is_active ? 'Nonaktifkan' : 'Aktifkan'}
                      </Button>
                      <Button type="button" size="sm" variant="danger" disabled={busy} onClick={() => window.confirm('Hapus admin ini?') && run('Admin dihapus.', () => adminApi.removeAdmins([a.uid]))}>Hapus</Button>
                    </>
                  )}
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
