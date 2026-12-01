#!/usr/bin/env bash
# A storefront image uploader with no resizing step; the request states its
# problem and goal, so round 1 restates them on its first line.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src tests

cat >src/__init__.py <<'PY'
PY

cat >src/upload.py <<'PY'
MAX_UPLOAD_BYTES = 5 * 1024 * 1024


def accept(image_bytes):
    """Store an uploaded product image as sent; anything over the limit is rejected."""
    if len(image_bytes) > MAX_UPLOAD_BYTES:
        raise ValueError("image too large")
    return image_bytes
PY

cat >tests/test_upload.py <<'PY'
import pytest

from src import upload


def test_rejects_large_images():
    with pytest.raises(ValueError):
        upload.accept(b"x" * (upload.MAX_UPLOAD_BYTES + 1))
PY

git add .
git commit -q -m "feat: product image upload"
