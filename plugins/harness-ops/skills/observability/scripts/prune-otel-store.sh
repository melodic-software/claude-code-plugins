#!/usr/bin/env bash
# Public entry for the OTEL store prune, a cross-repository contract: https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/harness-ops/skills/observability/context/operator-setup-retention.md
exec bash "$(dirname "${BASH_SOURCE[0]}")/../otel/prune-otel-store.sh" "$@"
