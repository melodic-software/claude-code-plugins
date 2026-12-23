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
        if status == "present":
            scope_paths.setdefault(scope, rel_path_or_dot(path_str))
            scope_paths.setdefault(f"{scope}:{surface}", rel_path_or_dot(path_str))
        if status in ("unreadable", "invalid-json", "skipped"):
            gaps.append({
                "code": f"scope-{status}",
                "surface": f"{scope}:{surface}",
                "detail": f"permission surface {scope}:{surface} status is {status} ({path_str})",
            })

for rc, name, stage, code in (
    (inv_rc, "inv", "permission-state", "inventory-failed"),
    (merge_rc, "merge", "permission-merge", "stage-failed"),
    (entry_rc, "entry", "automode-entry-diff", "stage-failed"),
    (lint_rc, "lint", "permission-plane-lint", "stage-failed"),
    (managed_rc, "managed", "managed-conformance", "stage-failed"),
    (block_rc, "block", "automode-block-lint", "stage-failed"),
):
    if int(rc) != 0:
        err = read_text(f"{name}.err").strip() or f"{stage}.sh exited {rc}"
        gaps.append({"code": code, "surface": stage, "detail": err})

def add_candidate(dimension, key, summary, evidence, extra=None):
    extra = extra or {}
    candidates.append({
        "id": f"{dimension}:{key}",
        "dimension": dimension,
        "summary": summary,
        "locations": [{"path": extra.get("path", ".")}],
        "evidence": evidence,
        "rung": 3,
        "confidence": "medium-low",
        **({"metrics": extra["metrics"]} if "metrics" in extra else {}),
        "size_hint": "S",
        "human_gated": True,
    })

def read_stage(name, stage, summary_prefix, finding_prefix):
    status, summary_line, notes = None, "", []
    for line in read_text(f"{name}.txt").splitlines():
        stripped = line.strip()
        if stripped.startswith(f"{name.upper()}-NOTE:"):
            notes.append(stripped)
            continue
        # portability-ok: Python re pattern inside embedded script, not grep/sed
        m = re.match(rf"^{summary_prefix}\b.*\bstatus=(\S+)", stripped)
        if m:
            status, summary_line = m.group(1), stripped
            continue
        if line.startswith(finding_prefix):
            add_candidate(stage, short_hash(line), line, line)
    return status, summary_line, notes

def status_slug(status):
    return re.sub(r"[^a-z0-9-]+", "-", status.lower()).strip("-") or "incomplete"

for line in read_text("lint.txt").splitlines():
    # portability-ok: Python re pattern inside embedded script, not grep/sed
    m = re.match(r"^finding\s+(\S+)\s+\[([^\]]+)\]\s+(\S+)\s+(.+)$", line)
    if not m:
        continue
    severity, check, scope, detail = m.groups()
    add_candidate(
        "permission-plane-lint",
        f"{check}:{scope}:{short_hash(detail)}",
        f"[{check}] ({scope}): {detail}",
        line,
        {
            "path": scope_paths.get(scope, "."),
            "metrics": {"severity": severity, "check": check, "scope": scope},
        },
    )

ran = int(ran_any) == 1
managed_status, managed_summary_line, managed_notes = read_stage(
    "managed", "managed-conformance", "managed conformance summary", "managed loosenable "
)

if int(ran_managed) == 1 and int(managed_rc) == 0:
    if managed_status == "read":
        ran = True
    elif managed_status is not None:
        detail_notes = [n for n in managed_notes if "server-managed settings are fetched" not in n]
        gaps.append({
            "code": f"managed-conformance-{status_slug(managed_status)}",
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
    add_candidate(
        "automode-entry-drop",
        f"{drop_class}:{short_hash(scopes + ':' + rule)}",
        f"Auto mode drops {drop_class} allow rule {rule} (scopes={scopes})",
        line,
        {
            "path": scope_paths.get(first_scope, "."),
            "metrics": {"class": drop_class, "scopes": scopes.split(","), "rule": rule},
        },
    )

block_status, block_summary_line, block_notes = read_stage(
    "block", "automode-block-lint", "automode summary", "finding "
)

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
        gaps.append({
            "code": f"block-lint-{status_slug(block_status)}",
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
  want_entry=0 want_lint=0 want_managed=0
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
