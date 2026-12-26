#!/usr/bin/env bash
# test-scope: plugins/planning/surface/schema/* plugins/planning/surface/tests/fixtures/*
# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json automation.json lib/claude_config_dir.py
# test-scope: plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs plugins/planning/shared/web/question-shape.js plugins/planning/surface/tests/ui_c.js plugins/planning/surface/tests/prelude.js
exec bash "$(dirname "${BASH_SOURCE[0]}")/surface-checks.sh" --part ui-c-listen
