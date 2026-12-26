#!/usr/bin/env bash
# test-scope: plugins/planning/shared/tests/browser_harness.js plugins/planning/shared/tests/harness-open.js plugins/planning/shared/claude_config_dir.py
# test-scope: plugins/planning/shared/tests/ui_*.js plugins/planning/shared/web/* plugins/planning/shared/web/app/*.js
# test-scope: plugins/planning/shared/tests/ui-run.sh plugins/planning/shared/tests/ui-parts.txt plugins/planning/shared/tests/ui-timings.txt
# test-scope: automation.json plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/* plugins/planning/surface/schema/*
# test-scope: plugins/planning/shared/server.py plugins/planning/shared/session.py plugins/planning/shared/session_lib/*.py plugins/planning/shared/session_bridge.py
# test-scope: plugins/planning/shared/share.py plugins/planning/shared/share_summary.py plugins/planning/shared/share.sh plugins/planning/shared/tunnel.py
# test-scope: plugins/planning/shared/cfdns.py plugins/planning/shared/detached.py plugins/planning/shared/liveserve.py
# test-scope: plugins/planning/surface/question_shape.py plugins/planning/surface/schema.py
# test-scope: plugins/planning/shared/tests/fixtures/fake-cloudflared.sh plugins/planning/shared/tests/fixtures/live_stub_server.py
# test-scope: plugins/planning/lib/branding_helper.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs plugins/planning/reference/html-tokens.css
exec bash "$(dirname "${BASH_SOURCE[0]}")/ui-run.sh" a
