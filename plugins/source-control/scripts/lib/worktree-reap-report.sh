#!/usr/bin/env bash
# shellcheck disable=SC2016 # jq variables, not shell expansions
REPORT_JQ='
  def kv: (. // {}) | to_entries | map("\(.key)=\(.value)") | join(" ") | if . == "" then "none" else . end;
  (map(select(.type == "worktree"))) as $w
  | ((map(select(.type == "run")) | .[0]) // {}) as $r
  | ((map(select(.type == "lane")) | .[-1]) // null) as $l
  | ($w | map(select(.outcome == "kept")) | group_by(.reason)
      | map("\(.[0].reason)=\(length)") | join(" ")) as $sk
  | ($w | group_by(.verdict) | map("\(.[0].verdict)=\(length)") | join(" ")) as $vc
  | ($w | map(select(.outcome == "remove-failed" or .outcome == "husk")) | length) as $fl
  | ($r.memory_cgroup // "unknown") as $cg
  | ($r.stale_work // []) as $sw
  | "gh calls \($r.gh_calls)" as $gc
  | "verdicts: \(if $vc == "" then "none" else $vc end)",
    "phases: \(($r.phases_ms // {}) | to_entries | map("\(.key)=\(.value)ms") | join(" "))",
    "cached verdicts: \($r.cached // 0) of \($w | length)",
    "lane releases consumed: \($w | map(select(.reason == "released" and (.outcome == "removed" or .outcome == "would-remove"))) | length)",
    (if $l then "review lane: judged \($l.judged) (release \($l.release), keep \($l.keep), published \($l.published // 0), publish deferred \($l.publish_deferred // 0), outside the schema \($l.schema_invalid)); skipped \($l.skipped | kv); errors \($l.errors | kv); stopped on \(if ($l.stopped_on // "") == "" then "nothing" else $l.stopped_on end); keep verdicts by reason \($l.keeps | kv)" else empty end),
    "memory peak: \($r.memory_peak // "unknown") bytes\(if $cg == "unknown" then "" elif ($cg | endswith(".service")) then " (cgroup \($cg))" else " (cgroup \($cg), not the reap service own scope)" end)",
    "stale .work: \($sw | length) item(s), \($sw | map(.kib) | add // 0) KiB",
    (($r.recovery // {}) as $rc | "recovery: \($rc.refs // 0) ref(s) \($rc.refs_kib // 0) KiB, \($rc.archives // 0) archive(s) \($rc.archives_kib // 0) KiB; expired \($rc.expired_refs // 0) ref(s), \($rc.expired_archives // 0) archive(s)"),
    ($sw[] | "  \(.kib) KiB \(.path)"),
    (if $r.mode == "dry-run" then
      "\($r.end) total: would remove \($r.would) worktrees, \($r.would_kib) KiB (\($r.would_kib / 1048576 | floor) GiB); \($gc); skipped: \(if $sk == "" then "none" else $sk end)"
    else
      "\($r.end) total: removed \($r.removed) worktrees, \($r.removed_kib) KiB by du (\($r.removed_kib / 1048576 | floor) GiB); free space on \($r.root) went \($r.avail_before) -> \($r.avail_after) KiB; \($fl) failed; \($gc); skipped: \(if $sk == "" then "none" else $sk end)"
    end)'
REPORT_PY='
import json, sys
w, r, l = [], {}, None
for line in open(sys.argv[1]):
    d = json.loads(line)
    if d.get("type") == "worktree": w.append(d)
    elif d.get("type") == "run": r = d
    elif d.get("type") == "lane": l = d
def kv(m): return " ".join("%s=%s" % x for x in sorted((m or {}).items())) or "none"
def counts(rows, key):
    c = {}
    for x in rows: c[x[key]] = c.get(x[key], 0) + 1
    return " ".join("%s=%d" % kv for kv in sorted(c.items())) or "none"
sk = counts([x for x in w if x["outcome"] == "kept"], "reason")
fl = sum(1 for x in w if x["outcome"] in ("remove-failed", "husk"))
print("verdicts: " + counts(w, "verdict"))
print("phases: " + " ".join("%s=%sms" % kv for kv in (r.get("phases_ms") or {}).items()))
print("cached verdicts: %s of %d" % (r.get("cached", 0), len(w)))
print("lane releases consumed: %d" % sum(1 for x in w if x["reason"] == "released" and x["outcome"] in ("removed", "would-remove")))
if l: print("review lane: judged %s (release %s, keep %s, published %s, publish deferred %s, outside the schema %s); skipped %s; errors %s; stopped on %s; keep verdicts by reason %s" % (l.get("judged"), l.get("release"), l.get("keep"), l.get("published", 0), l.get("publish_deferred", 0), l.get("schema_invalid"), kv(l.get("skipped")), kv(l.get("errors")), l.get("stopped_on") or "nothing", kv(l.get("keeps"))))
cg = r.get("memory_cgroup") or "unknown"
scope = "" if cg == "unknown" else " (cgroup %s)" % cg if cg.endswith(".service") else " (cgroup %s, not the reap service own scope)" % cg
print("memory peak: %s bytes%s" % (r.get("memory_peak", "unknown"), scope))
sw = r.get("stale_work") or []
print("stale .work: %d item(s), %d KiB" % (len(sw), sum(x["kib"] for x in sw)))
rc = r.get("recovery") or {}
print("recovery: %d ref(s) %d KiB, %d archive(s) %d KiB; expired %d ref(s), %d archive(s)" % tuple(rc.get(k, 0) for k in ("refs", "refs_kib", "archives", "archives_kib", "expired_refs", "expired_archives")))
for x in sw: print("  %s KiB %s" % (x["kib"], x["path"]))
gc = "gh calls %s" % r.get("gh_calls")
if r.get("mode") == "dry-run":
    print("%s total: would remove %s worktrees, %s KiB (%d GiB); %s; skipped: %s" % (r.get("end"), r.get("would"), r.get("would_kib"), r.get("would_kib", 0) // 1048576, gc, sk))
else:
    print("%s total: removed %s worktrees, %s KiB by du (%d GiB); free space on %s went %s -> %s KiB; %d failed; %s; skipped: %s" % (r.get("end"), r.get("removed"), r.get("removed_kib"), r.get("removed_kib", 0) // 1048576, r.get("root"), r.get("avail_before"), r.get("avail_after"), fl, gc, sk))
'
report() {
  local f="$1"
  if [[ ! -f "$f" || ! -r "$f" ]]; then
    printf '%s: no readable run file: %s\n' "${0##*/}" "$f"
    return 1
  fi
  if ! grep -q '"type":"run"' "$f"; then
    printf '%s: run did not finish (no closing run line), so it has no totals: %s\n' "${0##*/}" "$f"
    return 1
  fi
  if command -v jq >/dev/null 2>&1; then
    jq -rs "$REPORT_JQ" "$f"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -I -c "$REPORT_PY" "$f"
  else
    printf '%s: report unavailable (needs jq or python3); run file %s\n' "${0##*/}" "$f"
  fi
}
