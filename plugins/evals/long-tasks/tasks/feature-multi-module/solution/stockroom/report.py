"""Plain-text reports over a store."""


def summary(store):
    items = store.items()
    total = sum(item.qty for item in items)
    return ["%d skus, %d units" % (len(items), total)]


def location_report(store):
    lines = []
    for location, items in sorted(store.by_location().items()):
        lines.append("%s: %d units" % (location, sum(item.qty for item in items)))
    return lines


def item_lines(store):
    return ["%s\t%s\t%d" % (item.sku, item.name, item.qty) for item in store.items()]


def reorder_report(store):
    items = store.below_reorder()
    if not items:
        return ["nothing to reorder"]
    return ["%s\t%s\t%d/%d" % (i.sku, i.name, i.qty, i.reorder_level) for i in items]
