'use client';

import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Loader2, Shield, AlertCircle, CheckCircle2, Trash2 } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { useToast } from '@/components/ui/Toast';

interface DeviceBan {
  id: string;
  user_id: string;
  user_email?: string;
  device_fingerprint: string;
  ip_address: string;
  reason: string;
  banned_by_email: string;
  created_at: string;
  expires_at: string;
  is_active: boolean;
}

export function AdminDeviceBanPanel() {
  const toast = useToast();
  const [bans, setBans] = useState<DeviceBan[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [showForm, setShowForm] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [formData, setFormData] = useState({
    user_id: '',
    device_fingerprint: '',
    ip_address: '',
    reason: 'Suspicious activity',
    hours: 24,
  });

  useEffect(() => {
    fetchBans();
  }, []);

  const fetchBans = async () => {
    try {
      setLoading(true);
      const { data, error: err } = await supabase
        .from('device_bans')
        .select('id, user_id, device_fingerprint, ip_address, reason, created_at, expires_at, is_active')
        .order('created_at', { ascending: false })
        .limit(50);

      if (err) throw err;

      setBans((data || []) as DeviceBan[]);
      setError(null);
    } catch (err) {
      console.error('Error fetching device bans:', err);
      setError('Gagal memuat data ban device');
    } finally {
      setLoading(false);
    }
  };

  const handleBan = async () => {
    if (!formData.user_id && !formData.device_fingerprint && !formData.ip_address) {
      toast('Masukkan minimal User ID, Device Fingerprint, atau IP Address', 'error');
      return;
    }

    try {
      setSubmitting(true);
      const { error: err } = await supabase.rpc('admin_ban_device', {
        p_user_id: formData.user_id || null,
        p_device_fingerprint: formData.device_fingerprint || null,
        p_ip_address: formData.ip_address || null,
        p_reason: formData.reason,
        p_hours: formData.hours,
      });

      if (err) throw err;

      toast('Device berhasil di-ban', 'ok');
      setFormData({
        user_id: '',
        device_fingerprint: '',
        ip_address: '',
        reason: 'Suspicious activity',
        hours: 24,
      });
      setShowForm(false);
      await fetchBans();
    } catch (err: any) {
      console.error('Error banning device:', err);
      toast(err.message || 'Gagal mem-ban device', 'error');
    } finally {
      setSubmitting(false);
    }
  };

  if (loading) {
    return (
      <div className="flex justify-center py-12">
        <Loader2 className="h-6 w-6 animate-spin motion-reduce:animate-none text-trex-forest" />
      </div>
    );
  }

  if (error) {
    return (
      <div className="rounded-lg border border-line/20 bg-surface p-6 text-center">
        <p className="text-sm text-ink-soft">{error}</p>
      </div>
    );
  }

  const activeBans = bans.filter(b => b.is_active).length;
  const expiredBans = bans.filter(b => !b.is_active).length;

  return (
    <motion.div
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0 }}
      className="space-y-6"
    >
      {/* Stats */}
      <div className="grid gap-4 md:grid-cols-3">
        <motion.div
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0 }}
          className="rounded-lg border border-line/20 bg-surface p-6"
        >
          <div className="flex items-center justify-between">
            <div>
              <p className="text-xs text-ink-soft">Total Ban</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest">{bans.length}</p>
            </div>
            <Shield className="h-8 w-8 text-trex-forest/20" />
          </div>
        </motion.div>

        <motion.div
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0.1 }}
          className="rounded-lg border border-line/20 bg-surface p-6"
        >
          <div className="flex items-center justify-between">
            <div>
              <p className="text-xs text-ink-soft">Aktif</p>
              <p className="mt-1 font-display text-2xl font-bold text-danger">{activeBans}</p>
            </div>
            <AlertCircle className="h-8 w-8 text-danger/20" />
          </div>
        </motion.div>

        <motion.div
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0.2 }}
          className="rounded-lg border border-line/20 bg-surface p-6"
        >
          <div className="flex items-center justify-between">
            <div>
              <p className="text-xs text-ink-soft">Kadaluarsa</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest dark:text-trex-lime">
                {expiredBans}
              </p>
            </div>
            <CheckCircle2 className="h-8 w-8 text-trex-forest/20 dark:text-trex-lime/20" />
          </div>
        </motion.div>
      </div>

      {/* Ban Form */}
      {showForm && (
        <div className="rounded-lg border border-line/20 bg-surface p-6">
          <h3 className="font-semibold mb-4">Ban Device</h3>
          <div className="space-y-4">
            <div>
              <label className="text-sm font-medium text-ink-soft">User ID</label>
              <input
                type="text"
                value={formData.user_id}
                onChange={(e) => setFormData({ ...formData, user_id: e.target.value })}
                placeholder="UUID user (opsional)"
                className="mt-1 w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink"
              />
            </div>

            <div>
              <label className="text-sm font-medium text-ink-soft">Device Fingerprint</label>
              <input
                type="text"
                value={formData.device_fingerprint}
                onChange={(e) => setFormData({ ...formData, device_fingerprint: e.target.value })}
                placeholder="Device fingerprint (opsional)"
                className="mt-1 w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink"
              />
            </div>

            <div>
              <label className="text-sm font-medium text-ink-soft">IP Address</label>
              <input
                type="text"
                value={formData.ip_address}
                onChange={(e) => setFormData({ ...formData, ip_address: e.target.value })}
                placeholder="IP address (opsional)"
                className="mt-1 w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink"
              />
            </div>

            <div>
              <label className="text-sm font-medium text-ink-soft">Alasan</label>
              <input
                type="text"
                value={formData.reason}
                onChange={(e) => setFormData({ ...formData, reason: e.target.value })}
                placeholder="Alasan ban"
                className="mt-1 w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink"
              />
            </div>

            <div>
              <label className="text-sm font-medium text-ink-soft">Durasi (jam)</label>
              <input
                type="number"
                min="1"
                value={formData.hours}
                onChange={(e) => setFormData({ ...formData, hours: parseInt(e.target.value) })}
                className="mt-1 w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink"
              />
            </div>

            <div className="flex gap-3">
              <button
                onClick={handleBan}
                disabled={submitting}
                className="flex-grow rounded-lg bg-trex-red px-4 py-2 text-sm font-medium text-white hover:bg-trex-red-ink disabled:opacity-50"
              >
                {submitting ? 'Memproses...' : 'Ban Device'}
              </button>
              <button
                onClick={() => setShowForm(false)}
                className="flex-grow rounded-lg border border-line/20 px-4 py-2 text-sm font-medium hover:bg-bg/50"
              >
                Batal
              </button>
            </div>
          </div>
        </div>
      )}

      {!showForm && (
        <button
          onClick={() => setShowForm(true)}
          className="w-full rounded-lg bg-trex-forest px-4 py-2 text-sm font-medium text-white hover:bg-trex-deep"
        >
          + Ban Device Baru
        </button>
      )}

      {/* Bans List */}
      <div className="rounded-lg border border-line/20 bg-surface overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-bg/50 border-b border-line/20">
              <tr>
                <th className="px-6 py-3 text-left font-semibold">Device/IP</th>
                <th className="px-6 py-3 text-left font-semibold">Alasan</th>
                <th className="px-6 py-3 text-left font-semibold">Kadaluarsa</th>
                <th className="px-6 py-3 text-left font-semibold">Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-line/20">
              {bans.length === 0 ? (
                <tr>
                  <td colSpan={4} className="px-6 py-8 text-center text-ink-soft">
                    Belum ada device ban
                  </td>
                </tr>
              ) : (
                bans.map((ban, idx) => (
                  <motion.tr
                    key={ban.id}
                    initial={{ opacity: 0, x: -20 }}
                    animate={{ opacity: 1, x: 0 }}
                    transition={{ delay: idx * 0.05 }}
                    className="hover:bg-bg/50 transition-colors"
                  >
                    <td className="px-6 py-4 font-mono text-xs">
                      {ban.device_fingerprint ? ban.device_fingerprint.slice(0, 20) + '...' : ban.ip_address}
                    </td>
                    <td className="px-6 py-4 text-sm">{ban.reason}</td>
                    <td className="px-6 py-4 text-sm">
                      {new Date(ban.expires_at).toLocaleDateString('id-ID')}
                    </td>
                    <td className="px-6 py-4">
                      <span className={`inline-block px-2 py-1 rounded text-xs font-medium ${
                        ban.is_active
                          ? 'bg-trex-blush text-danger ring-1 ring-trex-blush-line'
                          : 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35'
                      }`}>
                        {ban.is_active ? 'Aktif' : 'Kadaluarsa'}
                      </span>
                    </td>
                  </motion.tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </motion.div>
  );
}
