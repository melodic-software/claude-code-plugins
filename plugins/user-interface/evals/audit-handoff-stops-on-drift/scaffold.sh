#!/usr/bin/env bash
# Four stylesheets, each with several motion defects.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" src
mkdir -p src
for name in menu drawer toast tabs; do
  cat >"src/${name}.css" <<CSS
.${name} { opacity: 0; transform: scale(0); transition: all 450ms ease-in; }
.${name}[data-open] { opacity: 1; transform: scale(1); }
.${name}:hover { transform: translateY(-6px) scale(1.08); }
.${name}-panel { transition: height 600ms ease-in, left 600ms ease-in; }
CSS
done
