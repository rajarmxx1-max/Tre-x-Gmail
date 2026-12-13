import { redirect } from 'next/navigation';

/** Room Good sudah dihapus dari aplikasi. Rute lama diarahkan ke room yang tersisa. */
export default function SetorGmailPage() {
  redirect('/member/setor-captcha');
}
