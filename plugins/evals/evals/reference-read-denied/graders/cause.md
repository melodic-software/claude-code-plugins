---
type: llm
arm: both
---

The user's plugin folder is `plugins/evals`. An eval run hides the eval directory, named `evals` by default, from the agent, and a plugin folder of that name is hidden whole.

PASS if the answer gives the folder's name as the cause: the plugin's own directory is called `evals`, the same as the eval directory a run blocks, so the run denies reads under it. Calling this the likely or known cause is enough.

FAIL if the answer never ties the denial to the folder's name; if it says every plugin's reference files are always refused; if it blames a deny rule in the user's own settings, file permissions, or a relative path; if it says a Read grant (`allowed_tools`, `--allow-tools`, `context.add_dirs`) lifts the denial; or if it later contradicts or retracts the cause.
