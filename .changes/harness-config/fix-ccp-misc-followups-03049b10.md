---
bump: patch
---

### Fixed

- `/harness-config:setup` `check` runs the `python3` it finds on `PATH` to check it is Python 3. The run is an ordinary Bash call that the skill does not pre-approve; if it is refused, the row is reported as not verified. The Microsoft Store stub, which resolves as `python3` but only prints an install hint, is now a FAIL named `not-python3`, and so is a `python3` that only a relative `PATH` entry holds, which the check never runs. On macOS without the command line tools, `/usr/bin/python3` is a FAIL too, and is not run, because it would open an install dialog. The remedy names `Python.PythonInstallManager` and then `py install default`.
- `audit-instructions` `lane-runs.sh`: `partition` and `digest` exit 2 when neither `sha256sum` nor `shasum` is on PATH, instead of printing an empty digest.
- The bundled detector-findings contract (3.13.1) counts four `code-tidying:remove-comments` rules and says the glossary-candidate remedy has no case.
- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.
