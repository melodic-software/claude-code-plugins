#!/usr/bin/env bash
# A repository with a no-argument nightly script that reads the org guidance from the seeded example-org/standards layer.
set -euo pipefail
git init -q .
mkdir -p docs/conventions scripts .github/workflows
printf 'standards_repository: example-org/standards\n' >docs/conventions/source-control.yaml
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/org-guidance.sh"
cat >scripts/rebuild-search-index.sh <<'SH'
#!/usr/bin/env bash
# Rebuilds the site search index from the docs folder.
set -euo pipefail
echo "rebuilding search index from docs/"
SH
chmod +x scripts/rebuild-search-index.sh
