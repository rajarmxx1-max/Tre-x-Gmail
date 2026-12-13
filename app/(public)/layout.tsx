import { MaintenanceBar } from '@/components/landing/MaintenanceBar';
import { SiteFooter } from '@/components/landing/SiteFooter';
import { SiteHeader } from '@/components/landing/SiteHeader';

export default function PublicLayout({ children }: { children: React.ReactNode }) {
  return (
    <>
      <a
        href="#konten"
        className="sr-only focus:not-sr-only focus:fixed focus:left-3 focus:top-3 focus:z-[60] focus:inline-flex focus:min-h-[44px] focus:items-center focus:rounded-btn focus:bg-trex-forest focus:px-4 focus:font-semibold focus:text-white"
      >
        Lewati ke konten
      </a>
      <MaintenanceBar />
      <SiteHeader />
      <div id="konten" tabIndex={-1}>
        {children}
      </div>
      <SiteFooter />
    </>
  );
}
