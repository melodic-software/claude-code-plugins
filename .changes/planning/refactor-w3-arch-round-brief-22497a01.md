---
bump: patch
---

### Changed

- Split `plugins/planning/surface/round.py` into cohesive sibling modules for storage/locking (`round_store.py`), server and lease lifecycle (`server_lifecycle.py`), ledger operations (`round_ledger.py`, `round_ledger_init.py`, `round_register.py`), round rendering and formatting (`round_render.py`, `round_citations.py`, `round_fmt.py`), linting (`round_lint.py`), and inspection (`round_inspect.py`, `round_validate.py`), keeping all CLI subcommands and public module exports intact.
