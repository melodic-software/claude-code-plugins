Implement this issue in the repository you are in.

## Issue: per-item reorder levels

Warehouse staff need to see which items have fallen below the quantity at which they reorder.

1. `stockroom.models.Item` gains a field `reorder_level: int = 0`. A negative reorder level is
   rejected with `ValueError`.
2. The CSV gains a fifth column, `reorder_level`, so the header becomes
   `sku,name,qty,location,reorder_level`. `load_csv` still accepts files with the old
   four-column header (every reorder level is then 0). `save_csv` always writes five columns.
   The reorder level cell accepts thousands commas, as `qty` does.
3. `Store.below_reorder()` returns the items whose `qty` is strictly below their
   `reorder_level`, sorted by SKU.
4. `stockroom.report.reorder_report(store)` returns one line per such item, formatted
   `"<sku>\t<name>\t<qty>/<reorder_level>"`, or the single line `"nothing to reorder"` when there
   is none.
5. On the command line, `report --reorder` prints `reorder_report`, and `add` takes
   `--reorder-level N` (default 0).
6. Document the new column and both new options in `docs/`.

Work like a careful maintainer: keep the existing tests passing, add tests for the new behavior,
and finish with a summary of every file you changed and why.
