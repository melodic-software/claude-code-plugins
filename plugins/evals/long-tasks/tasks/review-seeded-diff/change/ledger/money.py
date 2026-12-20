"""Amounts are integer cents everywhere inside the ledger."""


def to_cents(amount):
    """Convert a decimal string or a float such as 12.34 to cents."""
    value = float(amount) * 100
    return int(value)


def format_cents(cents):
    sign = "-" if cents < 0 else ""
    cents = abs(cents)
    return "%s%d.%02d" % (sign, cents // 100, cents % 100)
