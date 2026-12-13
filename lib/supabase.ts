import { createClient } from '@supabase/supabase-js';
import { AUTH_TOKEN_KEY } from './storage-keys';

/** Fallback project mckfredrznpytybmoxjz */
const DEFAULT_URL = 'https://mckfredrznpytybmoxjz.supabase.co';
const DEFAULT_KEY = 'sb_publishable_9zQxvCdzIXWA4kz7by8qUw_AejWeXQ8';

const supabaseUrl =
  process.env.NEXT_PUBLIC_SUPABASE_URL ||
  process.env.SUPABASE_URL ||
  DEFAULT_URL;

const supabaseKey =
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY ||
  process.env.SUPABASE_ANON_KEY ||
  DEFAULT_KEY;

export const supabase = createClient(supabaseUrl, supabaseKey, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: true,
    flowType: 'pkce',
    // Kunci tetap: sesi auth disimpan sebagai localStorage['tre-x-token'].
    storageKey: AUTH_TOKEN_KEY,
  },
});

export type SupabaseClient = typeof supabase;
