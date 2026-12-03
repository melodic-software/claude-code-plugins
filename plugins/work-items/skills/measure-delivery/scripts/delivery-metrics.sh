#!/usr/bin/env bash
# Exit codes:
#   0   report written (or candidate-handoff/v1 envelope written, including partial/gap)
#   2   usage: a missing, repeated or unknown argument, or a malformed value
#   3   a git read failed (without --json/--handoff-json)
#   8   prerequisite missing: git or jq is not on PATH (without --json/--handoff-json)

set -uo pipefail

now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$ms"
  else
    printf '%s000\n' "$(date +%s)"
  fi
}

START_MS="$(now_ms)"

err() { printf 'delivery-metrics: %s\n' "$*" >&2; }
usage() {
  cat <<'TXT'
The five DORA delivery metrics for one repository's default branch, as a team trend, from git history alone.

Usage: delivery-metrics.sh [--repo <dir>] [--branch <ref>] [--since <YYYY-MM-DD>] [--until <YYYY-MM-DD>] [--bucket week|month] [--deploy-signal merge-to-default-branch] [--json|--handoff-json] [--unattended]
  --repo           repository directory (default: the current directory)
  --branch         the default branch ref (default: what origin/HEAD names)
  --since          first UTC day of the window (default: the 84 days ending with --until)
  --until          last UTC day of the window, inclusive (default: now)
  --bucket         trend period: week (ISO weeks, Monday start) or month
  --deploy-signal  what counts as a deployment; only merge-to-default-branch
  --json           print a candidate-handoff/v1 envelope to stdout (alias: --handoff-json)
  --unattended     strictly read-only with no prompts; missing prerequisites become gaps[] under --json

Exit 0 report/envelope written; 2 usage; 3 a git read failed; 8 git or jq not on PATH.
TXT
}

REPO="." BRANCH="" SINCE="" UNTIL="" BUCKET="" SIGNAL="" SEEN=" "
HANDOFF_JSON=0 UNATTENDED=0
while (($#)); do
  case "$1" in
    --repo | --branch | --since | --until | --bucket | --deploy-signal)
      (($# >= 2)) || {
        err "$1 requires a value"
        exit 2
      }
      [[ "$SEEN" != *" $1 "* ]] || {
        err "$1 given twice"
        exit 2
      }
      SEEN+="$1 "
      case "$1" in
        --repo) REPO="$2" ;;
        --branch) BRANCH="$2" ;;
        --since) SINCE="$2" ;;
        --until) UNTIL="$2" ;;
        --bucket) BUCKET="$2" ;;
        --deploy-signal) SIGNAL="$2" ;;
        *) ;;
      esac
      shift 2
      ;;
    --json | --handoff-json)
      [[ "$SEEN" != *" --json "* ]] || {
        err "$1 given twice"
        exit 2
      }
      SEEN+="--json "
      HANDOFF_JSON=1
      shift
      ;;
    --unattended)
      [[ "$SEEN" != *" --unattended "* ]] || {
        err "--unattended given twice"
        exit 2
      }
      SEEN+="--unattended "
      UNATTENDED=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      err "unknown argument: $1"
      exit 2
      ;;
  esac
done

SIGNAL="${SIGNAL:-merge-to-default-branch}"
[[ "$SIGNAL" == merge-to-default-branch ]] || {
  err "--deploy-signal must be merge-to-default-branch"
  exit 2
}
BUCKET="${BUCKET:-week}"
[[ "$BUCKET" == week || "$BUCKET" == month ]] || {
  err "--bucket must be week or month"
  exit 2
}
[[ -d "$REPO" ]] || {
  err "--repo is not a directory: $REPO"
  exit 2
}

elapsed_ms() {
  local end diff
  end="$(now_ms)"
  diff=$((end - START_MS))
  ((diff < 0)) && diff=0
  printf '%s\n' "$diff"
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  printf '%s' "$s"
}

repo_identity() {
  local abs url=""
  abs="$(cd "$REPO" && pwd -P)"
  if command -v git >/dev/null 2>&1; then
    url="$(git -C "$REPO" remote get-url origin 2>/dev/null || true)"
  fi
  if [[ -n "$url" ]]; then
    url="${url%.git}"
    if [[ "$url" =~ ^https?://[^/]+/(.+)$ ]]; then
      printf '%s\n' "${BASH_REMATCH[1]}"
      return 0
    elif [[ "$url" =~ ^ssh://[^/]+/(.+)$ ]]; then
      printf '%s\n' "${BASH_REMATCH[1]}"
      return 0
    elif [[ "$url" =~ ^[^@]+@[^:]+:(.+)$ ]]; then
      printf '%s\n' "${BASH_REMATCH[1]}"
      return 0
    fi
    printf '%s\n' "$url"
    return 0
  fi
  printf '%s\n' "$abs"
}

emit_gap() {
  local code="$1" surface="$2" detail="$3" repo_id ms
  repo_id="$(repo_identity)"
  ms="$(elapsed_ms)"
  if command -v jq >/dev/null 2>&1; then
    jq -n \
      --arg repo "$repo_id" \
      --argjson elapsed "$ms" \
      --arg code "$code" \
      --arg surface "$surface" \
      --arg detail "$detail" '{
        schema_version: "candidate-handoff/v1",
        producer: {
          plugin: "work-items",
          skill: "measure-delivery",
          script: "skills/measure-delivery/scripts/delivery-metrics.sh"
        },
        repo: $repo,
        status: "gap",
        elapsed_ms: $elapsed,
        candidates: [],
        gaps: [{code: $code, surface: $surface, detail: $detail}]
      }'
  else
    printf '{"schema_version":"candidate-handoff/v1","producer":{"plugin":"work-items","skill":"measure-delivery","script":"skills/measure-delivery/scripts/delivery-metrics.sh"},"repo":"%s","status":"gap","elapsed_ms":%s,"candidates":[],"gaps":[{"code":"%s","surface":"%s","detail":"%s"}]}\n' \
      "$(json_escape "$repo_id")" "$ms" "$(json_escape "$code")" "$(json_escape "$surface")" "$(json_escape "$detail")"
  fi
  exit 0
}

for tool in git jq; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    if ((HANDOFF_JSON)); then
      emit_gap "tool-missing" "$tool" "$tool is not on PATH, so delivery metrics could not be read"
    fi
    err "$tool is not on PATH"
    exit 8
  fi
done

day_epoch() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  jq -n --arg d "$1" '$d + "T00:00:00Z" | fromdateiso8601' 2>/dev/null
}
if [[ -n "$UNTIL" ]]; then
  until_start="$(day_epoch "$UNTIL")" || {
    err "--until must be a YYYY-MM-DD date"
    exit 2
  }
  UNTIL_EPOCH=$((until_start + 86400))
else
  UNTIL_EPOCH="$(date +%s)"
fi
if [[ -n "$SINCE" ]]; then
  SINCE_EPOCH="$(day_epoch "$SINCE")" || {
    err "--since must be a YYYY-MM-DD date"
    exit 2
  }
else
  SINCE_EPOCH=$(((UNTIL_EPOCH - 84 * 86400) / 86400 * 86400))
fi
((SINCE_EPOCH < UNTIL_EPOCH)) || {
  err "--since must come before --until"
  exit 2
}

if ! git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if ((HANDOFF_JSON)); then
    emit_gap "not-a-repository" "git" "$REPO is not inside a git work tree"
  fi
  err "--repo is not inside a git work tree: $REPO"
  exit 2
fi

if [[ -z "$BRANCH" ]]; then
  if ! BRANCH="$(git -C "$REPO" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"; then
    if ((HANDOFF_JSON)); then
      emit_gap "default-branch-unresolved" "git origin/HEAD" "origin/HEAD names no default branch and no --branch was passed"
    fi
    err "origin/HEAD names no default branch; pass --branch"
    exit 2
  fi
fi
[[ "$BRANCH" =~ ^[A-Za-z0-9._/-]+$ && "$BRANCH" != -* ]] || {
  err "--branch is not a usable ref name: $BRANCH"
  exit 2
}
if ! git -C "$REPO" rev-parse --verify --quiet "$BRANCH^{commit}" >/dev/null; then
  if ((HANDOFF_JSON && UNATTENDED)); then
    emit_gap "branch-unresolved" "git ref" "--branch $BRANCH does not resolve to a commit"
  fi
  err "--branch does not resolve to a commit: $BRANCH"
  exit 2
fi

TMP="$(mktemp -d)" || {
  ((HANDOFF_JSON)) && emit_gap "temp-dir-failed" "filesystem" "could not create temporary directory"
  exit 3
}
trap 'rm -rf "$TMP"' EXIT

if ! git -C "$REPO" log --first-parent --format='%H%x1f%at%x1f%ct%x1f%s%x1e' \
  "$BRANCH" -- >"$TMP/deploys"; then
  ((HANDOFF_JSON)) && emit_gap "git-read-failed" "git log" "git log failed on $BRANCH"
  err "git log failed on $BRANCH"
  exit 3
fi

if ! git -C "$REPO" log --first-parent --fixed-strings --regexp-ignore-case --grep='reverts' \
  --format='%H%x1f%ct%x1f%b%x1e' "$BRANCH" -- >"$TMP/bodies"; then
  ((HANDOFF_JSON)) && emit_gap "git-read-failed" "git log" "git log failed reading revert bodies on $BRANCH"
  err "git log failed reading revert bodies on $BRANCH"
  exit 3
fi

if ! git -C "$REPO" log --first-parent --merges --format='%H %ct %P' "$BRANCH" -- >"$TMP/merges"; then
  ((HANDOFF_JSON)) && emit_gap "git-read-failed" "git log" "git log failed listing the merges on $BRANCH"
  err "git log failed listing the merges on $BRANCH"
  exit 3
fi
: >"$TMP/members"
: >"$TMP/member_msgs"
while read -r sha ct first rest; do
  ((ct >= SINCE_EPOCH)) || continue
  read -r -a others <<<"$rest"
  if ! git -C "$REPO" log --format="$sha%x09%H%x09%at" "${others[@]}" "^$first" -- >>"$TMP/members" ||
    ! git -C "$REPO" log --format="$sha%x1f%B%x1e" "${others[@]}" "^$first" -- >>"$TMP/member_msgs"; then
    ((HANDOFF_JSON)) && emit_gap "git-read-failed" "git log" "git log failed for the commits merged by $sha"
    err "git log failed for the commits merged by $sha"
    exit 3
  fi
done <"$TMP/merges"

if ! jq -rn --rawfile bodies "$TMP/bodies" --rawfile member_msgs "$TMP/member_msgs" \
  --argjson since "$SINCE_EPOCH" '
  def records: split("\u001e") | map(ltrimstr("\n") | select(length > 0) | split("\u001f"));
  (($bodies | records | map(select((.[1] | tonumber) >= $since) | [.[0], (.[2] // "")]))
   + ($member_msgs | records | map([.[0], (.[1] // "")])))[]
  | .[0] as $d | .[1] | scan("This reverts (?:commit )?([0-9a-f]{40})") | "\($d)\t\(.[0])"
' >"$TMP/named"; then
  ((HANDOFF_JSON)) && emit_gap "revert-parse-failed" "jq" "could not read the revert lines"
  err "could not read the revert lines"
  exit 3
fi
: >"$TMP/reachable"
while IFS=$'\t' read -r deploy named; do
  if git -C "$REPO" merge-base --is-ancestor "$named" "$deploy^1" 2>/dev/null; then
    printf '%s\t%s\n' "$deploy" "$named" >>"$TMP/reachable"
  fi
done < <(sort -u "$TMP/named")

IS_SHALLOW="$(git -C "$REPO" rev-parse --is-shallow-repository 2>/dev/null || echo false)"
REPO_ID="$(repo_identity)"
ELAPSED_NOW="$(elapsed_ms)"

jq -n \
  --rawfile raw "$TMP/deploys" \
  --rawfile bodies "$TMP/bodies" \
  --rawfile members "$TMP/members" \
  --rawfile member_msgs "$TMP/member_msgs" \
  --rawfile reachable "$TMP/reachable" \
  --argjson since "$SINCE_EPOCH" \
  --argjson until "$UNTIL_EPOCH" \
  --arg bucket "$BUCKET" \
  --arg branch "$BRANCH" \
  --arg signal "$SIGNAL" \
  --argjson handoff "$HANDOFF_JSON" \
  --arg repo_id "$REPO_ID" \
  --arg shallow "$IS_SHALLOW" \
  --argjson elapsed_ms "$ELAPSED_NOW" '
# The US/RS-delimited git log records, each split into its fields.
def records: split("\u001e") | map(ltrimstr("\n") | select(length > 0) | split("\u001f"));
def median: sort | length as $n
  | if $n == 0 then null
    elif $n % 2 == 1 then .[($n - 1) / 2]
    else (.[$n / 2 - 1] + .[$n / 2]) / 2 end;
def hours: if . == null then null else (. / 36 | round) / 100 end;
def ratio($part; $whole): if $whole == 0 then null else ($part / $whole * 10000 | round) / 10000 end;
def pct($r): if $r == null then "n/a" else "\(($r * 1000 | round) / 10)%" end;
def period:
  if $bucket == "week"
  then (345600 + (((. - 345600) / 604800) | floor) * 604800) | todate | .[0:10]
  else todate | .[0:7] end;
def stats: {
  deployments: length,
  change_lead_time_hours_median: (map(.lead) | median | hours),
  squash_same_timestamp_share: ratio(map(select(.same_ts)) | length; length),
  failed_deployments: (map(select(.failed)) | length),
  change_fail_rate: ratio(map(select(.failed)) | length; length),
  failed_deployment_recovery_time_hours_median:
    (map(select(.recovery != null) | .recovery) | median | hours),
  rework_deployments: (map(select(.rework)) | length),
  deployment_rework_rate: ratio(map(select(.rework)) | length; length),
  unresolved_reverts: (map(select(.unresolved)) | length)
};
# A revert subject: `Revert "<subject>"` as git writes it, or Conventional Commits `revert:` / `revert(<scope>):`.
def revert_form: test("^Revert \"") or test("^revert(\\([^)]*\\))?!?: ");
# A squash subject without its trailing own pull request number.
def strip_own_ref: sub(" *\\(#[0-9]+\\)$"; "");

($raw | records | map({sha: .[0], at: (.[1] | tonumber), ct: (.[2] | tonumber), subject: (.[3] // "")})) as $all
| ($bodies | records | map(select((.[1] | tonumber) >= $since))
   | reduce .[] as $b ({}; .[$b[0]] = ($b[2] // ""))) as $body_by_sha
| ($all | map(select(.ct >= $since))) as $scope
# Each squash landing by the pull request number that ends its subject.
| (reduce ($all[] | {n: (.subject | capture("\\(#(?<n>[0-9]+)\\)$").n), sha, ct}) as $p ({}; .[$p.n] = $p)) as $by_pr
| ($members | split("\n") | map(select(length > 0) | split("\t")
  | {deploy: .[0], sha: .[1], at: (.[2] | tonumber)})) as $mem
| (reduce $all[] as $d ({}; .[$d.sha] = $d.sha)
   | reduce $mem[] as $m (.; .[$m.sha] //= $m.deploy)) as $owner
| (reduce $mem[] as $m ({}; .[$m.deploy] += [$m.at])) as $member_at
| ($member_msgs | records) as $msgs
| (reduce $msgs[] as $m ({}; .[$m[0]] += "\n" + ($m[1] // ""))) as $member_text
| (reduce $msgs[] as $m ({}; .[$m[0]] += [($m[1] // "") | split("\n")[0]])) as $member_subjects
| (reduce ($reachable | split("\n") | map(select(length > 0)))[] as $p ({}; .[$p] = true)) as $reach
# Candidate subject strings that revert subjects may look up in $all.
| def candidate_subjects($s):
    [$s
      | (capture("^Revert \"(?<s>.*)\"").s,
         (select(test("^revert(\\([^)]*\\))?!?: "))
          | sub("^revert(\\([^)]*\\))?!?: *"; "")
          | (capture("\"(?<s>.*)\"").s, ., strip_own_ref)))];
  (reduce (
     ($scope[] | select(.subject | revert_form) | candidate_subjects(.subject)[]),
     ($member_subjects[]?[]? | select(revert_form) | candidate_subjects(.)[])
   ) as $k ({}; .[$k] = true)) as $wanted_subjects
# O(N) subject index filtered strictly to subjects referenced by reverts.
| (if ($wanted_subjects | length) == 0 then {}
   else reduce $all[] as $d ({};
     (if $wanted_subjects[$d.subject] then .[$d.subject] += [{sha: $d.sha, ct: $d.ct}] else . end)
     | ($d.subject | strip_own_ref) as $s
     | if $s != $d.subject and $wanted_subjects[$s] then .[$s] += [{sha: $d.sha, ct: $d.ct}] else . end)
   end) as $by_subject
| ($scope | map(. as $r
    | ($body_by_sha[$r.sha] // "") as $body
    | ($member_text[$r.sha] // "") as $m_text
    # The latest earlier deployment, not this one, whose subject, with or
    # without its trailing pull request number, is $s.
    | def subject_target($s):
        ($by_subject[$s] // [])
        | map(select(.ct <= $r.ct and .sha != $r.sha))
        | max_by(.ct) | .sha | select(. != null);
    # The deployments a revert subject names: the quoted subject of `Revert "<s>"`
    # or `revert(<scope>): ... "<s>"`, or the text after `revert(<scope>): `.
    def subject_targets($s): [candidate_subjects($s)[] | subject_target(.)] | unique;
    (if $body == "" and $m_text == "" then []
       else [$body + "\n" + $m_text | scan("This reverts (?:commit )?([0-9a-f]{40})") | .[0]]
            | unique | map(select(($owner[.] // "") != $r.sha and $reach[$r.sha + "\t" + .] == true))
       end) as $named
    | ($named | map($owner[.] // empty) | unique) as $by_sha
    | (.subject | revert_form) as $own_revert
    # Pull requests a revert names: `Reverts [owner/repo]#<n>` in its body, or a
    # `(#<n>` group in its subject other than its own trailing number.
    | (if $own_revert and ($by_sha | length) == 0 then
         [($body | scan("(?i)(?:^|[^A-Za-z0-9_])reverts[ \t]+(?:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)?#([0-9]+)") | .[0]),
          (.subject | strip_own_ref | scan("\\(#([0-9]+)") | .[0])]
         | unique | map($by_pr[.] // empty | select(.ct <= $r.ct and .sha != $r.sha) | .sha) | unique
       else [] end) as $pr_targets
    # A merged commit titled as a revert counts when it names an earlier deployment.
    | (if ($member_subjects[$r.sha] // [] | length) > 0 then
         [($member_subjects[$r.sha] // [])[] | select(revert_form) | subject_targets(.)[]] | unique
       else [] end) as $member_targets
    | (if ($by_sha | length) > 0 then $by_sha
       elif $own_revert and ($pr_targets | length) > 0 then $pr_targets
       elif $own_revert then subject_targets(.subject)
       else $member_targets
       end) as $targets
    | . + {targets: $targets,
           rework: (($named | length) > 0 or $own_revert or ($member_targets | length) > 0),
           unresolved: ($own_revert and ($targets | length) == 0)})) as $graded
# O(N) revert-target index: target deployment SHA -> list of reverting deployment timestamps.
| (reduce $graded[] as $r ({};
     reduce $r.targets[] as $t (.; .[$t] += [$r.ct]))) as $revert_cts
| ($graded | map(select(.ct < $until)) | map(. as $d
    | ([$revert_cts[$d.sha][]? | select(. >= $d.ct)] | min) as $fixed_at
    | (($member_at[$d.sha] // []) | length == 0) as $no_members
    | {ct,
       rework,
       unresolved,
       same_ts: ($d.at == $d.ct and $no_members),
       lead: ([(([$d.at] + ($member_at[$d.sha] // [])) | min) as $start | $d.ct - $start, 0] | max),
       failed: ($fixed_at != null),
       recovery: (if $fixed_at == null then null else $fixed_at - $d.ct end),
       period: (.ct | period)})) as $reported
| (reduce $reported[] as $d ({}; .[$d.period] += [$d])) as $by_period
| (($until - $since) / 86400) as $days
| ($reported | stats + {deployments_per_week: ((length * 7 / $days * 100 | round) / 100)}) as $totals
| (reduce range($since; $until; 86400) as $day ({};
     ([($day + 86400), $until] | min) as $end
     | .[$day | period] += (($end - $day) / 86400))) as $period_days
| ([range($since; $until; 86400) | period] | unique
   | map(. as $p | {period: $p} + (($by_period[$p] // []) | stats))) as $trend
| (if $totals.squash_same_timestamp_share != null and $totals.squash_same_timestamp_share >= 0.5
   then "squash landings share author and committer timestamps (at == ct); git change lead time reads low, use --pr-cycle-time for PR open-to-merged cycle time"
   else null end) as $caveat
| if $handoff == 0 then
    {
      deploy_signal: $signal,
      branch: $branch,
      bucket: $bucket,
      since: ($since | todate | .[0:10]),
      until: ($until - 1 | todate | .[0:10]),
      lead_time_caveat: $caveat,
      totals: $totals,
      trend: $trend
    }
  else
    ([
      (if $shallow == "true" then {
         code: "history-shallow",
         surface: "git history",
         detail: "repository clone is shallow; delivery metrics and revert resolution may miss earlier history"
       } else empty end),
      (if $caveat != null then {
         code: "squash-timestamps-collapsed",
         surface: "git author/committer timestamps",
         detail: "\(pct($totals.squash_same_timestamp_share)) of deployments have identical author and committer timestamps (at == ct); git change lead time reads low; run --pr-cycle-time for PR open-to-merged cycle time"
       } else empty end)
    ]) as $gaps
    | ($trend | map(select(.deployments > 0))) as $active
    | (if ($trend | length) >= 2 and $totals.deployments >= 4 then
         (($trend | length) / 2 | floor) as $cal_half
         | $trend[0:$cal_half] as $cal_early
         | $trend[($trend | length) - $cal_half:] as $cal_recent
         | ($cal_early | map(.deployments) | add // 0) as $ce_dep
         | ($cal_recent | map(.deployments) | add // 0) as $cr_dep
         | ($cal_early | map($period_days[.period] // 0) | add // 0) as $ce_days
         | ($cal_recent | map($period_days[.period] // 0) | add // 0) as $cr_days
         | (if $bucket == "week" then 7 else 30 end) as $unit_days
         | (if $ce_days > 0 then (($ce_dep / $ce_days * $unit_days) * 100 | round) / 100 else 0 end) as $e_freq
         | (if $cr_days > 0 then (($cr_dep / $cr_days * $unit_days) * 100 | round) / 100 else 0 end) as $r_freq
         | (if ($active | length) >= 2 then
              (($active | length) / 2 | floor) as $half
              | $active[0:$half] as $early
              | $active[($active | length) - $half:] as $recent
              | ($early | map(.deployments) | add) as $e_dep
              | ($recent | map(.deployments) | add) as $r_dep
              | {
                  e_cfr: ratio($early | map(.failed_deployments) | add; $e_dep),
                  r_cfr: ratio($recent | map(.failed_deployments) | add; $r_dep),
                  e_rr: ratio($early | map(.rework_deployments) | add; $e_dep),
                  r_rr: ratio($recent | map(.rework_deployments) | add; $r_dep),
                  e_lead: ($early | map(select(.change_lead_time_hours_median != null) | .change_lead_time_hours_median) | median),
                  r_lead: ($recent | map(select(.change_lead_time_hours_median != null) | .change_lead_time_hours_median) | median)
                }
            else
              {e_cfr: null, r_cfr: null, e_rr: null, r_rr: null, e_lead: null, r_lead: null}
            end) as $obs
         | $obs.e_cfr as $e_cfr
         | $obs.r_cfr as $r_cfr
         | $obs.e_rr as $e_rr
         | $obs.r_rr as $r_rr
         | $obs.e_lead as $e_lead
         | $obs.r_lead as $r_lead
         | (if $shallow == "true" then "medium-low" else "medium-high" end) as $base_conf
         | [
             (if ($totals.squash_same_timestamp_share // 0) < 0.5
                 and $e_lead != null and $r_lead != null
                 and ($r_lead - $e_lead) >= 1
                 and (($e_lead == 0 and $r_lead >= 2) or ($e_lead > 0 and $r_lead >= $e_lead * 1.25))
              then {
                id: "delivery-throughput:change-lead-time",
                dimension: "delivery-throughput",
                summary: "Git change lead time increased from \($e_lead)h to \($r_lead)h across \($bucket) periods",
                locations: [{path: "."}],
                evidence: "Median git lead time rose from \($e_lead)h (early half) to \($r_lead)h (recent half) over \($totals.deployments) deployments; counter-metrics: change fail rate \(pct($totals.change_fail_rate)) (\($totals.failed_deployments) failed), rework rate \(pct($totals.deployment_rework_rate)) (\($totals.rework_deployments) rework, \($totals.unresolved_reverts) unresolved reverts)",
                rung: 2,
                confidence: $base_conf,
                metrics: {
                  early_median_hours: $e_lead,
                  recent_median_hours: $r_lead,
                  window_median_hours: $totals.change_lead_time_hours_median,
                  deployments: $totals.deployments,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments,
                  unresolved_reverts: $totals.unresolved_reverts
                },
                size_hint: "M",
                human_gated: true
              } else empty end),
             (if ($totals.failed_deployments >= 2 and $e_cfr != null and $r_cfr != null and ($r_cfr - $e_cfr) >= 0.05)
                 or ($totals.failed_deployments >= 3 and ($totals.change_fail_rate // 0) >= 0.15)
              then {
                id: "delivery-throughput:change-fail-rate",
                dimension: "delivery-throughput",
                summary: "Change fail rate is elevated or rising (\(pct($totals.change_fail_rate)) over window)",
                locations: [{path: "."}],
                evidence: "Change fail rate moved from \(pct($e_cfr)) (early half) to \(pct($r_cfr)) (recent half), totaling \($totals.failed_deployments)/\($totals.deployments) failed deployments; counter-metrics: \($totals.deployments_per_week) deployments/week, rework rate \(pct($totals.deployment_rework_rate)), unresolved reverts \($totals.unresolved_reverts)",
                rung: 2,
                confidence: (if $shallow == "true" or $totals.unresolved_reverts > 0 then "medium-low" else "medium-high" end),
                metrics: {
                  early_change_fail_rate: $e_cfr,
                  recent_change_fail_rate: $r_cfr,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  deployments: $totals.deployments,
                  deployments_per_week: $totals.deployments_per_week,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments,
                  unresolved_reverts: $totals.unresolved_reverts
                },
                size_hint: "M",
                human_gated: true
              } else empty end),
             (if ($totals.rework_deployments >= 2 and $e_rr != null and $r_rr != null and ($r_rr - $e_rr) >= 0.05)
                 or ($totals.rework_deployments >= 3 and ($totals.deployment_rework_rate // 0) >= 0.15)
              then {
                id: "delivery-throughput:rework-rate",
                dimension: "delivery-throughput",
                summary: "Deployment rework rate is elevated or rising (\(pct($totals.deployment_rework_rate)) over window)",
                locations: [{path: "."}],
                evidence: "Rework rate moved from \(pct($e_rr)) (early half) to \(pct($r_rr)) (recent half), totaling \($totals.rework_deployments)/\($totals.deployments) rework deployments; counter-metrics: change fail rate \(pct($totals.change_fail_rate)) (\($totals.failed_deployments) failed), unresolved reverts \($totals.unresolved_reverts), \($totals.deployments_per_week) deployments/week",
                rung: 2,
                confidence: $base_conf,
                metrics: {
                  early_rework_rate: $e_rr,
                  recent_rework_rate: $r_rr,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments,
                  deployments: $totals.deployments,
                  deployments_per_week: $totals.deployments_per_week,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  unresolved_reverts: $totals.unresolved_reverts
                },
                size_hint: "M",
                human_gated: true
              } else empty end),
             (if $e_freq >= 2 and $r_freq <= $e_freq * 0.7
              then {
                id: "delivery-throughput:deployment-frequency",
                dimension: "delivery-throughput",
                summary: "Deployment frequency dropped from \($e_freq) to \($r_freq) per \($bucket)",
                locations: [{path: "."}],
                evidence: "Average deployments per \($bucket) fell from \($e_freq) (early half) to \($r_freq) (recent half); counter-metrics: change fail rate \(pct($totals.change_fail_rate)) (\($totals.failed_deployments) failed), rework rate \(pct($totals.deployment_rework_rate)) (\($totals.rework_deployments) rework)",
                rung: 2,
                confidence: $base_conf,
                metrics: {
                  early_deployments_per_period: $e_freq,
                  recent_deployments_per_period: $r_freq,
                  deployments_per_week: $totals.deployments_per_week,
                  deployments: $totals.deployments,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments
                },
                size_hint: "M",
                human_gated: true
              } else empty end)
           ]
       else [] end) as $candidates
    | {
        schema_version: "candidate-handoff/v1",
        producer: {
          plugin: "work-items",
          skill: "measure-delivery",
          script: "skills/measure-delivery/scripts/delivery-metrics.sh"
        },
        repo: $repo_id,
        status: (if ($gaps | length) == 0 then "ok" else "partial" end),
        elapsed_ms: $elapsed_ms,
        candidates: $candidates,
        gaps: $gaps
      }
  end
' || {
  ((HANDOFF_JSON)) && emit_gap "compute-failed" "jq" "could not compute the report"
  err "could not compute the report"
  exit 3
}
