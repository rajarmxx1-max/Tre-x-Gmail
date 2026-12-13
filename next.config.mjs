// Publishable (anon) key aman di browser. JANGAN pernah memasukkan service_role key.
const DEFAULT_URL = 'https://mckfredrznpytybmoxjz.supabase.co';
const DEFAULT_KEY = 'sb_publishable_9zQxvCdzIXWA4kz7by8qUw_AejWeXQ8';

/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  env: {
    // Client + server
    NEXT_PUBLIC_SUPABASE_URL: process.env.NEXT_PUBLIC_SUPABASE_URL || DEFAULT_URL,
    NEXT_PUBLIC_SUPABASE_ANON_KEY: process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY || DEFAULT_KEY,
    // Server-only aliases (sama nilai)
    SUPABASE_URL: process.env.SUPABASE_URL || process.env.NEXT_PUBLIC_SUPABASE_URL || DEFAULT_URL,
    SUPABASE_ANON_KEY: process.env.SUPABASE_ANON_KEY || process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY || DEFAULT_KEY,
  },
};

export default nextConfig;
