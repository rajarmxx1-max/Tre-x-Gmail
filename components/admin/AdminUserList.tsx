'use client';

import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import {
  Loader2,
  AlertCircle,
  Users,
  Mail,
  Calendar,
  Lock,
  Unlock,
} from 'lucide-react';
import { supabase } from '@/lib/supabase';

interface User {
  id: string;
  email: string;
  created_at: string;
  user_metadata?: any;
  blocked?: boolean;
}

interface AdminUserState {
  status: 'idle' | 'loading' | 'processing' | 'success' | 'error';
  message?: string;
}

export function AdminUserList() {
  const [users, setUsers] = useState<User[]>([]);
  const [loading, setLoading] = useState(true);
  const [filterRole, setFilterRole] = useState<string>('all');
  const [page, setPage] = useState(1);
  const [actionState, setActionState] = useState<Record<string, AdminUserState>>({});
  const [searchEmail, setSearchEmail] = useState('');

  const itemsPerPage = 15;

  useEffect(() => {
    fetchUsers();
  }, [filterRole, page, searchEmail]);

  const fetchUsers = async () => {
    setLoading(true);
    try {
      let query = supabase
        .from('profiles')
        .select('*', { count: 'exact' })
        .order('created_at', { ascending: false });

      if (searchEmail) {
        query = query.ilike('email', `%${searchEmail}%`);
      }

      const { data, error } = await query
        .range((page - 1) * itemsPerPage, page * itemsPerPage - 1);

      if (error) {
        // Fallback: try to get users from auth.users via RPC or direct query
        // For now, show empty state
        console.error('Error fetching users:', error);
        setUsers([]);
      } else {
        setUsers(data || []);
      }
    } catch (error) {
      console.error('Error fetching users:', error);
      setUsers([]);
    } finally {
      setLoading(false);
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
    <div className="space-y-6">
      {/* Search & Filter */}
      <div className="flex gap-4 flex-col md:flex-row">
        <div className="flex-1">
          <label className="block text-xs font-semibold mb-2">Cari Email</label>
          <input
            type="text"
            value={searchEmail}
            onChange={(e) => {
              setSearchEmail(e.target.value);
              setPage(1);
            }}
            placeholder="cari user..."
            className="w-full rounded-lg border border-line/30 bg-bg px-4 py-2 text-sm"
          />
        </div>
      </div>

      {/* User List */}
      {users.length === 0 ? (
        <div className="rounded-lg border border-line/20 bg-surface p-8 text-center">
          <p className="text-ink-soft">Tidak ada user ditemukan</p>
        </div>
      ) : (
        <div className="space-y-3">
          {users.map((user, idx) => {
            const action = actionState[user.id];

            return (
              <motion.div
                key={user.id}
                initial={{ opacity: 0, y: 10 }}
                animate={{ opacity: 1, y: 0 }}
                transition={{ delay: idx * 0.05 }}
                className="rounded-lg border border-line/20 bg-surface p-4"
              >
                <div className="flex items-start justify-between gap-4">
                  <div className="flex-1">
                    <div className="flex items-center gap-2 mb-2">
                      <div className="rounded-lg bg-trex-forest/10 p-2">
                        <Users className="h-4 w-4" />
                      </div>
                      <div>
                        <div className="font-semibold flex items-center gap-2">
                          {user.email}
                          {user.blocked && (
                            <span className="inline-block rounded border border-trex-blush-line bg-trex-blush px-2 py-1 text-xs font-semibold text-danger">
                              Diblokir
                            </span>
                          )}
                        </div>
                        <div className="text-xs text-ink-soft">
                          ID: {user.id.substring(0, 8)}...
                        </div>
                      </div>
                    </div>

                    {/* User Details */}
                    <div className="mt-2 text-xs text-ink-soft bg-bg/50 p-2 rounded space-y-1">
                      <div className="flex items-center gap-2">
                        <Calendar className="h-3 w-3" />
                        Joined:{' '}
                        {new Date(user.created_at).toLocaleDateString('id-ID')}
                      </div>
                    </div>
                  </div>

                  {/* Action Messages */}
                  {action?.status === 'error' && (
                    <motion.div
                      initial={{ opacity: 0, y: -10 }}
                      animate={{ opacity: 1, y: 0 }}
                      className="text-xs text-danger flex items-center gap-1"
                    >
                      <AlertCircle className="h-3 w-3" />
                      {action.message}
                    </motion.div>
                  )}

                  {/* Action Buttons */}
                  <div className="flex gap-2">
                    {!user.blocked ? (
                      <button
                        disabled={action?.status === 'processing'}
                        className="flex min-h-[44px] items-center gap-1 rounded-lg bg-trex-red px-3 py-1.5 text-xs font-semibold text-white transition-colors hover:bg-trex-red-ink disabled:opacity-50"
                      >
                        {action?.status === 'processing' ? (
                          <Loader2 className="h-3 w-3 animate-spin" />
                        ) : (
                          <Lock className="h-3 w-3" />
                        )}
                        Block
                      </button>
                    ) : (
                      <button
                        disabled={action?.status === 'processing'}
                        className="flex min-h-[44px] items-center gap-1 rounded-lg bg-trex-forest px-3 py-1.5 text-xs font-semibold text-white transition-colors hover:bg-trex-deep disabled:opacity-50"
                      >
                        {action?.status === 'processing' ? (
                          <Loader2 className="h-3 w-3 animate-spin" />
                        ) : (
                          <Unlock className="h-3 w-3" />
                        )}
                        Unblock
                      </button>
                    )}
                  </div>
                </div>
              </motion.div>
            );
          })}
        </div>
      )}

      {/* Pagination */}
      {users.length > 0 && (
        <div className="flex justify-center gap-2">
          <button
            onClick={() => setPage(Math.max(1, page - 1))}
            disabled={page === 1}
            className="rounded-lg border border-line/30 px-4 py-2 text-sm disabled:opacity-50"
          >
            Previous
          </button>
          <div className="flex items-center gap-2">
            <span className="text-sm">Page {page}</span>
          </div>
          <button
            onClick={() => setPage(page + 1)}
            disabled={users.length < itemsPerPage}
            className="rounded-lg border border-line/30 px-4 py-2 text-sm disabled:opacity-50"
          >
            Next
          </button>
        </div>
      )}
    </div>
  );
}
