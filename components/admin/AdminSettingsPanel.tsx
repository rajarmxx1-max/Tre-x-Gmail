'use client';

import { useCallback, useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Save, AlertCircle, CheckCircle2, Loader2 } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { toUserMessage } from '@/lib/rpc';
import { easeTide } from '@/lib/motion';

interface AppSettings {
  webName?: string;
  captchaPrice?: number;
  // Kunci yang dibaca database: generatePrice / roomGenerateOpen (bukan khususPrice / roomKhususOpen).
  generatePrice?: number;
  khususPrice?: number;
  generatorEnabled?: boolean;
  stockReturnMinutes?: number;
  roomGenerateOpen?: boolean;
  roomKhususOpen?: boolean;
  roomCaptchaOpen?: boolean;
  withdrawOpen?: boolean;
  communityOpen?: boolean;
  submissionScheduleEnabled?: boolean;
  maintenanceMode?: boolean;
  maintenanceMessage?: string;
  announcementEnabled?: boolean;
  announcementText?: string;
  leaderboardLimit?: number;
  minWithdraw?: number;
  referralBonus?: number;
  referralTarget?: number;
  referralMinAccepted?: number;
  supportLabel?: string;
  waChannelUrl?: string;
  [key: string]: unknown;
}

const INPUT =
  'mt-1 min-h-[44px] w-full rounded-[10px] border border-line bg-surface px-3 text-sm text-ink focus:border-trex-fern focus:ring-2 focus:ring-trex-fern/30 focus:outline-none';
const PANEL = 'rounded-card glass p-6';

export function AdminSettingsPanel() {
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);
  const [formData, setFormData] = useState<AppSettings>({});

  const fetchSettings = useCallback(async () => {
    try {
      setLoading(true);
      const { data, error: err } = await supabase.from('app_settings').select('data').eq('id', 'global').single();
      if (err) throw err;

      const appSettings = ((data?.data as AppSettings | null) ?? {}) as AppSettings;
      // Baca nilai awal dari kunci yang benar; kunci lama hanya dipakai sebagai cadangan.
      const normalised: AppSettings = {
        ...appSettings,
        roomGenerateOpen: (appSettings.roomGenerateOpen ?? appSettings.roomKhususOpen ?? true) as boolean,
        generatePrice: Number(appSettings.generatePrice ?? appSettings.khususPrice ?? 1500),
      };
      delete normalised.roomKhususOpen;
      delete normalised.khususPrice;

      setFormData(normalised);
      setError(null);
    } catch (err) {
      setError(toUserMessage(err) || 'Gagal memuat pengaturan');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchSettings();
  }, [fetchSettings]);

  const handleChange = (key: string, value: unknown) => {
    setFormData((prev) => ({ ...prev, [key]: value }));
  };

  const handleSave = async () => {
    try {
      setSaving(true);
      setError(null);
      setSuccess(null);

      // Kirim seluruh objek yang sudah dibaca supaya kunci lain (passwordRooms, dsb.) tetap utuh.
      // save_settings menggabungkan patch (data || patch), jadi tidak ada kunci yang hilang.
      const patch: AppSettings = {
        ...formData,
        roomGenerateOpen: formData.roomGenerateOpen ?? true,
        generatePrice: Number(formData.generatePrice ?? 0),
      };

      const { error: err } = await supabase.rpc('save_settings', { p_patch: patch });
      if (err) throw err;

      setSuccess('Pengaturan berhasil disimpan');
      window.setTimeout(() => setSuccess(null), 3000);
    } catch (err) {
      setError(toUserMessage(err) || 'Gagal menyimpan pengaturan');
    } finally {
      setSaving(false);
    }
  };

  if (loading) {
    return (
      <div className="flex justify-center py-12">
        <Loader2 className="h-6 w-6 animate-spin text-trex-forest" />
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ ease: easeTide }} className="space-y-6">
      {error && (
        <div role="alert" className="flex items-start gap-3 rounded-card glass-tint-red p-4">
          <AlertCircle className="mt-0.5 h-5 w-5 flex-shrink-0 text-danger" />
          <p className="text-sm text-danger">{error}</p>
        </div>
      )}

      {success && (
        <div role="status" className="flex items-start gap-3 rounded-card glass-tint-green p-4">
          <CheckCircle2 className="mt-0.5 h-5 w-5 flex-shrink-0 text-trex-forest" />
          <p className="text-sm text-ink">{success}</p>
        </div>
      )}

      {/* General Settings */}
      <div className={PANEL}>
        <h3 className="mb-4 font-display font-bold text-ink">Pengaturan Umum</h3>
        <div className="space-y-4">
          <div>
            <label htmlFor="set-webName" className="text-sm font-medium text-ink-soft">
              Nama Website
            </label>
            <input
              id="set-webName"
              type="text"
              value={formData.webName || ''}
              onChange={(e) => handleChange('webName', e.target.value)}
              className={INPUT}
              placeholder="Tre-x Gmail"
            />
          </div>

          <div>
            <label htmlFor="set-supportLabel" className="text-sm font-medium text-ink-soft">
              Label Tombol Bantuan
            </label>
            <input
              id="set-supportLabel"
              type="text"
              value={formData.supportLabel || ''}
              onChange={(e) => handleChange('supportLabel', e.target.value)}
              className={INPUT}
              placeholder="Bantuan"
            />
          </div>

          <div>
            <label htmlFor="set-waChannelUrl" className="text-sm font-medium text-ink-soft">
              URL Saluran WhatsApp
            </label>
            <input
              id="set-waChannelUrl"
              type="url"
              value={formData.waChannelUrl || ''}
              onChange={(e) => handleChange('waChannelUrl', e.target.value)}
              className={INPUT}
              placeholder="https://whatsapp.com/channel/..."
            />
          </div>
        </div>
      </div>

      {/* Pricing */}
      <div className={PANEL}>
        <h3 className="mb-4 font-display font-bold text-ink">Harga Setoran</h3>
        <div className="grid gap-4 md:grid-cols-2">
          <div>
            <label htmlFor="set-captchaPrice" className="text-sm font-medium text-ink-soft">
              Harga Captcha
            </label>
            <input
              id="set-captchaPrice"
              type="number"
              min={0}
              max={100000}
              value={formData.captchaPrice ?? 0}
              onChange={(e) => handleChange('captchaPrice', Number(e.target.value))}
              className={INPUT}
            />
          </div>

          <div>
            <label htmlFor="set-generatePrice" className="text-sm font-medium text-ink-soft">
              Harga Room Khusus
            </label>
            <input
              id="set-generatePrice"
              type="number"
              min={0}
              max={100000}
              value={formData.generatePrice ?? 0}
              onChange={(e) => handleChange('generatePrice', Number(e.target.value))}
              className={INPUT}
            />
            <p className="mt-1 text-xs text-ink-soft">Disimpan sebagai generatePrice, kunci yang dibaca database.</p>
          </div>
        </div>
      </div>

      {/* Room Status */}
      <div className={PANEL}>
        <h3 className="mb-4 font-display font-bold text-ink">Status Room</h3>
        <div className="space-y-3">
          <label className="flex min-h-[44px] cursor-pointer items-center gap-3">
            <input
              type="checkbox"
              checked={formData.roomGenerateOpen ?? true}
              onChange={(e) => handleChange('roomGenerateOpen', e.target.checked)}
              className="size-4 rounded accent-trex-forest"
            />
            <span className="text-sm text-ink">Room Khusus Buka</span>
          </label>

          <label className="flex min-h-[44px] cursor-pointer items-center gap-3">
            <input
              type="checkbox"
              checked={formData.roomCaptchaOpen ?? true}
              onChange={(e) => handleChange('roomCaptchaOpen', e.target.checked)}
              className="size-4 rounded accent-trex-forest"
            />
            <span className="text-sm text-ink">Room Captcha Buka</span>
          </label>

          <label className="flex min-h-[44px] cursor-pointer items-center gap-3">
            <input
              type="checkbox"
              checked={formData.withdrawOpen ?? true}
              onChange={(e) => handleChange('withdrawOpen', e.target.checked)}
              className="size-4 rounded accent-trex-forest"
            />
            <span className="text-sm text-ink">Penarikan Buka</span>
          </label>

          <label className="flex min-h-[44px] cursor-pointer items-center gap-3">
            <input
              type="checkbox"
              checked={formData.communityOpen ?? true}
              onChange={(e) => handleChange('communityOpen', e.target.checked)}
              className="size-4 rounded accent-trex-forest"
            />
            <span className="text-sm text-ink">Komunitas Buka</span>
          </label>
        </div>
      </div>

      {/* Withdrawal Settings */}
      <div className={PANEL}>
        <h3 className="mb-4 font-display font-bold text-ink">Pengaturan Penarikan</h3>
        <div>
          <label htmlFor="set-minWithdraw" className="text-sm font-medium text-ink-soft">
            Minimum Penarikan (Rp)
          </label>
          <input
            id="set-minWithdraw"
            type="number"
            min={0}
            value={formData.minWithdraw ?? 1000}
            onChange={(e) => handleChange('minWithdraw', Number(e.target.value))}
            className={INPUT}
          />
        </div>
      </div>

      {/* Referral Settings */}
      <div className={PANEL}>
        <h3 className="mb-4 font-display font-bold text-ink">Pengaturan Referral</h3>
        <div className="grid gap-4 md:grid-cols-3">
          <div>
            <label htmlFor="set-referralBonus" className="text-sm font-medium text-ink-soft">
              Bonus Referral (Rp)
            </label>
            <input
              id="set-referralBonus"
              type="number"
              min={0}
              value={formData.referralBonus ?? 0}
              onChange={(e) => handleChange('referralBonus', Number(e.target.value))}
              className={INPUT}
            />
          </div>

          <div>
            <label htmlFor="set-referralTarget" className="text-sm font-medium text-ink-soft">
              Target Referral
            </label>
            <input
              id="set-referralTarget"
              type="number"
              min={0}
              value={formData.referralTarget ?? 0}
              onChange={(e) => handleChange('referralTarget', Number(e.target.value))}
              className={INPUT}
            />
          </div>

          <div>
            <label htmlFor="set-referralMinAccepted" className="text-sm font-medium text-ink-soft">
              Min Accepted untuk Bonus
            </label>
            <input
              id="set-referralMinAccepted"
              type="number"
              min={0}
              value={formData.referralMinAccepted ?? 0}
              onChange={(e) => handleChange('referralMinAccepted', Number(e.target.value))}
              className={INPUT}
            />
          </div>
        </div>
      </div>

      {/* Maintenance Mode */}
      <div className={PANEL}>
        <h3 className="mb-4 font-display font-bold text-ink">Mode Maintenance</h3>
        <div className="space-y-4">
          <label className="flex min-h-[44px] cursor-pointer items-center gap-3">
            <input
              type="checkbox"
              checked={formData.maintenanceMode ?? false}
              onChange={(e) => handleChange('maintenanceMode', e.target.checked)}
              className="size-4 rounded accent-trex-forest"
            />
            <span className="text-sm text-ink">Aktifkan Mode Maintenance</span>
          </label>

          {formData.maintenanceMode && (
            <div>
              <label htmlFor="set-maintenanceMessage" className="text-sm font-medium text-ink-soft">
                Pesan Maintenance
              </label>
              <textarea
                id="set-maintenanceMessage"
                value={formData.maintenanceMessage || ''}
                onChange={(e) => handleChange('maintenanceMessage', e.target.value)}
                rows={3}
                className="mt-1 w-full rounded-[10px] border border-line bg-surface px-3 py-2 text-sm text-ink focus:border-trex-fern focus:ring-2 focus:ring-trex-fern/30 focus:outline-none"
                placeholder="Pesan yang ditampilkan saat maintenance..."
              />
            </div>
          )}
        </div>
      </div>

      {/* Save Button */}
      <div className="flex justify-end gap-3">
        <button
          type="button"
          onClick={fetchSettings}
          disabled={loading || saving}
          className="min-h-[44px] rounded-btn glass px-4 text-sm font-medium text-ink hover:border-trex-fern/50 disabled:opacity-50"
        >
          Reset
        </button>
        <button
          type="button"
          onClick={handleSave}
          disabled={saving}
          className="flex min-h-[44px] items-center gap-2 rounded-btn bg-trex-forest px-4 text-sm font-medium text-white hover:bg-trex-deep disabled:opacity-50"
        >
          {saving ? (
            <>
              <Loader2 className="h-4 w-4 animate-spin" />
              Menyimpan...
            </>
          ) : (
            <>
              <Save className="h-4 w-4" />
              Simpan Pengaturan
            </>
          )}
        </button>
      </div>
    </motion.div>
  );
}
