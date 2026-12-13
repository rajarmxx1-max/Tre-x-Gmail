'use client';

import { useEffect, useRef, type RefObject } from 'react';
import { subscribeElementTide, subscribeScrollTide } from './scrollTide';

/**
 * Nilai progres scroll teredam tanpa render ulang.
 * Tanpa argumen: progres halaman. Dengan ref: progres elemen (bagian sticky).
 */
export function useScrollTideProgress(target?: RefObject<HTMLElement | null>): RefObject<number> {
  const value = useRef(0);

  useEffect(() => {
    const el = target?.current;
    const unsubscribe = el
      ? subscribeElementTide(el, (next) => {
          value.current = next;
        })
      : subscribeScrollTide((next) => {
          value.current = next;
        });

    return unsubscribe;
  }, [target]);

  return value;
}
