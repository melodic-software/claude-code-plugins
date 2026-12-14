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
PY

cat >tests/test_totals.py <<'PY'
import unittest

from shop.totals import order_total


class OrderTotalTest(unittest.TestCase):
    def test_adds_prices_and_shipping(self):
        self.assertEqual(order_total([1.25, 2.50], 499), 874)
        self.assertEqual(order_total([], 499), 499)


if __name__ == "__main__":
    unittest.main()
PY
git add -A
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false commit -q -m "feat: total an order"
