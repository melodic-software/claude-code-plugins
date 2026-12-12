---
bump: patch
---

### Fixed

- `/evals:validate` no longer claims a case whose skill has a pre-computed context line fails to load when its `allowed_tools` lacks Bash. The run's `--allow-tools` decides whether Bash is there, so the warning now says the load depends on the run's grant, and a run that grants only what its selected cases declare has no Bash unless another case declares it. The validator's docstring cites the skills and plugin-evals pages.
