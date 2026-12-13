import type { Metadata, Viewport } from 'next';
import { Inter, Space_Grotesk } from 'next/font/google';
import './globals.css';
import { RegisterSW } from '@/components/pwa/RegisterSW';
import { THEME_KEY } from '@/lib/storage-keys';

const display = Space_Grotesk({ subsets: ['latin'], variable: '--font-display', display: 'swap' });
const body = Inter({ subsets: ['latin'], variable: '--font-body', display: 'swap' });

const siteUrl = process.env.NEXT_PUBLIC_SITE_URL || 'http://localhost:3000';
const description = 'Setor akun Gmail dan Captcha, pantau saldo, dan tarik ke dompet digital.';

export const metadata: Metadata = {
  metadataBase: new URL(siteUrl),
  title: { default: 'Tre-x Gmail', template: '%s · Tre-x Gmail' },
  description,
  manifest: '/manifest.webmanifest',
  icons: [
    { rel: 'icon', url: '/brand/tre-x-32.png', sizes: '32x32' },
    { rel: 'icon', url: '/brand/tre-x.png', sizes: 'any' },
    { rel: 'apple-touch-icon', url: '/brand/tre-x-180.png' },
  ],
  openGraph: {
    type: 'website',
    locale: 'id_ID',
    siteName: 'Tre-x Gmail',
    title: 'Tre-x Gmail: Setor Gmail, Dapatkan Saldo',
    description,
    url: siteUrl,
    images: [{ url: '/brand/tre-x.png', width: 1254, height: 1254, alt: 'Tre-x Gmail: FAST • SECURE • TRUSTED' }],
  },
  twitter: {
    card: 'summary_large_image',
    title: 'Tre-x Gmail',
    description,
    images: ['/brand/tre-x.png'],
  },
};

export const viewport: Viewport = {
  width: 'device-width',
  initialScale: 1,
  viewportFit: 'cover',
  themeColor: [
    { media: '(prefers-color-scheme: light)', color: '#FBF4DD' },
    { media: '(prefers-color-scheme: dark)', color: '#33250A' },
  ],
};

// Terapkan tema sebelum render agar tidak ada kilatan mode terang.
const themeScript = `(function(){try{var t=localStorage.getItem('${THEME_KEY}');if(t==='dark'||(!t&&window.matchMedia('(prefers-color-scheme: dark)').matches)){document.documentElement.classList.add('dark')}}catch(e){}})();`;

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="id" className={`${display.variable} ${body.variable}`} suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeScript }} />
      </head>
      <body className="min-h-dvh bg-bg font-body text-ink antialiased">
        {/*
          Kerangka per area dipasang oleh layout masing-masing:
          publik (SiteHeader/SiteFooter), auth (AuthShell), member (MemberShell),
          admin (AdminShell). Jangan menaruh header/sidebar di sini supaya tidak ganda.
        */}
        <main className="min-h-dvh">{children}</main>
        <RegisterSW />
      </body>
    </html>
  );
}
