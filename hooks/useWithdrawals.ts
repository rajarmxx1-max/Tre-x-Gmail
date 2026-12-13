'use client';

import { useCallback, useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';
import { toUserMessage } from '@/lib/rpc';
import { useRealtime } from './useRealtime';

export type Withdrawal = {
  id: string;
  method: 'DANA' | 'GoPay' | 'SeaBank';
  destination: string;
  account_name: string | null;
  amount: number;
  status: 'Diproses Admin' | 'Berhasil Cair' | 'Ditolak' | string;
  date_label: string | null;
  created_at: string;
};

const COLS = 'id,method,destination,account_name,amount,status,date_label,created_at';

export function useWithdrawals(userId: string | null) {
  const [rows, setRows] = useState<Withdrawal[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    if (!userId) return;
    const { data, error: err } = await supabase
      .from('withdrawals')
      .select(COLS)
      .eq('user_id', userId)
      .order('created_at', { ascending: false })
      .limit(100);
    if (err) {
      setError(toUserMessage(err));
      return;
    }
    setError(null);
    setRows((data ?? []) as Withdrawal[]);
  }, [userId]);

  useEffect(() => {
    load();
  }, [load]);

  useRealtime({ table: 'withdrawals', filter: userId ? `user_id=eq.${userId}` : undefined, onChange: load, enabled: !!userId });

  return { rows, error, reload: load };
}
