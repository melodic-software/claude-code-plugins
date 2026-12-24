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
  end)
