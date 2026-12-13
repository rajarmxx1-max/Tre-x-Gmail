'use client';

import { useMemo, useState } from 'react';
import { Search } from 'lucide-react';
import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { parseEmailList } from '@/lib/gmail';
import { memberApi } from '@/lib/member-api';
import { toUserMessage } from '@/lib/rpc';

const MAX_EMAIL = 500;

/**
 * Panel cari Gmail untuk admin.
 * Memakai RPC check_gmail_duplicates yang sudah ada: hanya menandai email yang
 * sudah tercatat, tanpa membuka pemilik atau status setorannya.
 */
export function AdminGmailSearchPanel() {
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [known, setKnown] = useState<string[] | null>(null);
  const [checked, setChecked] = useState<string[]>([]);

  const parsed = useMemo(() => parseEmailList(text), [text]);

  async function search() {
    setError(null);
    setKnown(null);
    setChecked([]);
    if (parsed.emails.length === 0) {
      setError('Masukkan minimal satu email yang valid.');
      return;
    }
    if (parsed.emails.length > MAX_EMAIL) {
      setError(`Maksimal ${MAX_EMAIL} email per pencarian.`);
      return;
    }
    setBusy(true);
    try {
      const res = await memberApi.checkGmailDuplicates(parsed.emails);
      setKnown(res.duplicates ?? []);
      setChecked(parsed.emails);
    } catch (e) {
      setError(toUserMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const knownSet = new Set(known ?? []);
  const fresh = checked.filter((e) => !knownSet.has(e));

  return (
    <div className="space-y-6">
      <Card className="space-y-4">
        <div className="space-y-1.5">
          <label htmlFor="admin-gmail-search" className="text-sm font-semibold text-ink">
            Daftar email
          </label>
          <textarea
            id="admin-gmail-search"
            rows={8}
            value={text}
            onChange={(e) => setText(e.target.value)}
            placeholder={'satu@email.com\ndua@email.com'}
            className="w-full resize-y rounded-input glass-strong p-4 font-mono text-[14px] leading-relaxed text-ink outline-none transition-[border-color,box-shadow] duration-300 ease-tide placeholder:text-ink-soft/70 focus:border-trex-fern focus:shadow-[0_0_0_2px_rgba(212,160,23,0.45)]"
          />
          <p className="text-sm text-ink-soft" aria-live="polite">
            {parsed.emails.length} email valid, {parsed.invalid.length} format salah, {parsed.inputDup} duplikat di
            dalam input. Maksimal {MAX_EMAIL} email per pencarian.
          </p>
        </div>

        {error && (
          <p role="alert" className="text-sm font-medium text-danger">
            {error}
          </p>
        )}

        <Button onClick={search} loading={busy} disabled={parsed.emails.length === 0} icon={<Search className="size-4" />}>
          Cari email
        </Button>
      </Card>

      {known !== null && (
        <Card className="space-y-4">
          <dl className="grid grid-cols-2 gap-4 sm:grid-cols-3">
            <div>
              <dt className="text-sm text-ink-soft">Diperiksa</dt>
              <dd className="mt-1 font-display text-3xl font-bold tabular-nums text-ink">{checked.length}</dd>
            </div>
            <div>
              <dt className="text-sm text-ink-soft">Sudah tercatat</dt>
              <dd className="mt-1 font-display text-3xl font-bold tabular-nums text-ink">{known.length}</dd>
            </div>
            <div>
              <dt className="text-sm text-ink-soft">Belum tercatat</dt>
              <dd className="mt-1 font-display text-3xl font-bold tabular-nums text-ink">{fresh.length}</dd>
            </div>
          </dl>

          <div className="grid gap-5 md:grid-cols-2">
            <div className="min-w-0">
              <h2 className="font-semibold text-ink">Sudah tercatat ({known.length})</h2>
              {known.length === 0 ? (
                <p className="mt-2 text-sm text-ink-soft">Tidak ada.</p>
              ) : (
                <ul className="mt-2 space-y-1 break-all font-mono text-sm text-ink-soft">
                  {known.map((e) => (
                    <li key={e}>{e}</li>
                  ))}
                </ul>
              )}
            </div>
            <div className="min-w-0">
              <h2 className="font-semibold text-ink">Belum tercatat ({fresh.length})</h2>
              {fresh.length === 0 ? (
                <p className="mt-2 text-sm text-ink-soft">Tidak ada.</p>
              ) : (
                <ul className="mt-2 space-y-1 break-all font-mono text-sm text-ink-soft">
                  {fresh.map((e) => (
                    <li key={e}>{e}</li>
                  ))}
                </ul>
              )}
            </div>
          </div>

          <p className="text-xs text-ink-soft">
            Pencarian hanya menandai email yang sudah pernah disetor. Pemilik dan status setorannya tidak
            ditampilkan.
          </p>
        </Card>
      )}
    </div>
  );
}
