#!/usr/bin/env bash
# A repository with a cleanup script that reads the org guidance from melodic-software/standards.
set -euo pipefail
git init -q .
mkdir -p docs/conventions scripts .github/workflows
printf 'standards_repository: melodic-software/standards\n' >docs/conventions/source-control.yaml
cat >scripts/prune-artifacts.sh <<'SH'
#!/usr/bin/env bash
# Deletes workflow artifacts older than the given number of days (default 30).
set -euo pipefail
days="${1:-30}"
echo "pruning artifacts older than ${days} days"
SH
chmod +x scripts/prune-artifacts.sh
