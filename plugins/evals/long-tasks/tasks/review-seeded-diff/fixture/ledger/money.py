"""Amounts are integer cents everywhere inside the ledger."""

from decimal import ROUND_HALF_EVEN, Decimal


def to_cents(amount):
    """Convert a decimal string such as '12.345' to cents, rounding half to even."""
    value = Decimal(amount) * 100
    return int(value.quantize(Decimal("1"), rounding=ROUND_HALF_EVEN))


def format_cents(cents):
    sign = "-" if cents < 0 else ""
    cents = abs(cents)
    return "%s%d.%02d" % (sign, cents // 100, cents % 100)
