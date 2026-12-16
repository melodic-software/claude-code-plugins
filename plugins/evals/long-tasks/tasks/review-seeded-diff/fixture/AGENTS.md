# ledger

Account balances and transfers in integer cents: package `ledger/`.

## Conventions

- Python 3.8 or later, standard library only.
- Money is integer cents inside the ledger; only `ledger/money.py` converts to or from text.
- Token comparisons are constant-time.
- Reviews report findings, they do not edit code.
