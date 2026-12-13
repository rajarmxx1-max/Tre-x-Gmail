'use client';

import { useEffect, useState } from 'react';
import { Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { useToast } from '@/components/ui/Toast';
import { adminApi } from '@/lib/admin-api';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';

export default function RoomHapusPage() {
  const toast = useToast();
  const [rooms, setRooms] = useState<{ label: string; is_open: boolean }[] | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function load() {
    const { data, error: err } = await supabase.from('storage_passwords').select('label,is_open').order('label');
    if (err) setError(toUserMessage(err));
    setRooms((data ?? []) as { label: string; is_open: boolean }[]);
  }

  useEffect(() => {
    load();
  }, []);

  async function remove(label: string) {
    if (!rooms) return;
    if (!window.confirm(`Hapus label room "${label}"? Setoran lama tetap ada.`)) return;
    setBusy(label);
    setError(null);
    try {
      const remaining = Object.fromEntries(rooms.filter((r) => r.label !== label).map((r) => [r.label, r.is_open]));
      await adminApi.saveRooms(remaining);
      toast('Label room dihapus.', 'ok');
      await load();
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusy(null);
    }
  }

  return (
    <div className="space-y-5">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <Trash2 className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Room Hapus</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Hapus label room yang tidak dipakai. Setoran lama tetap tersimpan di riwayat.
            </p>
          </div>
        </div>
      </header>
      {error && <p role="alert" className="text-sm font-medium text-trex-red-ink">{error}</p>}

      {rooms === null ? (
        <p className="text-ink-soft">Memuat room…</p>
      ) : rooms.length === 0 ? (
        <p className="rounded-[12px] border border-dashed border-line p-8 text-center text-ink-soft">Belum ada label room.</p>
      ) : (
        <ul className="divide-y divide-line overflow-hidden rounded-[12px] border border-line bg-surface">
          {rooms.map((r) => (
            <li key={r.label} className="flex items-center justify-between gap-3 p-4">
              <div>
                <p className="break-all font-mono text-sm text-ink">{r.label}</p>
                <p className="text-xs text-ink-soft">{r.is_open ? 'Terbuka' : 'Ditutup'}</p>
              </div>
              <Button type="button" size="sm" variant="danger" loading={busy === r.label} onClick={() => remove(r.label)}>
                Hapus
              </Button>
            </li>
          ))}
        </ul>
      )}
      <Card>
        <p className="text-sm text-ink-soft">Label dihapus dari daftar room. Pemetaan jenis room yang tersisa tidak berubah.</p>
      </Card>
    </div>
  );
}
