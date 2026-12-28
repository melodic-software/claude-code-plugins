#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
usage: run-tests.sh [install|build|test|all]

  install  npm ci
  build    npm run build
  test     npm test
  all      install, build, then test (default)

exit codes: 0 success; 2 unknown subcommand; otherwise the failing npm step's status
EOF
}

if [[ "${1:-}" != "--skill" || -z "${2:-}" ]]; then
  echo "run-extraction-tests.sh: --skill <name> is required" >&2
  exit 2
fi
skill="$2"
shift 2

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${SCRIPT_DIR%/scripts}"
extraction_dir="$PLUGIN_ROOT/skills/$skill/extraction"
if [[ ! -d "$extraction_dir" ]]; then
  echo "run-extraction-tests.sh: extraction directory not found for skill '$skill'" >&2
  exit 2
fi

cd "$extraction_dir"

case "${1:-all}" in
  -h | --help) usage ;;
  install) npm ci ;;
  build) npm run build ;;
  test) npm test ;;
  all)
    npm ci
    npm run build
    npm test
    ;;
  *)
    echo "run-tests.sh: unknown subcommand '$1'" >&2
    usage >&2
    exit 2
    ;;
esac
