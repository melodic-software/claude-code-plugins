# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'scripts/lib/suite-toolchains.sh is sourced-only\n' >&2
  exit 2
fi

export SUITE_TOOLCHAIN_ORDER="animation duckdb visualcheck browser uidefects lefthook demovideo mediarender"
readonly SUITE_TOOLCHAIN_ORDER

suite_toolchains::map_stream() {
  awk '
    function need(p,   s) {
      s = ""
      # The animation wheels are also where the speech suites get numpy.
      if (p ~ /^plugins\/(animation|speech)\//) s = s " animation"
      if (p ~ /^plugins\/harness-ops\//) s = s " duckdb"
      if (p ~ /^plugins\/testing\/skills\/check-visual-parity\//) s = s " visualcheck"
      if (p ~ /^plugins\/planning\/shared\/tests\/(ui|align)-[a-z]\.test\.sh$/) s = s " browser"
      if (p == "plugins/architecture/scripts/deepening-report-browser.test.sh") s = s " browser"
      if (p == "plugins/testing/evals/ui-defects/harness/harness.test.sh") s = s " browser uidefects"
      if (p ~ /^plugins\/[^\/]+\/git-hooks\/lefthook-remote\.test\.sh$/) s = s " lefthook"
      if (p == "scripts/lefthook-config.test.sh") s = s " lefthook"
      if (p ~ /^plugins\/playwright\/skills\/demo-video\/scripts\/(demo-video(-steps)?\.test\.sh|test_[^\/]*\.py)$/) s = s " demovideo"
      if (p ~ /^(lib\/media-render\/(media-render\.test\.sh|test_[^\/]*\.py)|plugins\/explainer-video\/scripts\/(explainer-video\.test\.sh|test_[^\/]*\.py))$/) s = s " mediarender"
      sub(/^ /, "", s)
      return s
    }
    NF { print $0 "\t" need($0) }
  '
}
