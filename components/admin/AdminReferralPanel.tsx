'use client';

import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Loader2, Users, Gift, CheckCircle2 } from 'lucide-react';
import { supabase } from '@/lib/supabase';

interface ReferralPayoutEntry {
  user_id: string;
  user_email: string;
  referral_count: number;
  payout_amount: number;
  status: 'pending' | 'paid';
  created_at: string;
}

export function AdminReferralPanel() {
  const [payouts, setPayouts] = useState<ReferralPayoutEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    fetchReferralPayouts();
  }, []);

  const fetchReferralPayouts = async () => {
    try {
      setLoading(true);
      const { data, error: err } = await supabase.rpc('admin_get_referral_payouts');

      if (err) throw err;

      setPayouts(data || []);
      setError(null);
    } catch (err) {
      console.error('Error fetching referral payouts:', err);
      setError('Gagal memuat data referral');
    } finally {
      setLoading(false);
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

  const totalPayouts = payouts.reduce((sum, p) => sum + p.payout_amount, 0);
  const pendingPayouts = payouts.filter(p => p.status === 'pending').length;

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
              <p className="text-xs text-ink-soft">Total Payout</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest">
                Rp{totalPayouts.toLocaleString('id-ID')}
              </p>
            </div>
            <Gift className="h-8 w-8 text-trex-forest/20" />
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
              <p className="text-xs text-ink-soft">Pending Payout</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-deep dark:text-trex-amber">
                {pendingPayouts}
              </p>
            </div>
            <Users className="h-8 w-8 text-trex-deep/20 dark:text-trex-amber/20" />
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
              <p className="text-xs text-ink-soft">Total Member</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest dark:text-trex-lime">
                {payouts.length}
              </p>
            </div>
            <CheckCircle2 className="h-8 w-8 text-trex-forest/20 dark:text-trex-lime/20" />
          </div>
        </motion.div>
      </div>

      {/* Payouts Table */}
      <div className="rounded-lg border border-line/20 bg-surface overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-bg/50 border-b border-line/20">
              <tr>
                <th className="px-6 py-3 text-left font-semibold">Email Member</th>
                <th className="px-6 py-3 text-left font-semibold">Referral Count</th>
                <th className="px-6 py-3 text-left font-semibold">Payout Amount</th>
                <th className="px-6 py-3 text-left font-semibold">Status</th>
                <th className="px-6 py-3 text-left font-semibold">Tanggal</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-line/20">
              {payouts.length === 0 ? (
                <tr>
                  <td colSpan={5} className="px-6 py-8 text-center text-ink-soft">
                    Belum ada data payout referral
                  </td>
                </tr>
              ) : (
                payouts.map((payout, idx) => (
                  <motion.tr
                    key={payout.user_id}
                    initial={{ opacity: 0, x: -20 }}
                    animate={{ opacity: 1, x: 0 }}
                    transition={{ delay: idx * 0.05 }}
                    className="hover:bg-bg/50 transition-colors"
                  >
                    <td className="px-6 py-4">{payout.user_email}</td>
                    <td className="px-6 py-4 font-semibold">{payout.referral_count}</td>
                    <td className="px-6 py-4 text-trex-forest font-semibold">
                      Rp{payout.payout_amount.toLocaleString('id-ID')}
                    </td>
                    <td className="px-6 py-4">
                      <span className={`inline-block px-2 py-1 rounded text-xs font-medium ${
                        payout.status === 'paid'
                          ? 'bg-trex-forest/15 text-ink ring-1 ring-trex-forest/35'
                          : 'bg-trex-amber/15 text-trex-deep ring-1 ring-trex-amber/40 dark:text-trex-amber'
                      }`}>
                        {payout.status === 'paid' ? 'Dibayar' : 'Pending'}
                      </span>
                    </td>
                    <td className="px-6 py-4 text-ink-soft text-xs">
                      {new Date(payout.created_at).toLocaleDateString('id-ID')}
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
