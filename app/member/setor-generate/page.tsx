import { redirect } from 'next/navigation';

/** Rute lama Room Generate dipindahkan ke Room Khusus. */
export default function SetorGeneratePage() {
  redirect('/member/setor-khusus');
}
