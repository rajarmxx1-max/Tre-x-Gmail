'use client';

import { useEffect, useRef } from 'react';
import { supabase } from '@/lib/supabase';

type Options = {
  table: string;
  filter?: string;
  event?: 'INSERT' | 'UPDATE' | '*';
  onChange: () => void;
  enabled?: boolean;
};

/** Dengarkan perubahan tabel lewat Supabase Realtime. Butuh tabel sudah diaktifkan untuk Realtime. */
export function useRealtime({ table, filter, event = '*', onChange, enabled = true }: Options) {
  const cb = useRef(onChange);
  cb.current = onChange;

  useEffect(() => {
    if (!enabled) return;
    const name = `rt-${table}-${filter ?? 'all'}-${Math.random().toString(36).slice(2, 8)}`;
    const channel = supabase
      .channel(name)
      // Typing overload postgres_changes di supabase-js tidak menerima union event; konfigurasinya sudah dibatasi di atas.
      .on('postgres_changes', { event, schema: 'public', table, ...(filter ? { filter } : {}) } as never, () => cb.current())
      .subscribe();
    return () => {
      supabase.removeChannel(channel);
    };
  }, [table, filter, event, enabled]);
}
