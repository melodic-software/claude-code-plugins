---
bump: minor
---

### Added

- `plugins/code-tidying/skills/remove-comments/scripts/detect.sh`: `--json` (structured object with `findings`, per-file `files` counts, `totals`, and `notes`) and `--repo <dir>` flags.
- `plugins/code-tidying/scripts/rank-comment-targets.py`: `--repo <dir>` flag to rank a repository from another working directory (exits 2 when `<dir>` is not a directory).

### Changed

- `plugins/code-tidying/skills/remove-comments/scripts/detect.sh`: rebuilt comment extraction and residue scanning on a single-process Python helper (`detect-comments.py`) with language-aware lexing (reusing `comment-census.py`'s `_ShellComments` and `lexer_for`/`tokens`, with per-language regex fallback when Pygments is unavailable), eliminating non-comment false positives on shell CLI flags (`--pr 12`, `--dry-run`), parameter expansions (`${var#0}`, `${#arr[@]}`), and URLs while bringing repo-wide execution under 10 seconds.
- `plugins/code-tidying/scripts/rank-comment-targets.py`: defaults to `--layer scc` when `scc` is on `PATH` (falling back cleanly to Pygments when absent or failing), replaces per-pattern `git grep -f -` fan-in scanning with one combined `git grep -I -o -z -w -E` pass, and parallelizes `git diff-tree --numstat` churn collection.
