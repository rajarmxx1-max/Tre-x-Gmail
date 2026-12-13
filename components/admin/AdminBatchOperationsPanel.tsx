'use client';

import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Loader2, CheckCircle2, AlertCircle, Clock } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { useToast } from '@/components/ui/Toast';

interface BatchOperation {
  id: string;
  operation_type: string;
  status: string;
  total_count: number;
  processed_count: number;
  error_count: number;
  admin_email: string;
  created_at: string;
  completed_at: string | null;
}

export function AdminBatchOperationsPanel() {
  const toast = useToast();
  const [operations, setOperations] = useState<BatchOperation[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [showForm, setShowForm] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [formData, setFormData] = useState({
    operationType: 'suspend_members',
    memberIds: '',
  });

  useEffect(() => {
    fetchOperations();
    const interval = setInterval(fetchOperations, 10000);
    return () => clearInterval(interval);
  }, []);

  const fetchOperations = async () => {
    try {
      const { data, error: err } = await supabase.rpc('get_batch_operations', {
        p_limit: 50,
      });

      if (err) throw err;
      setOperations(data || []);
      setError(null);
    } catch (err) {
      console.error('Error fetching batch operations:', err);
      setError('Gagal memuat operasi batch');
    } finally {
      setLoading(false);
    }
  };

  const handleSubmit = async () => {
    if (!formData.memberIds.trim()) {
      toast('Masukkan minimal satu member ID', 'error');
      return;
    }

    const memberIds = formData.memberIds
      .split(/[\n,]/)
      .map((id) => id.trim())
      .filter((id) => id);

    if (memberIds.length === 0) {
      toast('Tidak ada member ID yang valid', 'error');
      return;
    }

    try {
      setSubmitting(true);

      let result;
      if (formData.operationType === 'suspend_members') {
        const { data, error: err } = await supabase.rpc(
          'admin_suspend_members_batch',
          { p_user_ids: memberIds }
        );
        if (err) throw err;
        result = data;
      } else if (formData.operationType === 'activate_members') {
        const { data, error: err } = await supabase.rpc(
          'admin_activate_members_batch',
          { p_user_ids: memberIds }
        );
        if (err) throw err;
        result = data;
      }

      toast(
        `Operasi berhasil: ${result.success_count} berhasil, ${result.error_count} gagal`,
        'ok'
      );
      setFormData({ operationType: 'suspend_members', memberIds: '' });
      setShowForm(false);
      await fetchOperations();
    } catch (err: any) {
      console.error('Error executing batch operation:', err);
      toast(err.message || 'Gagal menjalankan operasi batch', 'error');
    } finally {
      setSubmitting(false);
    }
  };

  const getStatusColor = (status: string) => {
    if (status === 'completed') return 'text-trex-forest dark:text-trex-lime';
    if (status === 'processing') return 'text-trex-deep dark:text-trex-fern';
    if (status === 'failed') return 'text-danger';
    return 'text-ink-soft';
  };

  const getStatusIcon = (status: string) => {
    if (status === 'completed') return <CheckCircle2 className="h-4 w-4" />;
    if (status === 'processing') return <Loader2 className="h-4 w-4 animate-spin motion-reduce:animate-none" />;
    if (status === 'failed') return <AlertCircle className="h-4 w-4" />;
    return <Clock className="h-4 w-4" />;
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

  const completedOps = operations.filter((op) => op.status === 'completed').length;
  const processingOps = operations.filter((op) => op.status === 'processing').length;
  const failedOps = operations.filter((op) => op.status === 'failed').length;

  return (
    <motion.div
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0 }}
      className="space-y-6"
    >
      {/* Stats */}
      <div className="grid gap-4 md:grid-cols-4">
        <motion.div
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0 }}
          className="rounded-lg border border-line/20 bg-surface p-6"
        >
          <div className="flex items-center justify-between">
            <div>
              <p className="text-xs text-ink-soft">Total Operasi</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest">
                {operations.length}
              </p>
            </div>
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
              <p className="text-xs text-ink-soft">Selesai</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest dark:text-trex-lime">{completedOps}</p>
            </div>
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
              <p className="text-xs text-ink-soft">Proses</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-deep dark:text-trex-fern">{processingOps}</p>
            </div>
          </div>
        </motion.div>

        <motion.div
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0.3 }}
          className="rounded-lg border border-line/20 bg-surface p-6"
        >
          <div className="flex items-center justify-between">
            <div>
              <p className="text-xs text-ink-soft">Gagal</p>
              <p className="mt-1 font-display text-2xl font-bold text-danger">{failedOps}</p>
            </div>
          </div>
        </motion.div>
      </div>

      {/* Batch Form */}
      {showForm && (
        <div className="rounded-lg border border-line/20 bg-surface p-6">
          <h3 className="font-semibold mb-4">Buat Operasi Batch</h3>
          <div className="space-y-4">
            <div>
              <label className="text-sm font-medium text-ink-soft">Tipe Operasi</label>
              <select
                value={formData.operationType}
                onChange={(e) => setFormData({ ...formData, operationType: e.target.value })}
                className="mt-1 w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink"
              >
                <option value="suspend_members">Suspend Members</option>
                <option value="activate_members">Activate Members</option>
              </select>
            </div>

            <div>
              <label className="text-sm font-medium text-ink-soft">Member IDs (satu per baris)</label>
              <textarea
                value={formData.memberIds}
                onChange={(e) => setFormData({ ...formData, memberIds: e.target.value })}
                placeholder="Masukkan UUID member, satu per baris atau dipisahkan koma"
                className="mt-1 w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink font-mono"
                rows={6}
              />
              <p className="mt-1 text-xs text-ink-soft">
                {formData.memberIds
                  .split(/[\n,]/)
                  .filter((id) => id.trim()).length}{' '}
                member disiapkan
              </p>
            </div>

            <div className="flex gap-3">
              <button
                onClick={handleSubmit}
                disabled={submitting}
                className="flex-grow rounded-lg bg-trex-forest px-4 py-2 text-sm font-medium text-white hover:bg-trex-deep disabled:opacity-50"
              >
                {submitting ? 'Memproses...' : 'Jalankan Operasi'}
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
          + Buat Operasi Batch Baru
        </button>
      )}

      {/* Operations List */}
      <div className="rounded-lg border border-line/20 bg-surface overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-bg/50 border-b border-line/20">
              <tr>
                <th className="px-6 py-3 text-left font-semibold">Tipe Operasi</th>
                <th className="px-6 py-3 text-left font-semibold">Admin</th>
                <th className="px-6 py-3 text-left font-semibold">Progress</th>
                <th className="px-6 py-3 text-left font-semibold">Status</th>
                <th className="px-6 py-3 text-left font-semibold">Waktu</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-line/20">
              {operations.length === 0 ? (
                <tr>
                  <td colSpan={5} className="px-6 py-8 text-center text-ink-soft">
                    Belum ada operasi batch
                  </td>
                </tr>
              ) : (
                operations.map((op, idx) => (
                  <motion.tr
                    key={op.id}
                    initial={{ opacity: 0, x: -20 }}
                    animate={{ opacity: 1, x: 0 }}
                    transition={{ delay: idx * 0.03 }}
                    className="hover:bg-bg/50 transition-colors"
                  >
                    <td className="px-6 py-4 font-medium text-ink capitalize">
                      {op.operation_type.replace(/_/g, ' ')}
                    </td>
                    <td className="px-6 py-4 text-sm">{op.admin_email.split('@')[0]}</td>
                    <td className="px-6 py-4 text-sm">
                      <div className="flex items-center gap-2">
                        <div className="flex-grow bg-bg rounded-full h-2 overflow-hidden">
                          <div
                            className="h-full bg-trex-forest transition-all"
                            style={{
                              width: `${
                                op.total_count > 0
                                  ? (op.processed_count / op.total_count) * 100
                                  : 0
                              }%`,
                            }}
                          />
                        </div>
                        <span className="text-xs text-ink-soft whitespace-nowrap">
                          {op.processed_count}/{op.total_count}
                        </span>
                      </div>
                    </td>
                    <td className={`px-6 py-4 text-sm font-semibold flex items-center gap-2 ${getStatusColor(op.status)}`}>
                      {getStatusIcon(op.status)}
                      <span className="capitalize">{op.status}</span>
                      {op.error_count > 0 && (
                        <span className="rounded bg-trex-blush px-2 py-1 text-xs text-danger ring-1 ring-trex-blush-line">
                          {op.error_count} error
                        </span>
                      )}
                    </td>
                    <td className="px-6 py-4 text-xs text-ink-soft">
                      {new Date(op.created_at).toLocaleString('id-ID')}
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
