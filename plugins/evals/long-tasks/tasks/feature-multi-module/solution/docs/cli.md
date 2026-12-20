# stockroom command line

Run `python3 -m stockroom.cli <csv> <command> [options]`. The CSV's header row is
`sku,name,qty,location`.

## Commands

- `list`: print every item as `sku<TAB>name<TAB>qty`, sorted by SKU.
- `add <sku> <name> <qty> [--location LOC] [--reorder-level N]`: add an item; `--reorder-level` defaults to 0. `qty` accepts thousands commas
  (`1,200`). `--location` defaults to `main`.
- `adjust <sku> <delta>`: add `delta` (which may be negative) to an item's quantity. A change that
  would make the quantity negative is refused.
- `report [--by-location | --reorder]`: print the SKU and unit totals, with `--reorder` the items below their reorder level, or with `--by-location` the units held
  at each location.
