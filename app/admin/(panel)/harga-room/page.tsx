'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { AlertCircle, CheckCircle2, Loader2, Save } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Footprints } from '@/components/brand/Icons';
import { fetchSettings } from '@/lib/settings';
import { toUserMessage } from '@/lib/rpc';
import { supabase } from '@/lib/supabase';
import { easeTide } from '@/lib/motion';

type Form = {
  roomCaptchaOpen: boolean;
  captchaPrice: number;
  roomGenerateOpen: boolean;
  generatePrice: number;
};

const DEFAULT_FORM: Form = {
  roomCaptchaOpen: true,
  captchaPrice: 1000,
  roomGenerateOpen: true,
  generatePrice: 1500,
};

const INPUT =
  'mt-1 min-h-[44px] w-full rounded-[10px] border border-line bg-surface px-3 text-sm tabular-nums text-ink focus:border-trex-fern focus:ring-2 focus:ring-trex-fern/30 focus:outline-none';

/** Harga dan buka/tutup room. Menulis kunci yang sama dengan yang dibaca database. */
export default function HargaRoomPage() {
  const [form, setForm] = useState<Form>(DEFAULT_FORM);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const s = await fetchSettings();
      setForm({
        roomCaptchaOpen: s.roomCaptchaOpen,
        captchaPrice: s.captchaPrice,
        roomGenerateOpen: s.roomKhususOpen,
        generatePrice: s.khususPrice,
      });
    } catch (e) {
      setError(toUserMessage(e) || 'Gagal memuat pengaturan room');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  async function save() {
    setSaving(true);
    setError(null);
    setSuccess(null);
    try {
      // Hanya kirim kunci yang dipakai database: roomGenerateOpen dan generatePrice (Room Khusus).
      const patch = {
        roomCaptchaOpen: form.roomCaptchaOpen,
        captchaPrice: Number(form.captchaPrice),
        roomGenerateOpen: form.roomGenerateOpen,
        generatePrice: Number(form.generatePrice),
      };
      const { error: err } = await supabase.rpc('save_settings', { p_patch: patch });
      if (err) throw err;
      setSuccess('Harga dan status room berhasil disimpan.');
      window.setTimeout(() => setSuccess(null), 3000);
    } catch (e) {
      setError(toUserMessage(e) || 'Gagal menyimpan harga dan room');
    } finally {
      setSaving(false);
    }
  }

  return (
    <motion.div initial={{ opacity: 0, y: 16 }} animate={{ opacity: 1, y: 0 }} transition={{ ease: easeTide }} className="space-y-6">
      <header className="glass rounded-card p-5 sm:p-6">
        <div className="flex items-start gap-4">
          <span
            aria-hidden
            className="grid size-12 shrink-0 place-items-center rounded-btn bg-trex-forest/10 text-trex-forest dark:bg-trex-lime/15 dark:text-trex-lime"
          >
            <Footprints className="size-6" />
          </span>
          <div className="min-w-0">
            <h1 className="font-display text-2xl font-bold tracking-tight text-ink sm:text-3xl">Harga dan Room</h1>
            <p className="mt-1 max-w-2xl text-sm text-ink-soft">
              Atur harga per email dan buka atau tutup room. Perubahan langsung dipakai saat member mengirim setoran.
            </p>
          </div>
        </div>
      </header>

      {error && (
        <div role="alert" className="flex items-start gap-3 rounded-card glass-tint-red p-4">
          <AlertCircle className="mt-0.5 size-5 shrink-0 text-danger" aria-hidden />
          <p className="text-sm text-danger">{error}</p>
        </div>
      )}
      {success && (
        <div role="status" className="flex items-start gap-3 rounded-card glass-tint-green p-4">
          <CheckCircle2 className="mt-0.5 size-5 shrink-0 text-trex-forest dark:text-trex-lime" aria-hidden />
          <p className="text-sm text-ink">{success}</p>
        </div>
      )}

      {loading ? (
        <div role="status" className="flex justify-center py-12">
          <Loader2 className="size-6 animate-spin text-trex-forest dark:text-trex-lime" aria-hidden />
          <span className="sr-only">Memuat pengaturan room</span>
        </div>
      ) : (
        <div className="grid gap-6 md:grid-cols-2">
          <Card className="space-y-4">
            <div>
              <h2 className="font-display text-xl font-bold text-ink">Room Captcha</h2>
              <p className="mt-1 text-sm text-ink-soft">Room utama dengan harga per email.</p>
            </div>
            <label className="flex min-h-[44px] cursor-pointer items-center gap-3">
              <input
                type="checkbox"
                checked={form.roomCaptchaOpen}
                onChange={(e) => setForm((f) => ({ ...f, roomCaptchaOpen: e.target.checked }))}
                className="size-4 rounded accent-trex-forest"
              />
              <span className="text-sm text-ink">Room Captcha dibuka</span>
            </label>
            <div>
              <label htmlFor="harga-captcha" className="text-sm font-medium text-ink-soft">
                Harga per email (Rp)
              </label>
              <input
                id="harga-captcha"
                type="number"
                min={0}
                max={100000}
                value={form.captchaPrice}
                onChange={(e) => setForm((f) => ({ ...f, captchaPrice: Number(e.target.value) }))}
                className={INPUT}
              />
            </div>
          </Card>

          <Card className="space-y-4">
            <div>
              <h2 className="font-display text-xl font-bold text-ink">Room Khusus</h2>
              <p className="mt-1 text-sm text-ink-soft">
                Disimpan sebagai generatePrice dan roomGenerateOpen, kunci yang dibaca database.
              </p>
            </div>
            <label className="flex min-h-[44px] cursor-pointer items-center gap-3">
              <input
                type="checkbox"
                checked={form.roomGenerateOpen}
                onChange={(e) => setForm((f) => ({ ...f, roomGenerateOpen: e.target.checked }))}
                className="size-4 rounded accent-trex-forest"
              />
              <span className="text-sm text-ink">Room Khusus dibuka</span>
            </label>
            <div>
              <label htmlFor="harga-khusus" className="text-sm font-medium text-ink-soft">
                Harga per email (Rp)
              </label>
              <input
                id="harga-khusus"
                type="number"
                min={0}
                max={100000}
                value={form.generatePrice}
                onChange={(e) => setForm((f) => ({ ...f, generatePrice: Number(e.target.value) }))}
                className={INPUT}
              />
            </div>
          </Card>
        </div>
      )}

      <div className="flex justify-end">
        <Button type="button" onClick={save} loading={saving} disabled={loading} icon={<Save className="size-4" aria-hidden />}>
          Simpan harga dan room
        </Button>
      </div>
    </motion.div>
  );
}
