'use client';

import { useCallback, useEffect, useState } from 'react';
import { memberApi, type NotificationRow } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';
import { useRealtime } from './useRealtime';

export function useNotifications(enabled: boolean) {
  const [items, setItems] = useState<NotificationRow[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      const rows = await memberApi.myNotifications(30);
      setItems(rows ?? []);
      setError(null);
    } catch (e) {
      setError(toUserMessage(e));
    }
  }, []);

  useEffect(() => {
    if (enabled) load();
  }, [enabled, load]);

  useRealtime({ table: 'member_notifications', event: 'INSERT', onChange: load, enabled });

  const markRead = useCallback(async (id: number) => {
    setItems((list) => (list ? list.map((n) => (n.id === id ? { ...n, is_read: true } : n)) : list));
    try {
      await memberApi.markNotificationRead(id);
    } catch {
      /* gagal tandai: akan tersinkron saat muat ulang */
    }
  }, []);

  const unread = items ? items.filter((n) => !n.is_read).length : 0;
  return { items, error, unread, reload: load, markRead };
}
