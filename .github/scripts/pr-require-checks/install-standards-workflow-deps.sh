#!/usr/bin/env bash
set -euo pipefail

standards_dir="${STANDARDS_DIR:?STANDARDS_DIR is required}"
npm ci --prefix "$standards_dir" --ignore-scripts
npm ci --prefix "$standards_dir/components/runner-policy"
npm ci --prefix "$standards_dir/components/concurrency-policy"
