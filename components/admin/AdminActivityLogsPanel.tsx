'use client';

import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Loader2, Activity, Trash2, Sparkles, Pencil, Ban, FileText, Info } from 'lucide-react';
import { supabase } from '@/lib/supabase';

interface ActivityLog {
  id: string;
  admin_email: string;
  action: string;
  resource_type: string;
  resource_id: string;
  details: Record<string, any>;
  ip_address: string;
  created_at: string;
}

export function AdminActivityLogsPanel() {
  const [logs, setLogs] = useState<ActivityLog[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [filter, setFilter] = useState<string>('');

  useEffect(() => {
    fetchLogs();

    // Auto-refresh every 60 seconds
    const interval = setInterval(fetchLogs, 60000);
    return () => clearInterval(interval);
  }, []);

  const fetchLogs = async () => {
    try {
      setLoading(true);
      const { data, error: err } = await supabase.rpc('admin_get_activity_logs', {
        p_limit: 200,
      });

      if (err) throw err;

      setLogs(data || []);
      setError(null);
    } catch (err) {
      console.error('Error fetching activity logs:', err);
      setError('Gagal memuat log aktivitas');
    } finally {
      setLoading(false);
    }
  };

  const getActionColor = (action: string) => {
    if (action.includes('DELETE')) return 'text-danger';
    if (action.includes('CREATE')) return 'text-trex-forest dark:text-trex-lime';
    if (action.includes('UPDATE')) return 'text-trex-deep dark:text-trex-fern';
    if (action.includes('BAN')) return 'text-trex-deep dark:text-trex-amber';
    return 'text-ink-soft';
  };

  const getActionIcon = (action: string) => {
    if (action.includes('DELETE')) return <Trash2 className="h-3.5 w-3.5" aria-hidden />;
    if (action.includes('CREATE')) return <Sparkles className="h-3.5 w-3.5" aria-hidden />;
    if (action.includes('UPDATE')) return <Pencil className="h-3.5 w-3.5" aria-hidden />;
    if (action.includes('BAN')) return <Ban className="h-3.5 w-3.5" aria-hidden />;
    return <FileText className="h-3.5 w-3.5" aria-hidden />;
  };

  const filteredLogs = filter
    ? logs.filter(
        (log) =>
          log.admin_email.includes(filter) ||
          log.action.includes(filter) ||
          log.resource_type?.includes(filter)
      )
    : logs;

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

  return (
    <motion.div
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0 }}
      className="space-y-6"
    >
      {/* Stats */}
      <div className="grid gap-4 md:grid-cols-2">
        <motion.div
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0 }}
          className="rounded-lg border border-line/20 bg-surface p-6"
        >
          <div className="flex items-center justify-between">
            <div>
              <p className="text-xs text-ink-soft">Total Log</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest">
                {logs.length}
              </p>
            </div>
            <Activity className="h-8 w-8 text-trex-forest/20" />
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
              <p className="text-xs text-ink-soft">Admin Aktif</p>
              <p className="mt-1 font-display text-2xl font-bold text-trex-forest dark:text-trex-lime">
                {new Set(logs.map((l) => l.admin_email)).size}
              </p>
            </div>
            <Activity className="h-8 w-8 text-trex-forest/20 dark:text-trex-lime/20" />
          </div>
        </motion.div>
      </div>

      {/* Filter */}
      <div className="rounded-lg border border-line/20 bg-surface p-4">
        <input
          type="text"
          value={filter}
          onChange={(e) => setFilter(e.target.value)}
          placeholder="Cari admin, action, atau resource type..."
          className="w-full rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink placeholder:text-ink-soft focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none"
        />
      </div>

      {/* Logs Table */}
      <div className="rounded-lg border border-line/20 bg-surface overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-bg/50 border-b border-line/20">
              <tr>
                <th className="px-6 py-3 text-left font-semibold">Admin</th>
                <th className="px-6 py-3 text-left font-semibold">Action</th>
                <th className="px-6 py-3 text-left font-semibold">Resource</th>
                <th className="px-6 py-3 text-left font-semibold">IP Address</th>
                <th className="px-6 py-3 text-left font-semibold">Waktu</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-line/20">
              {filteredLogs.length === 0 ? (
                <tr>
                  <td colSpan={5} className="px-6 py-8 text-center text-ink-soft">
                    {filter ? 'Tidak ada hasil' : 'Belum ada log aktivitas'}
                  </td>
                </tr>
              ) : (
                filteredLogs.map((log, idx) => (
                  <motion.tr
                    key={log.id}
                    initial={{ opacity: 0, x: -20 }}
                    animate={{ opacity: 1, x: 0 }}
                    transition={{ delay: idx * 0.03 }}
                    className="hover:bg-bg/50 transition-colors"
                  >
                    <td className="px-6 py-4 font-medium text-ink">{log.admin_email.split('@')[0]}</td>
                    <td className={`px-6 py-4 font-mono text-xs font-bold ${getActionColor(log.action)}`}>
                      <span className="mr-2 inline-flex align-middle">{getActionIcon(log.action)}</span>
                      {log.action}
                    </td>
                    <td className="px-6 py-4 text-xs">
                      <span className="inline-block px-2 py-1 rounded bg-bg text-ink-soft">
                        {log.resource_type}/{log.resource_id?.slice(0, 8) || '-'}
                      </span>
                    </td>
                    <td className="px-6 py-4 font-mono text-xs text-ink-soft">
                      {log.ip_address || '-'}
                    </td>
                    <td className="px-6 py-4 text-xs text-ink-soft whitespace-nowrap">
                      {new Date(log.created_at).toLocaleString('id-ID')}
                    </td>
                  </motion.tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Details Info */}
      {filteredLogs.length > 0 && (
        <div className="rounded-lg border border-line/20 bg-surface p-4">
          <p className="flex items-center gap-2 text-xs text-ink-soft">
            <Info className="h-3.5 w-3.5 shrink-0" aria-hidden />
            Klik pada kolom untuk melihat detail lengkap action yang dilakukan admin
          </p>
        </div>
      )}
    </motion.div>
  );
}
