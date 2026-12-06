import { useLayoutEffect, useRef, useState } from "react";
import { flushSync } from "react-dom";

const MAX_PRINT_ROWS = 8;

/** Fill only the fixed single-page box; real content and multi-page rows never shrink. */
export function useOrderPrintRows(itemCount: number, contentKey: string, onReady?: (ready: boolean) => void) {
  const pageRef = useRef<HTMLDivElement>(null);
  const sectionRef = useRef<HTMLDivElement>(null);
  const tableRef = useRef<HTMLTableElement>(null);
  const footerRef = useRef<HTMLTableRowElement>(null);
  const naturalHeight = useRef(0);
  const [fill, setFill] = useState<{ count: number; height: number | null }>({ count: itemCount > MAX_PRINT_ROWS ? 0 : Math.max(1, MAX_PRINT_ROWS - itemCount), height: null });
  const fillRef = useRef(fill);
  fillRef.current = fill;
  const [overflowKey, setOverflowKey] = useState<string | null>(null);
  const multiPage = itemCount > MAX_PRINT_ROWS || overflowKey === contentKey;
  const [ready, setReady] = useState(false);

  useLayoutEffect(() => {
    const page = pageRef.current, section = sectionRef.current, table = tableRef.current, footer = footerRef.current;
    if (!page || !section || !table || !footer) return;
    let cancelled = false, assetsReady = false, imagesReady = false, frame = 0;
    const markReady = (value: boolean) => { setReady(value); onReady?.(value); };
    markReady(false);

    const schedule = () => {
      if (cancelled || !assetsReady || frame) return;
      frame = requestAnimationFrame(() => { frame = 0; measure(); });
    };
    const measure = (synchronous = false) => {
      if (cancelled || !assetsReady) return;
      const blanks = [...table.querySelectorAll<HTMLTableRowElement>("tr[data-order-blank]")];
      if (!naturalHeight.current && blanks[0]) naturalHeight.current = blanks[0].getBoundingClientRect().height;
      let next = { count: 0, height: null as number | null };
      if (!multiPage) {
        const style = getComputedStyle(section);
        const target = section.getBoundingClientRect().bottom - parseFloat(style.borderBottomWidth) - parseFloat(style.paddingBottom);
        const blankHeight = blanks.reduce((sum, row) => sum + row.getBoundingClientRect().height, 0);
        // Measure the footer edge directly: collapsed table borders are already included.
        const available = blankHeight + target - footer.getBoundingClientRect().bottom;
        if (available < -1) {
          // Exceptional wrapped content must flow, rather than disappear inside the fixed box.
          if (synchronous) flushSync(() => { setOverflowKey(contentKey); setFill({ count: 0, height: null }); });
          else setOverflowKey(contentKey);
          return;
        }
        if (available > 1) {
          const count = Math.max(1, Math.round(available / (naturalHeight.current || 18)));
          next = { count, height: available / count };
        }
      }
      const current = fillRef.current;
      if (next.count !== current.count || Math.abs((next.height ?? 0) - (current.height ?? 0)) > 0.02) {
        markReady(false);
        if (synchronous) {
          flushSync(() => setFill(next));
          measure();
        } else {
          setFill(next);
          schedule();
        }
      } else markReady(true);
    };
    const beforePrint = () => measure(true);
    const observer = new ResizeObserver(schedule);
    observer.observe(section);
    observer.observe(table);
    const media = matchMedia("print");
    media.addEventListener("change", schedule);
    window.addEventListener("beforeprint", beforePrint);
    window.addEventListener("resize", schedule);
    const fontsLoading = () => { assetsReady = false; markReady(false); };
    const fontsLoaded = () => { assetsReady = imagesReady; schedule(); };
    document.fonts.addEventListener("loading", fontsLoading);
    document.fonts.addEventListener("loadingdone", fontsLoaded);
    Promise.all([document.fonts.ready, ...[...page.querySelectorAll("img")].map(img => img.decode().catch(() => {}))]).then(() => {
      if (!cancelled) { imagesReady = true; assetsReady = document.fonts.status === "loaded"; schedule(); }
    });
    return () => {
      cancelled = true;
      cancelAnimationFrame(frame);
      observer.disconnect();
      media.removeEventListener("change", schedule);
      window.removeEventListener("beforeprint", beforePrint);
      window.removeEventListener("resize", schedule);
      document.fonts.removeEventListener("loading", fontsLoading);
      document.fonts.removeEventListener("loadingdone", fontsLoaded);
    };
  }, [contentKey, multiPage, onReady]);

  return { pageRef, sectionRef, tableRef, footerRef, fill, multiPage, ready };
}
