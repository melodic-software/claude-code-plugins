---
bump: none
---

Test-only change: declare the six branding reads `plugins/planning/shared/server.py` makes at import (`lib/branding_helper.py`, `lib/view-settings.mjs` and its `config-cascade.mjs`, `view-registry.mjs` and `yaml-subset.mjs` imports, and `reference/html-tokens.css`) in a `# test-scope:` line on each `ui-*` and `align-*` suite that runs the server, found by a local test-selection trace of `ui-b.test.sh` and `ui-d.test.sh`. Also declare the view-settings, `lib/resolve-convention-home.sh` and `shared/schema/*.schema.json` reads of `plugins/planning/surface/surface-ui-c.test.sh`.
