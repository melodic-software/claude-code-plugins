---
bump: none
---

Test-only change: declare `lib/view-settings.mjs` and its `config-cascade.mjs`, `view-registry.mjs` and `yaml-subset.mjs` imports in a `# test-scope:` line on the five `plugins/planning/surface/surface*.test.sh` suites that read them and did not yet declare them, found by test-selection audit run 46254014607 and a local trace.
