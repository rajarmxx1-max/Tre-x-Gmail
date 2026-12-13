import type { Config } from 'tailwindcss';

const config: Config = {
  darkMode: 'class',
  content: ['./app/**/*.{ts,tsx}', './components/**/*.{ts,tsx}', './hooks/**/*.{ts,tsx}', './lib/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        // Palet T-Rex — PRD1.md §2.1. Satu-satunya sumber warna; jangan tambah hue lain.
        trex: {
          forest: '#9A6C00',
          deep: '#6E4C00',
          jungle: '#2B1F06',
          fern: '#D4A017',
          lime: '#F5D76E',
          sage: '#C9B98C',
          olive: '#8C7B52',
          ink: '#1C1506',
          bone: '#F4EFE0',
          amber: '#E0A526',
          paper: '#FBF4DD',
          red: '#F42828',
          'red-ink': '#C41E1E',
          blush: 'rgba(244, 40, 40, 0.12)',
          'blush-line': 'rgba(244, 40, 40, 0.28)',
        },
        // Token semantik: berubah antara mode terang dan gelap lewat CSS variable.
        bg: 'rgb(var(--bg) / <alpha-value>)',
        surface: 'rgb(var(--surface) / <alpha-value>)',
        ink: 'rgb(var(--ink) / <alpha-value>)',
        'ink-soft': 'rgb(var(--ink-soft) / <alpha-value>)',
        line: 'rgb(var(--line) / <alpha-value>)',
        muted: 'rgb(var(--muted) / <alpha-value>)',
        // Teks merah kecil: red-ink di mode terang, tint terang di mode gelap (kontras AA).
        danger: 'rgb(var(--danger-ink) / <alpha-value>)',
      },
      fontFamily: {
        display: ['var(--font-display)', 'system-ui', 'sans-serif'],
        body: ['var(--font-body)', 'system-ui', 'sans-serif'],
      },
      // Radius PRD1.md §3.2: kartu 20, tombol 14, input 12, bento 28, sheet 22.
      borderRadius: {
        input: '12px',
        btn: '14px',
        card: '20px',
        sheet: '22px',
        bento: '28px',
      },
      // Bayangan hijau lembut, bukan hitam pekat.
      boxShadow: {
        glass: '0 24px 48px -24px rgb(110 76 0 / 0.28)',
        'glass-sm': '0 14px 28px -18px rgb(110 76 0 / 0.32)',
        lift: '0 30px 60px -30px rgb(43 31 6 / 0.45)',
        sheen: 'inset 0 1px 0 rgb(255 255 255 / 0.55)',
      },
      keyframes: {
        'trex-slide': {
          '0%': { transform: 'translateX(-100%)' },
          '100%': { transform: 'translateX(300%)' },
        },
        // Kilau skeleton kaca (hanya transform + opacity).
        shimmer: {
          '0%': { transform: 'translateX(-120%)', opacity: '0' },
          '35%': { opacity: '0.55' },
          '100%': { transform: 'translateX(120%)', opacity: '0' },
        },
        // Titik hidup (trex-lime) yang bernapas pelan.
        pulseDot: {
          '0%, 100%': { opacity: '0.55', transform: 'scale(1)' },
          '50%': { opacity: '1', transform: 'scale(1.35)' },
        },
      },
      animation: {
        'trex-slide': 'trex-slide 1.2s ease-in-out infinite',
        shimmer: 'shimmer 2.4s cubic-bezier(0.22, 1, 0.36, 1) infinite',
        'pulse-dot': 'pulseDot 2.6s ease-in-out infinite',
      },
      transitionTimingFunction: {
        tide: 'cubic-bezier(0.22, 1, 0.36, 1)',
      },
    },
  },
  plugins: [],
};

export default config;
