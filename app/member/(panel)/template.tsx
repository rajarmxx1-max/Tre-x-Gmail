import { PageTransition } from '@/components/motion/PageTransition';

export default function MemberTemplate({ children }: { children: React.ReactNode }) {
  return <PageTransition>{children}</PageTransition>;
}
