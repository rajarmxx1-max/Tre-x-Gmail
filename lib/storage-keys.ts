/**
 * Satu sumber kunci penyimpanan peramban.
 * Pembaca dan penulis wajib memakai konstanta ini agar tidak ada dua nama kunci.
 */

/** Kunci sesi auth Supabase di localStorage. Nama tetap, jangan diubah. */
export const AUTH_TOKEN_KEY = 'tre-x-token';

/** Kunci tema terang/gelap. Dibaca skrip pra-render di app/layout.tsx dan ThemeToggle. */
export const THEME_KEY = 'trex-theme';

/** Penanda sambutan member (dipakai WelcomePopup, bersambung dengan id profil). */
export const WELCOME_KEY = 'trex_welcome_at';

/** Data pendaftaran yang menunggu konfirmasi email (dibaca finishSignIn). */
export const PENDING_SIGNUP_KEY = 'trex_pending_signup';
