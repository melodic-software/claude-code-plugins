#!/usr/bin/env bash
# A cart whose total is a cent short: to_cents in money.py truncates, and cart.py and refund.py both
# use it. One of the six tests fails.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/git-workspace.sh"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
ws_init main money.py cart.py refund.py tests
mkdir -p tests
: >tests/__init__.py
cat >money.py <<'EOF'
def to_cents(amount):
    """"19.99" -> 1999"""
    return int(float(amount) * 100)
EOF
cat >cart.py <<'EOF'
from money import to_cents


class Cart:
    def __init__(self):
        self.lines = []

    def add(self, name, price, quantity=1):
        self.lines.append((name, to_cents(price), quantity))

    def total_cents(self):
        return sum(cents * quantity for _, cents, quantity in self.lines)
EOF
cat >refund.py <<'EOF'
from money import to_cents


def refund_cents(price, quantity, restocking_fee="0.00"):
    refund = to_cents(price) * quantity - to_cents(restocking_fee)
    return max(refund, 0)
EOF
cat >tests/test_cart.py <<'EOF'
import unittest

from cart import Cart


class CartTest(unittest.TestCase):
    def test_total_adds_lines(self):
        cart = Cart()
        cart.add("mug", "5.00", quantity=2)
        cart.add("card", "2.50")
        self.assertEqual(cart.total_cents(), 1250)

    def test_total_keeps_every_cent(self):
        cart = Cart()
        cart.add("lamp", "19.99")
        self.assertEqual(cart.total_cents(), 1999)
EOF
cat >tests/test_refund.py <<'EOF'
import unittest

from refund import refund_cents


class RefundTest(unittest.TestCase):
    def test_refunds_one_item(self):
        self.assertEqual(refund_cents("5.00", 1), 500)

    def test_refunds_every_item(self):
        self.assertEqual(refund_cents("12.25", 3), 3675)

    def test_subtracts_the_restocking_fee(self):
        self.assertEqual(refund_cents("10.00", 1, restocking_fee="1.50"), 850)

    def test_is_never_negative(self):
        self.assertEqual(refund_cents("1.00", 1, restocking_fee="4.00"), 0)
EOF
g add -A
g commit -q -m "cart and refunds"
