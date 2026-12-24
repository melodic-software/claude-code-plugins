# GENERATED from lib/standards-checkout.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=sh
find_standards_checkout() {
  STANDARDS_REPOSITORY="$2"
  STANDARDS_PROBLEM=""
  sc_name="$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')"
  [ "$sc_name" != melodic-software/standards ] || STANDARDS_REPOSITORY="$sc_name"
  if [ "$sc_name" = melodic-software/standards ] && [ -n "${STANDARDS_DIR:-}" ]; then
    STANDARDS_CHECKOUT="$STANDARDS_DIR"
    [ -f "$STANDARDS_CHECKOUT/$3" ] ||
      standards_problem "STANDARDS_DIR holds no $3" "set it to a checkout of $STANDARDS_REPOSITORY, or unset it"
  else
    find_lefthook_checkout "$1" "$3"
  fi
  [ -z "$STANDARDS_PROBLEM" ]
}

find_lefthook_checkout() {
  sc_common="$(
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
    git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null | tr -d '\r'
  )"
  STANDARDS_CHECKOUT="${sc_common:-$1/.git}/info/lefthook-remotes/${STANDARDS_REPOSITORY##*/}-main"
  if [ ! -d "$STANDARDS_CHECKOUT" ]; then
    standards_problem "this clone has no checkout of $STANDARDS_REPOSITORY" \
      "list it with \`ref: main\` under \`remotes\` in lefthook.yml and run \`lefthook install\`"
  elif ! is_standards_checkout; then
    standards_problem "the folder for $STANDARDS_REPOSITORY holds another repository" \
      "delete that folder, list only $STANDARDS_REPOSITORY under \`remotes\` in lefthook.yml and run \`lefthook install\`"
  elif [ ! -f "$STANDARDS_CHECKOUT/$2" ]; then
    standards_problem "the checkout of $STANDARDS_REPOSITORY holds no $2" \
      "run \`lefthook install\` to update it, or add the file to $STANDARDS_REPOSITORY"
  fi
}

is_standards_checkout() {
  sc_url="$(git config --file "$STANDARDS_CHECKOUT/.git/config" --get remote.origin.url 2>/dev/null | tr -d '\r' | tr '[:upper:]' '[:lower:]')"
  sc_url="${sc_url%/}"
  case "${sc_url%.git}" in
    *[/:]"$sc_name") return 0 ;;
    *) return 1 ;;
  esac
}

standards_problem() {
  STANDARDS_PROBLEM="$1. Fix: $2. Not a fix: removing standards_repository or copying the file here. Looked in $STANDARDS_CHECKOUT"
}
