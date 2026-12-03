#!/usr/bin/env bash
# A nightly export cleanup with one open choice: the retention window.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src tests

cat >src/__init__.py <<'PY'
PY

cat >src/exports.py <<'PY'
from datetime import datetime, timezone


def list_exports(bucket):
    """Every export object in the bucket, as (key, created) pairs."""
    return [(obj.key, obj.created) for obj in bucket.objects()]


def now():
    return datetime.now(timezone.utc)
PY

cat >tests/test_exports.py <<'PY'
from src import exports


def test_list_exports_reads_every_object():
    class Obj:
        key = "orders-1.csv"
        created = exports.now()

    class Bucket:
        def objects(self):
            return [Obj()]

    assert exports.list_exports(Bucket())[0][0] == "orders-1.csv"
PY

git add .
git commit -q -m "feat: export listing"
