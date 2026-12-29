# shellcheck shell=bash
unset STANDARDS_DIR

hook_budget_fixture::write() {
  local folder="$1/info/lefthook-remotes/standards-main/components/check-defaults"
  mkdir -p "$folder"
  printf 'read_git_hook_budget_ms() { printf -v "$1" %%s %s; }\n' "$2" >"$folder/git-hook-budget.sh"
}
