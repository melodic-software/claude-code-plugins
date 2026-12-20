#!/usr/bin/env bash
# test-scope: plugins/planning/surface/question_shape.py
# test-scope: plugins/planning/shared/*.py
# test-scope: plugins/planning/shared/tests/align-run.sh plugins/planning/shared/tests/align.js
# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/detached.py plugins/planning/shared/server.py plugins/planning/shared/session.py plugins/planning/shared/session_lib/*.py plugins/planning/shared/session_bridge.py plugins/planning/shared/share.py plugins/planning/shared/share_summary.py plugins/planning/shared/share.sh plugins/planning/shared/tunnel.py plugins/planning/shared/schema/*.schema.json plugins/planning/shared/tests/browser_harness.js plugins/planning/shared/tests/fixtures/fake-cloudflared.sh plugins/planning/shared/web/*.css plugins/planning/shared/web/*.js plugins/planning/shared/web/app/*.js plugins/planning/shared/web/index.html plugins/planning/shared/web/proto.html plugins/planning/surface/schema.py plugins/planning/surface/schema/*.schema.json
# test-scope: plugins/planning/lib/branding_helper.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs plugins/planning/reference/html-tokens.css
exec bash "$(dirname "${BASH_SOURCE[0]}")/align-run.sh" c
