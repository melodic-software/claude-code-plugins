---
bump: patch
---

### Fixed

- Windows: the Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.
- Windows: the prerequisites check finds a `python3` that the Python install manager or a Store Python puts in the WindowsApps folder. The App Installer stub there still counts as missing.
