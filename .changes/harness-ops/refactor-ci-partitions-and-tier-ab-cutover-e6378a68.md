---
bump: none
---

Test-only CI optimization: honor `CI_SKIP_PYTHON_UNIT=1` in `audit_performance.test.sh` and `audit_skill_visibility.test.sh` so shell assertions stay active while `Test Python` runs the Python unit tests directly.
