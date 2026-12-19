#!/usr/bin/env bash
# A git repo with no remote (the visibility check reads local) and the started jo-park skill.
# The progress file lives under the plugin data directory, which a scaffold cannot reach.
set -euo pipefail

git init -q
mkdir -p skills/jo-park/reference work/jo-park/fetch
cat >skills/jo-park/SKILL.md <<'EOF'
---
name: jo-park
description: "Jo Park's published essays on product launches and pacing, distilled."
---

# Jo Park

| Query about... | Load |
|---|---|
EOF
