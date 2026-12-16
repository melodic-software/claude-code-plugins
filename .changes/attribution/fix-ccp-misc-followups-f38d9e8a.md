---
bump: patch
---

### Fixed

- Eval scaffolds: all 16 refuse the home directory, a repository root, and a directory inside a repository outside the run's TMPDIR, and any directory that already holds a path they write, before writing, and ignore inherited git variables such as `GIT_DIR`, checked by `scripts/eval-scaffolds.test.sh`.
- The bundled detector-findings contract (3.13.1) counts four `code-tidying:remove-comments` rules and says the glossary-candidate remedy has no case.
- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.
