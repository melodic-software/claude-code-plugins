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
  "Anthropic OAuth Token"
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
  'sk-ant-(oat|ort)[0-9]{2}-[A-Za-z0-9_-]{80,}'
)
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
  'sk-ant-oat|sk-ant-ort'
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

SECRET_NEEDLE_MAX_LEN=32768
secrets::may_match() {
  local text="$1" needle rc=1 lc_set=${LC_ALL+x} lc=${LC_ALL-}
  ((${#text} <= SECRET_NEEDLE_MAX_LEN)) || return 0
  [[ :${SHELLOPTS-}: != *:posix:* ]] || return 0
  unset LC_ALL 2>/dev/null || return 0
  LC_ALL=C
  for needle in "${SECRET_NEEDLE_GLOBS[@]}"; do
    if [[ $text == *$needle* ]]; then
      rc=0
      break
    fi
  done
  { if [[ -n "$lc_set" ]]; then export LC_ALL=$lc; else unset LC_ALL; fi; } 2>/dev/null
  return "$rc"
}

SECRET_UNLABELED='a secret pattern (line unknown)'

secrets::any_match() {
  secrets::may_match "$1" || return 1
  local pattern end hits rc=0 grep_e_args=()
  for pattern in "${SECRET_PATTERNS[@]}"; do
    grep_e_args+=(-e "$pattern")
  done
  printf -v end 'secrets-feed-end-%s-%s%s-%s' "$$" "$RANDOM" "$RANDOM" "${SECONDS:-0}"
  hits=$(LC_ALL=C grep -hE "${grep_e_args[@]}" -e "^$end\$" -m 2 \
    < <(printf '%s\n%s\n' "$1" "$end" 2>/dev/null) 2>/dev/null) || rc=$?
  ((rc <= 1)) || return "$rc"
  [[ -n "$hits" ]] || return 2
  [[ "$hits" == "$end" ]] && return 1
  return 0
}

secrets::scan_text() {
  local rc=0
  secrets::any_match "$1" || rc=$?
  ((rc != 1)) || return 0
  ((rc == 0)) || return "$rc"
  secrets::label_matches "$1"
  return 1
}

secrets::label_matches() {
  local content="$1" lines i found=0
  for i in "${!SECRET_PATTERNS[@]}"; do
    lines=$(LC_ALL=C grep -m 3 -nE -- "${SECRET_PATTERNS[$i]}" < <(printf '%s' "$content" 2>/dev/null) 2>/dev/null |
      cut -d: -f1 | tr '\n' ',')
    [[ -n "$lines" ]] || continue
    found=1
    printf '%s (line %s)\n' "${SECRET_LABELS[$i]}" "${lines%,}"
  done
  ((found)) || printf '%s\n' "$SECRET_UNLABELED"
}
