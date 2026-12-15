"""Service settings."""

import os

DEFAULT_TIMEOUT = float(os.environ.get("LEDGER_TIMEOUT", "30"))
PAGE_SIZE = 50
