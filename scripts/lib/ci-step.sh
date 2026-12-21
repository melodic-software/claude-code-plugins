# shellcheck shell=bash

ci_step::read() {
  local step
  step="$(awk -v wname="      - name: $2" -v aname="  - name: $2" -v aname4="    - name: $2" '
    $0 == wname { on = 1; ind = 6; print; next }
    $0 == aname { on = 1; ind = 2; print; next }
    $0 == aname4 { on = 1; ind = 4; print; next }
    on && ind == 6 && /^      - / { exit }
    on && ind == 4 && /^    - / { exit }
    on && ind == 2 && /^  - / { exit }
    on { print }' "$1")"
  awk '
    /^        run: \|$/ { on = 1; cut = 11; next }
    /^      run: \|$/ { on = 1; cut = 9; next }
    /^    run: \|$/ { on = 1; cut = 7; next }
    on && cut == 11 && /^          / { print substr($0, 11); next }
    on && cut == 9 && /^        / { print substr($0, 9); next }
    on && cut == 7 && /^      / { print substr($0, 7); next }
    on && /^[[:blank:]]*$/ { print ""; next }
    on { exit }' <<<"$step" >"$3"
  printf '%s\n' "$step"
  [[ -s "$3" ]]
}

ci_step::abort() {
  fail "no '$2' step with a run: | body in $1"
  test_harness::report
  exit 1
}
