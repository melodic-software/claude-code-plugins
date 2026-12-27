#!/usr/bin/env bash
# test-scope: plugins/planning/surface/schema/* plugins/planning/surface/tests/fixtures/* plugins/planning/surface/tests/ui_c.js
# test-scope: plugins/planning/.claude-plugin/plugin.json
# test-scope: plugins/planning/shared/schema/*.schema.json
# test-scope: plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs plugins/planning/shared/web/question-shape.js plugins/planning/surface/tests/ui_a.js plugins/planning/surface/tests/ui_b.js plugins/planning/surface/tests/ui_e.js plugins/planning/surface/tests/ui_journey.js plugins/planning/surface/tests/ui_live.js plugins/planning/surface/tests/ui_page.js plugins/planning/surface/tests/prelude.js
# test-scope: automation.json lib/claude_config_dir.py
exec bash "$(dirname "${BASH_SOURCE[0]}")/surface-checks.sh"
