# shellcheck shell=bash

SECRET_LABELS=(
  "AWS Access Key"
  "GitHub PAT"
  "GitHub OAuth Token"
  "GitHub App Token"
  "GitHub App Token"
  "GitHub Fine-grained PAT"
  "GitLab PAT"
  "Slack Bot Token"
  "Slack User/App Token"
  "Stripe Key"
  "OpenAI API Key"
  "OpenAI API Key"
  "Private Key (PEM)"
)
SECRET_PATTERNS=(
  '(AKIA|ASIA|ABIA|ACCA)[A-Z0-9]{16}'
  'ghp_[0-9a-zA-Z]{36}'
  'gho_[0-9a-zA-Z]{36}'
  'gh[us]_[0-9a-zA-Z]{36}'
  '(^|[^A-Za-z0-9_])ghs_[A-Za-z0-9._-]{36,}|ghs_([0-9]+_)?eyJ[A-Za-z0-9._-]{20,}'
  'github_pat_[0-9a-zA-Z_]{82}'
  'glpat-[0-9a-zA-Z_-]{20}'
  'xoxb-[0-9]{10,13}-[0-9]{10,13}'
  'xox[pe]-[0-9]{10,13}-'
  '[sr]k_(test|live|prod)_[0-9a-zA-Z]{10,99}'
  'sk-(proj|svcacct|admin)-[A-Za-z0-9_-]{20,}'
  'sk-[A-Za-z0-9]{20,}'
  '-----BEGIN [A-Z ]*PRIVATE KEY-----'
)
# SECRET_NEEDLES[i] lists, split on |, bash globs one of which every match of SECRET_PATTERNS[i]
# contains, so text holding none of them cannot match and skips the grep process.
printf -v _secret_alnum20 '%.0s[A-Za-z0-9]' {1..20}
SECRET_NEEDLES=(
  'AKIA|ASIA|ABIA|ACCA'
  'ghp_'
  'gho_'
  'ghu_|ghs_'
  'ghs_'
  'github_pat_'
  'glpat-'
  'xoxb-'
  'xoxp-|xoxe-'
  'k_test_|k_live_|k_prod_'
  'sk-proj-|sk-svcacct-|sk-admin-'
  "sk-$_secret_alnum20"
  '-----BEGIN '
)
SECRET_NEEDLE_GLOBS=()
for _secret_needle in "${SECRET_NEEDLES[@]}"; do
  while [[ "$_secret_needle" == *'|'* ]]; do
    SECRET_NEEDLE_GLOBS+=("${_secret_needle%%|*}")
    _secret_needle=${_secret_needle#*|}
  done
  SECRET_NEEDLE_GLOBS+=("$_secret_needle")
done
unset _secret_alnum20 _secret_needle

# Returns 1 only when no pattern can match. A readonly LC_ALL, which would leave the globs
# matching in a multibyte locale, returns 0 so grep decides, and so does text longer than
# SECRET_NEEDLE_MAX_LEN, where the globs cost more than a grep process.
SECRET_NEEDLE_MAX_LEN=32768
secrets::may_match() {
  local text="$1" needle rc=1 lc_set=${LC_ALL+x} lc=${LC_ALL-} attr=r
  ((${#text} <= SECRET_NEEDLE_MAX_LEN)) || return 0
  if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 404)); then
    case $- in
      *u*)
        set +u
        eval 'attr=${LC_ALL@a}'
        set -u
        ;;
      *) eval 'attr=${LC_ALL@a}' ;;
    esac
  fi
  [[ $attr != *r* ]] || return 0
  LC_ALL=C
  for needle in "${SECRET_NEEDLE_GLOBS[@]}"; do
    if [[ $text == *$needle* ]]; then
      rc=0
      break
    fi
  done
  { if [[ -n "$lc_set" ]]; then LC_ALL=$lc; else unset LC_ALL; fi; } 2>/dev/null
  return "$rc"
}

secrets::any_match() {
  secrets::may_match "$1" || return 1
  local pattern grep_e_args=()
  for pattern in "${SECRET_PATTERNS[@]}"; do
    grep_e_args+=(-e "$pattern")
  done
  LC_ALL=C grep -qE "${grep_e_args[@]}" < <(printf '%s' "$1") 2>/dev/null
}

secrets::scan_text() {
  local content="$1" lines i
  secrets::any_match "$content" || return 0
  for i in "${!SECRET_PATTERNS[@]}"; do
    lines=$(LC_ALL=C grep -m 3 -nE -- "${SECRET_PATTERNS[$i]}" < <(printf '%s' "$content") 2>/dev/null |
      cut -d: -f1 | tr '\n' ',')
    [[ -z "$lines" ]] || printf '%s (line %s)\n' "${SECRET_LABELS[$i]}" "${lines%,}"
  done
  return 1
}
