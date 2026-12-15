---
bump: none
---

The eval case `su-check-no-config-inert-info` replaces its Ruff-table pattern with `pyproject-unchanged`, which fails any change to `pyproject.toml`, since `check` modifies nothing. Its `no-config-offer` judge drops a sentence that read against its own rule and gains an edge sample. No skill behavior changes.
