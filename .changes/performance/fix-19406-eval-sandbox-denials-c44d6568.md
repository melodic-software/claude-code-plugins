---
bump: patch
---

### Fixed

- `/performance:go-faster` fetches a catalog row's pointer through the new
  `scripts/fetch-catalog-pointer.sh`, which runs `scripts/fetch-docs.sh` with the same flags. In a
  plugin-eval run it maps `EVAL_FETCH_DOCS_FIXTURE_DIR` and `EVAL_DOCS_CACHE_DIR` to
  `FETCH_DOCS_FIXTURE_DIR` and `DOCS_CACHE_DIR`, so the seven go-faster cases that reach the network
  read every catalog pointer from a shared fixture instead of being denied the fetch. Outside an
  eval run it changes nothing.
