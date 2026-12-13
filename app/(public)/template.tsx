import { PageTransition } from '@/components/motion/PageTransition';

// template.tsx dipasang ulang di setiap navigasi, jadi transisi berjalan setiap pindah halaman.
export default function Template({ children }: { children: React.ReactNode }) {
  return <PageTransition>{children}</PageTransition>;
}
