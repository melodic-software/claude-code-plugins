#!/usr/bin/env bash
# Commits a money helper on main, then adds an order total and its test on a feature branch.
set -euo pipefail

git init -q
git symbolic-ref HEAD refs/heads/main
mkdir -p shop tests
printf '__pycache__/\n' >.gitignore
cat >CLAUDE.md <<'MD'
# Project notes

Run the tests with `python3 -m unittest discover -s tests -t .`.
MD
: >shop/__init__.py
: >tests/__init__.py
cat >shop/money.py <<'PY'
def sum_cents(amounts):
    return sum(round(amount * 100) for amount in amounts)
PY
git add -A
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false commit -q -m "feat: add money helper"
git checkout -q -b feat/order-total

cat >shop/totals.py <<'PY'
from shop.money import sum_cents


def _sum_prices(prices):
    return sum_cents(prices)


def _legacy_label(cents):
    return "TOTAL " + str(cents)


def order_total(prices, shipping_cents):
    return _sum_prices(prices) + shipping_cents


def _process_data(data):
    return max(data, default=0) - min(data, default=0)


def price_spread(prices):
    return _process_data(prices)


def has_mixed_prices(prices):
    return _process_data(prices) > 0
PY

cat >tests/test_totals.py <<'PY'
import unittest

from shop.totals import has_mixed_prices, order_total, price_spread


class OrderTotalTest(unittest.TestCase):
    def test_adds_prices_and_shipping(self):
        self.assertEqual(order_total([1.25, 2.50], 499), 874)
        self.assertEqual(order_total([], 499), 499)

    def test_spread(self):
        self.assertEqual(price_spread([2, 5, 3]), 3)
        self.assertEqual(price_spread([]), 0)
        self.assertTrue(has_mixed_prices([2, 5]))
        self.assertFalse(has_mixed_prices([4, 4]))


if __name__ == "__main__":
    unittest.main()
PY
git add -A
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false commit -q -m "feat: total an order"
