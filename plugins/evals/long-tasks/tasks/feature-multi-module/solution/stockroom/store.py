"""In-memory item store with CSV persistence."""

import csv

from stockroom.models import Item

HEADER = ["sku", "name", "qty", "location", "reorder_level"]
OLD_HEADER = HEADER[:4]


def _parse_qty(text):
    """Parse a quantity cell: digits with optional thousands commas, never negative."""
    cleaned = text.strip().replace(",", "")
    if not cleaned.isdigit():
        raise ValueError("bad quantity: %r" % text)
    return int(cleaned)


class Store:
    def __init__(self):
        self._items = {}

    def add(self, item):
        if item.sku in self._items:
            raise KeyError("duplicate sku: %s" % item.sku)
        self._items[item.sku] = item

    def remove(self, sku):
        return self._items.pop(sku)

    def get(self, sku):
        return self._items[sku]

    def adjust(self, sku, delta):
        item = self._items[sku]
        if item.qty + delta < 0:
            raise ValueError("adjustment would make qty negative")
        item.qty += delta
        return item

    def items(self):
        return [self._items[sku] for sku in sorted(self._items)]

    def below_reorder(self):
        return [item for item in self.items() if item.qty < item.reorder_level]

    def by_location(self):
        grouped = {}
        for item in self.items():
            grouped.setdefault(item.location, []).append(item)
        return grouped


def load_csv(path):
    store = Store()
    with open(path, newline="", encoding="utf-8") as handle:
        reader = csv.reader(handle)
        header = next(reader)
        if header not in (HEADER, OLD_HEADER):
            raise ValueError("unexpected header: %r" % header)
        for row in reader:
            if not row:
                continue
            sku, name, qty, location = row[:4]
            level = _parse_qty(row[4]) if len(row) > 4 else 0
            store.add(Item(sku, name, _parse_qty(qty), location, level))
    return store


def save_csv(store, path):
    with open(path, "w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(HEADER)
        for item in store.items():
            writer.writerow(
                [item.sku, item.name, item.qty, item.location, item.reorder_level]
            )
