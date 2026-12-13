'use client';

import { useCallback, useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';
import { toUserMessage } from '@/lib/rpc';
import { useRealtime } from './useRealtime';

export type Submission = {
  id: string;
  email: string;
  type: 'gmail' | 'captcha';
  price: number;
  status: string;
  reason: string | null;
  date_label: string | null;
  created_at: string;
  approved_amount: number | null;
};

const COLS = 'id,email,type,price,status,reason,date_label,created_at,approved_amount';

/** Setoran milik member yang sedang login. RLS membatasi hasilnya. */
export function useSubmissions(userId: string | null) {
  const [rows, setRows] = useState<Submission[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    if (!userId) return;
    const { data, error: err } = await supabase
      .from('submissions')
      .select(COLS)
      .eq('user_id', userId)
      .order('created_at', { ascending: false })
      .limit(500);
    if (err) {
      setError(toUserMessage(err));
      return;
    }
    setError(null);
    setRows((data ?? []) as Submission[]);
  }, [userId]);

  useEffect(() => {
    load();
  }, [load]);

  useRealtime({ table: 'submissions', filter: userId ? `user_id=eq.${userId}` : undefined, onChange: load, enabled: !!userId });

  return { rows, error, reload: load };
}
