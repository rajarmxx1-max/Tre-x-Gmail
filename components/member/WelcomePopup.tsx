'use client';

import { useEffect, useState } from 'react';
import { Button } from '@/components/ui/Button';
import { Sheet } from '@/components/ui/Sheet';
import { useSettings } from '@/hooks/useSettings';
import { useRoleContext } from '@/components/guards/AccessGate';
import { WELCOME_KEY as KEY } from '@/lib/storage-keys';
const WEEK = 7 * 24 * 60 * 60 * 1000;

const DEFAULT_TEXT = 'Halo {name}, selamat datang di {web}. Tempel Gmail atau Captcha di halaman Stor, lalu pantau statusnya di Riwayat.';
const DEFAULT_RETURN = 'Halo {name}, selamat datang kembali di {web}. Setoran pending dan saldo kamu masih tersimpan.';

/** Pop-up sambutan maksimal sekali per 7 hari per member. */
export function WelcomePopup() {
  const { profile } = useRoleContext();
  const { settings } = useSettings();
  const [open, setOpen] = useState(false);
  const [text, setText] = useState('');

  useEffect(() => {
    if (!settings || !profile) return;
    if (!settings.welcomeEnabled) return;
    let last = 0;
    try {
      last = Number(localStorage.getItem(`${KEY}_${profile.id}`) || 0);
    } catch {
      return;
    }
    if (Date.now() - last < WEEK) return;
    const returning = Date.now() - new Date(profile.created_at).getTime() > WEEK;
    const rawText = returning
      ? settings.welcomeReturnText || settings.welcomeText || DEFAULT_RETURN
      : settings.welcomeText || DEFAULT_TEXT;
    setText(rawText.replace(/\{name\}/g, profile.username || 'member').replace(/\{web\}/g, settings.webName));
    setOpen(true);
  }, [settings, profile]);

  function close() {
    setOpen(false);
    try {
      localStorage.setItem(`${KEY}_${profile?.id ?? 'member'}`, String(Date.now()));
    } catch {
      /* pemblokiran penyimpanan: pop-up tampil lagi lain waktu */
    }
  }

  return (
    <Sheet open={open} onClose={close} title="Selamat datang">
      <p className="whitespace-pre-line leading-relaxed text-ink">{text}</p>
      <Button type="button" className="mt-6 w-full" onClick={close}>Mulai</Button>
    </Sheet>
  );
}
