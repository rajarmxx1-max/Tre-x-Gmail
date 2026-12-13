'use client';

import { useCallback, useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';
import { api, AppError, toUserMessage, type Profile } from '@/lib/rpc';
import { useSession } from './useSession';

export type RoleState =
  | { status: 'loading' }
  | { status: 'anon' }
  | { status: 'blocked' }
  | { status: 'error'; message: string }
  | { status: 'ready'; isAdmin: boolean; profile: Profile | null };

/** Peran (admin/member) dan profil untuk sesi yang sedang aktif. */
export function useRole() {
  const session = useSession();
  const userId = session.session?.user.id ?? null;
  const [state, setState] = useState<RoleState>({ status: 'loading' });
  const [tick, setTick] = useState(0);

  useEffect(() => {
    if (!session.ready) return;
    if (!userId) {
      setState({ status: 'anon' });
      return;
    }
    let alive = true;
    setState({ status: 'loading' });
    (async () => {
      try {
        const [isAdmin, res] = await Promise.all([
          api.isAdmin(),
          supabase
            .from('profiles')
            .select('id,email,username,dana,balance,blocked,photo,created_at')
            .eq('id', userId)
            .maybeSingle(),
        ]);
        if (res.error) throw new AppError(toUserMessage(res.error));
        if (!alive) return;
        const profile = (res.data as Profile | null) ?? null;
        if (profile?.blocked) {
          setState({ status: 'blocked' });
          return;
        }
        setState({ status: 'ready', isAdmin, profile });
      } catch (e) {
        if (alive) setState({ status: 'error', message: toUserMessage(e) });
      }
    })();
    return () => {
      alive = false;
    };
  }, [session.ready, userId, tick]);

  const reload = useCallback(() => setTick((t) => t + 1), []);

  /** Muat ulang profil (mis. saldo) tanpa mengosongkan halaman. */
  const refreshProfile = useCallback(async () => {
    if (!userId) return;
    const { data } = await supabase
      .from('profiles')
      .select('id,email,username,dana,balance,blocked,photo,created_at')
      .eq('id', userId)
      .maybeSingle();
    if (data) setState((s) => (s.status === 'ready' ? { ...s, profile: data as Profile } : s));
  }, [userId]);

  return { ...state, reload, refreshProfile };
}
