# shellcheck shell=bash

HOME_FOLDER_DIR="${BASH_SOURCE[0]%/*}"
HOME_FOLDER_NO_GITLEAKS=3

home_folder::may_hold() {
  case "$1" in
    */home/* | *[Uu]sers[/\\]* | *[\\]wsl*) return 0 ;;
    *) return 1 ;;
  esac
}

home_folder::find_to() {
  local __hf_found __hf_rc=0
  printf -v "$1" '%s' ''
  home_folder::may_hold "$2" || return 0
  command -v gitleaks >/dev/null 2>&1 || return "$HOME_FOLDER_NO_GITLEAKS"
  __hf_found=$(cd "$HOME_FOLDER_DIR" && printf '%s\n' "$2" |
    gitleaks stdin --config ../../git-hooks/gitleaks-content.toml --enable-rule path-home-folder \
      --gitleaks-ignore-path . --ignore-gitleaks-allow --max-decode-depth 0 --no-banner --log-level error \
      --exit-code 99 --report-format template --report-template home-folder.tmpl --report-path - 2>/dev/null) || __hf_rc=$?
  ((__hf_rc == 0)) && return 0
  ((__hf_rc == 99)) && [[ -n "$__hf_found" ]] || return 1
  printf -v "$1" '%s' "$__hf_found"
}
