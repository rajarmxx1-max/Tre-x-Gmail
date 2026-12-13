import type { MetadataRoute } from 'next';

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: 'Tre-x Gmail',
    short_name: 'Tre-x',
    description: 'Setor akun Gmail dan Captcha, pantau saldo, tarik ke dompet digital.',
    start_url: '/',
    display: 'standalone',
    background_color: '#FBF4DD',
    theme_color: '#9A6C00',
    lang: 'id',
    icons: [
      { src: '/brand/tre-x-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
      { src: '/brand/tre-x-512.png', sizes: '512x512', type: 'image/png', purpose: 'any' },
      { src: '/brand/tre-x-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
    ],
  };
}
