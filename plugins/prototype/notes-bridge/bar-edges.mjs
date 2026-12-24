// GENERATED from lib/ui-feedback/bar-edges.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
export function edges(scrollLeft, scrollWidth, clientWidth) {
  return { start: scrollLeft > 1, end: scrollLeft + clientWidth < scrollWidth - 1 };
}
