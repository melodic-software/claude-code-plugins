#!/usr/bin/env bash
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: audit.sh [--repo <dir>] [--json] [--unattended] [--scopes] [--entry-diff] [--lint] [--managed] [--block] [--oracle] [--critique]

  (no flags)    every read-only stage: inventory, merge, entry diff, plane lint,
                managed conformance, autoMode block lint
  --repo <dir>  anchor project and local settings discovery at <dir> (read-only;
                user and managed surfaces stay read-only as usual)
  --json        emit a candidate-handoff/v1 JSON envelope on stdout
  --unattended  strictly read-only unattended run (rejects --oracle; fails open
                into gaps[] under --json when a stage cannot run)
  --scopes      surface records only, no rule inventory and no downstream stage
  --entry-diff  inventory, merge, and the auto-mode entry diff
  --lint        inventory and the permission-plane lint
  --managed     inventory and the managed-conformance report
  --block       the autoMode block lint only (reads the CLI, not the inventory)
  --oracle      with --entry-diff, cross-check against the harness's own drop
                narration. SPAWNS A REAL `claude -p` SESSION. Never fires unless
                passed explicitly.
  --critique    with --block, add `claude auto-mode critique`. Slow, and known to
                truncate or return nothing while exiting 0.
  -h, --help    this message
EOF
}

want_scopes=0 want_entry=0 want_lint=0 want_managed=0 want_block=0
oracle=0 critique=0 narrowed=0 json_out=0 unattended=0
repo_dir=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "ERROR: --repo requires a directory path" >&2
        usage >&2
        exit 2
      fi
      repo_dir="$2"
      shift
      ;;
    --repo=*)
      repo_dir="${1#--repo=}"
      if [[ -z "$repo_dir" ]]; then
        echo "ERROR: --repo requires a directory path" >&2
        usage >&2
        exit 2
      fi
      ;;
    --json) json_out=1 ;;
    --unattended) unattended=1 ;;
    --scopes) want_scopes=1 narrowed=1 ;;
    --entry-diff) want_entry=1 narrowed=1 ;;
    --lint) want_lint=1 narrowed=1 ;;
    --managed) want_managed=1 narrowed=1 ;;
    --block) want_block=1 narrowed=1 ;;
    --oracle) oracle=1 ;;
    --critique) critique=1 ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument '$1'" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [[ -n "$repo_dir" && ! -d "$repo_dir" ]]; then
  echo "ERROR: --repo directory does not exist: $repo_dir" >&2
  exit 2
fi

if [[ "$unattended" -eq 1 && "$oracle" -eq 1 ]]; then
  echo "ERROR: --oracle spawns a live session and cannot be combined with --unattended" >&2
  exit 2
fi

if [[ "$narrowed" -eq 0 ]]; then
  want_entry=1 want_lint=1 want_managed=1 want_block=1
fi
[[ "$oracle" -eq 1 ]] && want_entry=1
[[ "$critique" -eq 1 ]] && want_block=1

target_dir="${repo_dir:-$PWD}"
target_dir="$(cd "$target_dir" && pwd -P)" || exit 2

section() {
  printf '\n===== %s =====\n' "$1"
}

run_block_lint_raw() {
  if [[ "$critique" -eq 1 ]]; then
    bash "$HERE/automode-block-lint.sh" --critique
  else
    bash "$HERE/automode-block-lint.sh"
  fi
}

run_block_lint() {
  section "autoMode block lint"
  run_block_lint_raw
}

if [[ "$json_out" -eq 1 ]]; then
  start_ms="$(python3 -c 'import time; print(int(time.time() * 1000))' 2>/dev/null || echo 0)"
  tmp_dir="$(mktemp -d)" || exit 2
  trap 'rm -rf "$tmp_dir"' EXIT

  inv_rc=0
  merge_rc=0
  entry_rc=0
  lint_rc=0
  managed_rc=0
  block_rc=0
  ran_any=0
  ran_managed=0

  : >"$tmp_dir/records.txt"
  : >"$tmp_dir/inv.err"
  : >"$tmp_dir/entry.txt"
  : >"$tmp_dir/lint.txt"
  : >"$tmp_dir/managed.txt"
  : >"$tmp_dir/block.txt"

  if [[ "$want_scopes" -eq 1 || "$want_entry" -eq 1 || "$want_lint" -eq 1 || "$want_managed" -eq 1 ]]; then
    (cd "$target_dir" && bash "$HERE/permission-state.sh") >"$tmp_dir/records.txt" 2>"$tmp_dir/inv.err" || inv_rc=$?
    if [[ "$inv_rc" -eq 0 ]]; then
      if [[ "$want_scopes" -eq 1 ]]; then
        ran_any=1
      else
        if [[ "$want_entry" -eq 1 ]]; then
          if bash "$HERE/permission-merge.sh" <"$tmp_dir/records.txt" >"$tmp_dir/merged.txt" 2>"$tmp_dir/merge.err"; then
            entry_args=(--diff-only)
            [[ "$oracle" -eq 1 ]] && entry_args+=(--oracle)
            if bash "$HERE/automode-entry-diff.sh" "${entry_args[@]}" <"$tmp_dir/merged.txt" >"$tmp_dir/entry.txt" 2>"$tmp_dir/entry.err"; then
              ran_any=1
            else
              entry_rc=$?
            fi
          else
            merge_rc=$?
          fi
        fi
        if [[ "$want_lint" -eq 1 ]]; then
          if bash "$HERE/permission-plane-lint.sh" <"$tmp_dir/records.txt" >"$tmp_dir/lint.txt" 2>"$tmp_dir/lint.err"; then
            ran_any=1
          else
            lint_rc=$?
          fi
        fi
        if [[ "$want_managed" -eq 1 ]]; then
          ran_managed=1
          bash "$HERE/managed-conformance.sh" <"$tmp_dir/records.txt" >"$tmp_dir/managed.txt" 2>"$tmp_dir/managed.err" || managed_rc=$?
        fi
      fi
    elif [[ "$unattended" -eq 0 && "$want_block" -eq 0 ]]; then
      echo "ERROR: the inventory stage failed (exit $inv_rc); no downstream stage can run without it." >&2
      exit "$inv_rc"
    fi
  fi

  if [[ "$want_block" -eq 1 ]]; then
    (cd "$target_dir" && run_block_lint_raw) >"$tmp_dir/block.txt" 2>"$tmp_dir/block.err" || block_rc=$?
  fi

  python3 - "$tmp_dir" "$target_dir" "$start_ms" "$inv_rc" "$merge_rc" "$entry_rc" "$lint_rc" "$managed_rc" "$block_rc" "$ran_any" "$ran_managed" "$want_block" <<'PY' || exit 2
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from urllib.parse import urlsplit, urlunsplit

(
    tmp_dir,
    target_dir,
    start_ms_s,
    inv_rc,
    merge_rc,
    entry_rc,
    lint_rc,
    managed_rc,
    block_rc,
    ran_any,
    ran_managed,
    want_block,
) = sys.argv[1:13]

def read_text(name):
    p = os.path.join(tmp_dir, name)
    if not os.path.exists(p):
        return ""
    with open(p, encoding="utf-8", errors="replace") as fh:
        return fh.read()

def strip_userinfo(url):
    if "://" in url:
        parts = urlsplit(url)
        host = re.sub(r":[0-9]+$", "", parts.netloc.rsplit("@", 1)[-1])
        return urlunsplit((parts.scheme, host, parts.path, "", ""))
    if not url.startswith("/"):
        return re.sub(r"^[^/]+@", "", url)
    return url

def repo_identity(root):
    try:
        done = subprocess.run(
            ["git", "-C", root, "remote", "get-url", "origin"],
            capture_output=True, text=True, check=False,
        )
        if done.returncode == 0:
            clean = strip_userinfo(done.stdout.strip())
            m = re.search(r"[:/]([^/:]+/[^/]+?)(?:\.git)?/?$", clean)
            if m and "@" not in m.group(1):
                return m.group(1)
    except OSError:
        pass
    return os.path.realpath(root)

def short_hash(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:12]

def rel_path_or_dot(path_str):
    if not path_str or path_str == "-":
        return "."
    try:
        rel = os.path.relpath(os.path.realpath(path_str), os.path.realpath(target_dir)).replace(os.sep, "/")
        if rel and rel != ".." and not rel.startswith("../") and not rel.startswith("/"):
            return rel
    except OSError:
        pass
    return "."

candidates = []
gaps = []
scope_paths = {}

records_txt = read_text("records.txt")
for line in records_txt.splitlines():
    parts = line.split(None, 3)
    if len(parts) >= 4 and parts[0] in ("managed", "user", "project", "local", "startdir-local"):
        scope, surface, status, path_str = parts[0], parts[1], parts[2], parts[3]
        if scope not in scope_paths and status == "present":
            scope_paths[scope] = rel_path_or_dot(path_str)
        if status in ("unreadable", "invalid-json", "skipped"):
            gaps.append({
                "code": f"scope-{status}",
                "surface": f"{scope}:{surface}",
                "detail": f"permission surface {scope}:{surface} status is {status} ({path_str})",
            })

if int(inv_rc) != 0:
    err = read_text("inv.err").strip() or f"permission-state.sh exited {inv_rc}"
    gaps.append({"code": "inventory-failed", "surface": "permission-state", "detail": err})
if int(merge_rc) != 0:
    err = read_text("merge.err").strip() or f"permission-merge.sh exited {merge_rc}"
    gaps.append({"code": "stage-failed", "surface": "permission-merge", "detail": err})
if int(entry_rc) != 0:
    err = read_text("entry.err").strip() or f"automode-entry-diff.sh exited {entry_rc}"
    gaps.append({"code": "stage-failed", "surface": "automode-entry-diff", "detail": err})
if int(lint_rc) != 0:
    err = read_text("lint.err").strip() or f"permission-plane-lint.sh exited {lint_rc}"
    gaps.append({"code": "stage-failed", "surface": "permission-plane-lint", "detail": err})
if int(managed_rc) != 0:
    err = read_text("managed.err").strip() or f"managed-conformance.sh exited {managed_rc}"
    gaps.append({"code": "stage-failed", "surface": "managed-conformance", "detail": err})
if int(block_rc) != 0:
    err = read_text("block.err").strip() or f"automode-block-lint.sh exited {block_rc}"
    gaps.append({"code": "stage-failed", "surface": "automode-block-lint", "detail": err})

for line in read_text("lint.txt").splitlines():
    # portability-ok: Python re pattern inside embedded script, not grep/sed
    m = re.match(r"^finding\s+(\S+)\s+\[([^\]]+)\]\s+(\S+)\s+(.+)$", line)
    if not m:
        continue
    severity, check, scope, detail = m.groups()
    loc = scope_paths.get(scope, ".")
    candidates.append({
        "id": f"permission-plane-lint:{check}:{scope}:{short_hash(detail)}",
        "dimension": "permission-plane-lint",
        "summary": f"[{check}] ({scope}): {detail}",
        "locations": [{"path": loc}],
        "evidence": line,
        "rung": 3,
        "confidence": "medium-low",
        "metrics": {"severity": severity, "check": check, "scope": scope},
        "size_hint": "S",
        "human_gated": True,
    })

ran = int(ran_any) == 1
managed_status = None
managed_summary_line = ""
managed_notes = []
for line in read_text("managed.txt").splitlines():
    stripped = line.strip()
    if stripped.startswith("MANAGED-NOTE:"):
        managed_notes.append(stripped)
        continue
    # portability-ok: Python re pattern inside embedded script, not grep/sed
    mm = re.match(r"^managed conformance summary\b.*\bstatus=(\S+)", stripped)
    if mm:
        managed_status = mm.group(1)
        managed_summary_line = stripped
        continue
    if line.startswith("managed loosenable "):
        candidates.append({
            "id": f"managed-conformance:{short_hash(line)}",
            "dimension": "managed-conformance",
            "summary": line,
            "locations": [{"path": "."}],
            "evidence": line,
            "rung": 3,
            "confidence": "medium-low",
            "size_hint": "S",
            "human_gated": True,
        })

if int(ran_managed) == 1 and int(managed_rc) == 0:
    if managed_status == "read":
        ran = True
    elif managed_status is not None:
        slug = re.sub(r"[^a-z0-9-]+", "-", managed_status.lower()).strip("-") or "incomplete"
        detail_notes = [n for n in managed_notes if "server-managed settings are fetched" not in n]
        gaps.append({
            "code": f"managed-conformance-{slug}",
            "surface": "managed-conformance",
            "detail": "; ".join(detail_notes) or managed_summary_line,
        })
    else:
        gaps.append({
            "code": "managed-conformance-missing-summary",
            "surface": "managed-conformance",
            "detail": "; ".join(managed_notes) or "managed-conformance.sh exited 0 without a summary status line",
        })

for line in read_text("entry.txt").splitlines():
    # portability-ok: Python re pattern inside embedded script, not grep/sed
    m = re.match(r"^entry-diff\s+dropped\s+class=(\S+)\s+scopes=(\S+)\s+(.+)$", line)
    if not m:
        continue
    drop_class, scopes, rule = m.groups()
    first_scope = scopes.split(",")[0]
    loc = scope_paths.get(first_scope, ".")
    candidates.append({
        "id": f"automode-entry-drop:{drop_class}:{short_hash(scopes + ':' + rule)}",
        "dimension": "automode-entry-drop",
        "summary": f"Auto mode drops {drop_class} allow rule {rule} (scopes={scopes})",
        "locations": [{"path": loc}],
        "evidence": line,
        "rung": 3,
        "confidence": "medium-low",
        "metrics": {"class": drop_class, "scopes": scopes.split(","), "rule": rule},
        "size_hint": "S",
        "human_gated": True,
    })

block_txt = read_text("block.txt")
block_status = None
block_summary_line = ""
block_notes = []
for line in block_txt.splitlines():
    stripped = line.strip()
    if stripped.startswith("BLOCK-NOTE:"):
        block_notes.append(stripped)
        continue
    # portability-ok: Python re pattern inside embedded script, not grep/sed
    sm = re.match(r"^automode summary\b.*\bstatus=(\S+)", stripped)
    if sm:
        block_status = sm.group(1)
        block_summary_line = stripped
        continue
    if line.startswith("finding "):
        candidates.append({
            "id": f"automode-block-lint:{short_hash(line)}",
            "dimension": "automode-block-lint",
            "summary": line,
            "locations": [{"path": "."}],
            "evidence": line,
            "rung": 3,
            "confidence": "medium-low",
            "size_hint": "S",
            "human_gated": True,
        })

if int(want_block) == 1 and int(block_rc) == 0:
    if block_status == "read":
        ran = True
        for note in block_notes:
            gaps.append({
                "code": "block-lint-partial",
                "surface": "automode-block-lint",
                "detail": note,
            })
    elif block_status == "partial":
        ran = True
        gaps.append({
            "code": "block-lint-partial",
            "surface": "automode-block-lint",
            "detail": "; ".join(block_notes) or block_summary_line,
        })
    elif block_status is not None:
        slug = re.sub(r"[^a-z0-9-]+", "-", block_status.lower()).strip("-") or "incomplete"
        gaps.append({
            "code": f"block-lint-{slug}",
            "surface": "automode-block-lint",
            "detail": "; ".join(block_notes) or block_summary_line,
        })
    else:
        gaps.append({
            "code": "block-lint-missing-summary",
            "surface": "automode-block-lint",
            "detail": "; ".join(block_notes) or "automode-block-lint.sh exited 0 without a summary status line",
        })

if not gaps:
    status = "ok"
elif ran:
    status = "partial"
else:
    status = "gap"
    candidates = []

elapsed_ms = max(0, int(time.time() * 1000) - int(start_ms_s)) if start_ms_s.isdigit() else 0
print(json.dumps({
    "schema_version": "candidate-handoff/v1",
    "producer": {
        "plugin": "harness-config",
        "skill": "audit-permission-state",
        "script": "skills/audit-permission-state/scripts/audit.sh",
    },
    "repo": repo_identity(target_dir),
    "status": status,
    "elapsed_ms": elapsed_ms,
    "candidates": candidates,
    "gaps": gaps,
}, indent=2))
PY
  exit 0
fi

rc=0

if [[ "$want_scopes" -eq 0 && "$want_entry" -eq 0 && "$want_lint" -eq 0 && "$want_managed" -eq 0 && "$want_block" -eq 1 ]]; then
  (cd "$target_dir" && run_block_lint) || rc=$?
  exit "$rc"
fi

inv_rc=0
records="$(cd "$target_dir" && bash "$HERE/permission-state.sh")" || inv_rc=$?
if [[ "$inv_rc" -ne 0 ]]; then
  echo "ERROR: the inventory stage failed (exit $inv_rc); no downstream stage can run without it." >&2
  exit "$inv_rc"
fi

section "Scopes and surfaces"
printf '%s\n' "$records"

if [[ "$want_scopes" -eq 1 ]]; then
  exit 0
fi

if [[ "$want_entry" -eq 1 ]]; then
  if merged="$(printf '%s\n' "$records" | bash "$HERE/permission-merge.sh")"; then
    section "Effective set"
    printf '%s\n' "$merged" | grep -E '^(CAVEAT:|effective |inert |carveout |merge summary)' || true
  else
    rc=$?
    echo "ERROR: the merge stage failed (exit $rc)." >&2
  fi

  if [[ -n "$merged" ]]; then
    section "Auto-mode entry diff"
    entry_args=(--diff-only)
    [[ "$oracle" -eq 1 ]] && entry_args+=(--oracle)
    printf '%s\n' "$merged" | bash "$HERE/automode-entry-diff.sh" "${entry_args[@]}" |
      { grep -vE '^(NOTE:|MANAGED-NOTE:|LINT-NOTE:|CAVEAT:)' || true; } || rc=$?
  fi
fi

if [[ "$want_lint" -eq 1 ]]; then
  section "Permission-plane lint"
  printf '%s\n' "$records" | bash "$HERE/permission-plane-lint.sh" || rc=$?
fi

if [[ "$want_managed" -eq 1 ]]; then
  section "Managed conformance"
  printf '%s\n' "$records" | bash "$HERE/managed-conformance.sh" || rc=$?
fi

if [[ "$want_block" -eq 1 ]]; then
  (cd "$target_dir" && run_block_lint) || rc=$?
fi

exit "$rc"
