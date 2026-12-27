#!/bin/sh
# guardrails-commit-msg-convention v2
set -u

msg_file="${1:-}"
[ -f "$msg_file" ] || exit 0

case "$0" in
  */*) here="${0%/*}" ;;
  *) here=. ;;
esac
resolver="$here/resolve-convention-pattern.sh"
[ -f "$resolver" ] || [ ! -d "$here/../hooks" ] || resolver="$here/../hooks/resolve-convention-pattern.sh"
if [ ! -s "$resolver" ]; then
  printf 'guardrails: resolve-convention-pattern.sh is missing or empty in %s, so the commit-msg convention check did not run. Fix: restore it from Git or run the sync that writes it; for an installed or fetched hook, repeat the install with --force (lefthook install --force for a folder in lefthook-remotes); for an installed plugin, uninstall that plugin and install it again. Not a fix: skipping the hook or writing the file by hand.\n' \
    "$(cd "${resolver%/*}" && pwd)" >&2
  exit 0
fi

repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
errf="$(mktemp 2>/dev/null)" || errf=/dev/null
subject_ere="$(sh "$resolver" "$repo_root" subject_pattern 2>"$errf")"
rc=$?
if [ "$rc" -ne 0 ]; then
  err="$(tr '\r\n\t' '   ' <"$errf")"
  err="${err#"${err%%[![:space:]]*}"}"
  err="${err%"${err##*[![:space:]]}"}"
  [ "$errf" = /dev/null ] || rm -f "$errf"
  if [ -n "$err" ] || [ "$rc" -ne 1 ]; then
    [ -n "$err" ] || err="exit status $rc, no message"
    shown="$(printf '%.1000s' "$err")"
    more=""
    [ "$shown" = "$err" ] || more=" (cut at 1000 bytes)"
    printf 'guardrails: the commit-msg convention check did not run, so this subject was not checked. The convention resolver reported "%s"%s.\n' "$shown" "$more" >&2
  fi
  exit 0
fi
[ "$errf" = /dev/null ] || rm -f "$errf"
[ -n "$subject_ere" ] || exit 0

comment_char="$(git config --get core.commentChar 2>/dev/null || true)"
case "$comment_char" in
  "" | auto) comment_char="#" ;;
  *) ;;
esac
case "$(git config --get commit.cleanup 2>/dev/null || true)" in
  strip) strip=1 ;;
  verbatim | whitespace | scissors) strip=0 ;;
  *) if [ "${GIT_EDITOR:-}" = ":" ]; then strip=0; else strip=1; fi ;;
esac

cr="$(printf '\r')"
subject=""
while IFS= read -r line || [ -n "$line" ]; do
  line="${line%"$cr"}"
  [ -n "$line" ] || continue
  if [ "$strip" -eq 1 ]; then
    case "$line" in
      "$comment_char"*) continue ;;
      *) ;;
    esac
  fi
  subject="$line"
  break
done <"$msg_file"

[ -n "$subject" ] || exit 0

case "$subject" in
  "fixup! "* | "squash! "* | "amend! "* | "Merge "* | 'Revert "'* | 'Reapply "'*) exit 0 ;;
  *) ;;
esac

grep -Eq -- "$subject_ere" <<EOF && exit 0
$subject
EOF
layer="$(sh "$resolver" --layer "$repo_root" subject_pattern 2>/dev/null)" || layer=""
own_pattern=""
pattern_key="subject_pattern"
case "$layer" in
  docs/conventions/source-control.local.yaml | */docs/conventions/source-control.local.yaml)
    owner="your personal convention"
    fix="edit $layer, which only you read"
    ;;
  automation.json)
    owner="the team convention"
    pattern_key="conventions.sourceControl.subjectPattern"
    fix="change conventions.sourceControl.subjectPattern in $layer through a pull request"
    ;;
  *)
    [ -n "$layer" ] || layer="the team convention file"
    owner="the team convention"
    fix="change it in $layer through a pull request"
    case "$layer" in
      "components/commit-convention/commit-convention.yml of "?*)
        own_pattern="If only this repository needs another pattern, set conventions.sourceControl.subjectPattern in automation.json or set subject_pattern in docs/conventions/source-control.yaml through a pull request."
        ;;
      *) ;;
    esac
    ;;
esac
{
  printf 'guardrails: the commit subject does not match %s.\n' "$owner"
  printf '  subject: %s\n' "$subject"
  printf '  pattern: %s   (%s in %s)\n' "$subject_ere" "$pattern_key" "$layer"
  echo "Rewrite the subject to match the pattern and commit again. If the pattern"
  printf 'itself is wrong, %s.\n' "$fix"
  [ -z "$own_pattern" ] || printf '%s\n' "$own_pattern"
  echo "Not a fix: loosening a pattern so that this subject passes, or skipping the hook."
} >&2
exit 1
