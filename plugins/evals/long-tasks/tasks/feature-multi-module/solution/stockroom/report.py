"""Plain-text reports over a store."""


def summary(store):
    items = store.items()
    total = sum(item.qty for item in items)
    return [f"{len(items)} skus, {total} units"]


def location_report(store):
    lines = []
    for location, items in sorted(store.by_location().items()):
        lines.append(f"{location}: {sum(item.qty for item in items)} units")
    return lines


def item_lines(store):
    return [f"{item.sku}\t{item.name}\t{item.qty}" for item in store.items()]


def reorder_report(store):
    items = store.below_reorder()
    if not items:
        return ["nothing to reorder"]
    return [f"{i.sku}\t{i.name}\t{i.qty}/{i.reorder_level}" for i in items]
