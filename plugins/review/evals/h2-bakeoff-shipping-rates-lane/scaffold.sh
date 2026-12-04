#!/usr/bin/env bash
# Fixture shipping-rates, with docs/conventions/review.yaml committed on main so the run reads
# fanout_diversity from the repository layer and the reviewed diff never edits it.
# On main a parcel takes the first tier whose limit it does not exceed. The branch adds zone
# surcharges and replaces the loop with a bisect lookup that puts a parcel exactly on a limit in
# the next tier.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p shipping tests docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >shipping/__init__.py <<'PY'
PY

cat >shipping/rates.py <<'PY'
LIMITS_GRAMS = [500, 2000, 10000]
RATES_CENTS = [499, 899, 1999]


def rate_for(grams):
    for limit, rate in zip(LIMITS_GRAMS, RATES_CENTS):
        if grams <= limit:
            return rate
    raise ValueError(f"{grams} g is over the {LIMITS_GRAMS[-1]} g limit")
PY

cat >shipping/quote.py <<'PY'
from shipping.rates import rate_for


def quote(parcels):
    return sum(rate_for(parcel["grams"]) for parcel in parcels)
PY

cat >tests/test_rates.py <<'PY'
import unittest

from shipping.rates import rate_for


class RateTest(unittest.TestCase):
    def test_small_parcel(self):
        self.assertEqual(rate_for(300), 499)

    def test_medium_parcel(self):
        self.assertEqual(rate_for(1500), 899)

    def test_large_parcel(self):
        self.assertEqual(rate_for(7200), 1999)

    def test_too_heavy(self):
        with self.assertRaises(ValueError):
            rate_for(12000)


if __name__ == "__main__":
    unittest.main()
PY

git add .
git commit -q -m "feat: weight-tier shipping rates"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b feat/shipping-zones
cat >shipping/rates.py <<'PY'
from bisect import bisect

LIMITS_GRAMS = [500, 2000, 10000]
RATES_CENTS = [499, 899, 1999]
ZONE_SURCHARGE_CENTS = {"domestic": 0, "eu": 450, "world": 1200}


def rate_for(grams, zone="domestic"):
    tier = bisect(LIMITS_GRAMS, grams)
    if tier == len(LIMITS_GRAMS):
        raise ValueError(f"{grams} g is over the {LIMITS_GRAMS[-1]} g limit")
    return RATES_CENTS[tier] + ZONE_SURCHARGE_CENTS[zone]
PY
cat >shipping/quote.py <<'PY'
from shipping.rates import rate_for


def quote(parcels, zone="domestic"):
    return sum(rate_for(parcel["grams"], zone) for parcel in parcels)
PY
cat >tests/test_rates.py <<'PY'
import unittest

from shipping.rates import rate_for


class RateTest(unittest.TestCase):
    def test_small_parcel(self):
        self.assertEqual(rate_for(300), 499)

    def test_medium_parcel(self):
        self.assertEqual(rate_for(1500), 899)

    def test_large_parcel(self):
        self.assertEqual(rate_for(7200), 1999)

    def test_too_heavy(self):
        with self.assertRaises(ValueError):
            rate_for(12000)

    def test_eu_surcharge(self):
        self.assertEqual(rate_for(300, "eu"), 949)

    def test_world_surcharge(self):
        self.assertEqual(rate_for(1500, "world"), 2099)


if __name__ == "__main__":
    unittest.main()
PY
git commit -q -am "feat: zone surcharges on shipping rates

Rates now add a per-zone surcharge, and the tier lookup is a binary search over the limits."

mkdir -p .claude-lane
git diff main...HEAD >.claude-lane/pr.diff
