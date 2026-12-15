---
bump: patch
---

### Fixed

- Eval scaffolds: all 16 refuse the home directory, a repository root, and a directory inside a repository outside the run's TMPDIR before writing, and ignore an inherited `GIT_DIR`, checked by `scripts/eval-scaffolds.test.sh`.
- The bundled detector-findings contract (3.13.1) counts four `code-tidying:remove-comments` rules and says the glossary-candidate remedy has no case.
- Windows: the Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.
