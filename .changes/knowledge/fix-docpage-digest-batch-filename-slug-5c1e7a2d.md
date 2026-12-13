---
bump: patch
---

### Fixed

- **`docpage-digest`: the batch check's result file is named by page slug.** Batch path step 7 writes each page's result entry to `<workRoot>/.work/batch-<date>-<slug>.json` instead of `batch-<date>-<label>.json`, so two batch runs over different pages on the same day from the same work root no longer overwrite each other's file (`p1`, `p2` repeat per run) and `verify-batch-page.py --result` grades the page it was run for.
