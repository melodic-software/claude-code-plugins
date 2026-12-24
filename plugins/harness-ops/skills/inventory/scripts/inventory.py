#!/usr/bin/env python3
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "lib"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from inventory_lib.cli import main

__all__ = ["main"]

if __name__ == "__main__":
    raise SystemExit(main())
