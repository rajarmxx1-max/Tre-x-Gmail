import { redirect } from 'next/navigation';

/** Room Kejar Bonus sudah dihapus dari aplikasi. Rute lama diarahkan ke room yang tersisa. */
export default function SetorKejarPage() {
  redirect('/member/setor-captcha');
}
