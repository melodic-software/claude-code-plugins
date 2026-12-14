#!/usr/bin/env bash
# test-scope: plugins/prototype/skills/explore-directions/assets/variant-switcher.html plugins/prototype/skills/explore-directions/reference/switcher.md
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
skill=$(cd "$here/.." && pwd) || exit 1
asset="$skill/assets/variant-switcher.html"
doc="$skill/reference/switcher.md"

fails=0
ok() { echo "PASS: $1"; }
bad() {
  echo "FAIL: $1"
  fails=$((fails + 1))
}
asset_has() { grep -qE -- "$1" "$asset"; }
doc_text=$(tr -s '\n ' ' ' <"$doc")
doc_has() { grep -qiE -- "$1" <<<"$doc_text"; }

surfaces=$(sed -n 's/^ *--uif-surface: *\(#[0-9a-f]*\);.*/\1/p' "$asset" | tr '\n' ' ')
if [[ "$surfaces" == "#ffffff #1c1d24 " ]] && asset_has '@media \(prefers-color-scheme: dark\)' && asset_has 'background: var\(--uif-surface\)'; then
  ok "the asset is a light pill that turns dark with the system color scheme"
else
  bad "the asset's surfaces changed ($surfaces): update switcher.md's description and this test"
fi
if doc_has 'light surface' && doc_has 'dark one when the system prefers a dark color scheme'; then
  ok "switcher.md describes the light surface and its dark color scheme"
else
  bad "switcher.md does not describe the light surface and its dark color scheme"
fi
if doc_has 'floating dark pill|dark glass|not theme-aware'; then
  bad "switcher.md calls the switcher a fixed dark pill, which the asset is not"
else
  ok "switcher.md does not call the switcher a fixed dark pill"
fi
if doc_has '#vs-variant=B&vs-state=empty' && doc_has 'a reload opens the same view' && asset_has 'history\.replaceState' && asset_has 'vs-variant=' && asset_has 'vs-state='; then
  ok "switcher.md names the fragment keys the asset writes"
else
  bad "switcher.md and the asset disagree on the fragment that keeps the view"
fi
if doc_has 'lives in memory'; then
  bad "switcher.md says the view lives in memory, but the fragment keeps it"
else
  ok "switcher.md does not say the view lives in memory"
fi

if ((fails)); then
  echo "switcher-doc: $fails failed"
  exit 1
fi
echo "switcher-doc: all passed"
