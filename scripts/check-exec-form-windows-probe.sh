#!/usr/bin/env bash
# shellcheck disable=SC2329  # false-positive: on_hook and on_unreadable, and the helpers they call, run by name from hook_configs::scan
set -euo pipefail
shopt -s inherit_errexit

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
# shellcheck source=lib/hook-configs.sh
. scripts/lib/hook-configs.sh || exit 2

windows=0
case "${OSTYPE:-}" in
  msys* | cygwin* | win32) windows=1 ;;
  *) ;;
esac

errors=0
ok_rows=0
notes=()
note() { notes+=("$1"); }

flag() {
  local file="$1" where="$2" cmd="$3" why="$4"
  echo "EXEC-FORM WINDOWS: ${file}:${where}: exec-form command \"${cmd}\" ${why}" >&2
  errors=$((errors + 1))
}

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

image_name() {
  local base="${1##*/}"
  base="${base##*\\}"
  base="${base//$'\r'/}"
  lower "$base"
}

is_shell_image() {
  case "$1" in
    bash | bash.exe | sh | sh.exe) return 0 ;;
    *) return 1 ;;
  esac
}

NOT_EXE_HINT='is not a real Windows executable (no shell and no shebang). Use "command": "node" with the script in args; a bash script goes through hooks/exec-bash.mjs.'

consider() {
  local file="$1" where="$2" cmd="$3" base low
  case "$cmd" in
    */* | *\\*)
      base="${cmd##*/}"
      base="${base##*\\}"
      low="$(lower "$base")"
      case "$low" in
        bash.exe | sh.exe)
          flag "$file" "$where" "$cmd" "names a shell image (${base}). Use \"command\": \"node\" with hooks/exec-bash.mjs and then the script; a machine-specific bash.exe path is not a portable exec-form row."
          ;;
        *.exe)
          ok_rows=$((ok_rows + 1))
          ;;
        *)
          flag "$file" "$where" "$cmd" "$NOT_EXE_HINT"
          ;;
      esac
      ;;
    *)
      # shellcheck disable=SC2310 # false-positive: allowed_exec_name is a pure loop test; it cannot fail unexpectedly
      if hook_configs::allowed_exec_name "$cmd"; then
        ok_rows=$((ok_rows + 1))
      else
        flag "$file" "$where" "$cmd" "$NOT_EXE_HINT"
      fi
      ;;
  esac
}

on_hook() {
  [[ "$3" == exec ]] || return 0
  if [[ "$4" == other ]]; then
    flag "$1" "$2" "$5" "has an args value that is not an array."
    return 0
  fi
  consider "$1" "$2" "$5"
}

on_unreadable() {
  case "$1" in
    json)
      echo "UNREADABLE HOOK CONFIG: ${2}: not parseable as JSON; this gate cannot clear it" >&2
      errors=$((errors + 1))
      ;;
    frontmatter)
      echo "UNREADABLE FRONTMATTER: ${2}:${3}: ${4}" >&2
      errors=$((errors + 1))
      ;;
    *) ;;
  esac
}

hook_configs::scan check-exec-form-windows-probe on_hook on_unreadable

resolve_node() {
  local candidate resolved base magic
  for candidate in node.exe node; do
    resolved="$(command -v "$candidate" 2>/dev/null || true)"
    [[ -n "$resolved" && -f "$resolved" ]] || continue
    base="$(lower "${resolved##*/}")"
    case "$base" in
      *.cmd | *.bat) continue ;;
      *) ;;
    esac
    if ((windows)); then
      magic="$(dd if="$resolved" bs=2 count=1 2>/dev/null || true)"
      [[ "$magic" == "MZ" ]] || continue
    fi
    printf '%s\n' "$resolved"
    return 0
  done
  return 1
}

run_spawn() {
  local node_exe="$1" payload sentinel js out got bytes exec_path image
  payload='{"probe":"exec-form"}'
  sentinel="exec-form-probe-sentinel-$$"
  js='const fs=require("fs"); let s=""; try { s=fs.readFileSync(0,"utf8"); } catch (e) { s=""; } process.stdout.write(JSON.stringify({execPath:process.execPath,argv:process.argv.slice(1),stdinBytes:Buffer.byteLength(s)}));'
  local -a args=("$node_exe" -e "$js" -- "$sentinel")
  if [[ "${EXEC_FORM_WINDOWS_PROBE_SIMULATE_DROP:-}" == 1 ]]; then
    args=("$node_exe" -e "$js")
  fi
  if ! out="$(printf '%s' "$payload" | "${args[@]}")"; then
    echo "SPAWN-PROBE: node exited non-zero while receiving an args array. Fleet sweep stopped." >&2
    return 1
  fi
  if ! got="$(jq -r --arg s "$sentinel" 'any(.argv[]; . == $s)' <<<"$out")" ||
    ! bytes="$(jq -r '.stdinBytes' <<<"$out")" ||
    ! exec_path="$(jq -r '.execPath' <<<"$out")"; then
    echo "SPAWN-PROBE: node did not return a probe record. Fleet sweep stopped." >&2
    return 1
  fi
  image="$(image_name "$exec_path")"
  # shellcheck disable=SC2310 # false-positive: is_shell_image is a pure match
  if [[ "$got" != "true" ]] || is_shell_image "$image"; then
    echo "ARGS-DROP: Windows exec-form spawn dropped args or routed through bash.exe (anthropics/claude-code#90495). Fleet sweep stopped." >&2
    return 1
  fi
  if [[ "$image" != "node" && "$image" != "node.exe" ]]; then
    echo "SPAWN-PROBE: process image is ${exec_path}, not node.exe. Fleet sweep stopped." >&2
    return 1
  fi
  if [[ "$bytes" != "${#payload}" ]]; then
    echo "SPAWN-PROBE: stdin payload was ${bytes} bytes, expected ${#payload}. Fleet sweep stopped." >&2
    return 1
  fi
  note "check-exec-form-windows-probe: spawn probe delivered the args array to ${image} (stdin ${bytes} bytes)."
  return 0
}

launcher_driver_js() {
  cat <<'JS'
const { spawnSync } = require("child_process");
const path = require("path");
const [launcher, script, token, exitCode, emptyDir, gitBin] = process.argv.slice(2);
const win = process.platform === "win32";
const root = "C:\\probe root\\plugin";
const rootArg = root + "/hooks/guard.sh";
const payload = '{"probe":"launcher"}';
const problems = [];
const need = (ok, what) => { if (!ok) problems.push(what); };
const launch = (env, args, input) =>
  spawnSync(process.execPath, [launcher, script, ...args], { env, input, encoding: "utf8", timeout: 60000, windowsHide: true });
const firstLine = (r) => (r.stderr || "").split(/\r?\n/)[0];
const ctx = (r) => `exit ${r.status}${r.error ? ", " + r.error.message : ""}, first stderr line ${JSON.stringify(firstLine(r))}`;
const seen = (r) => Object.fromEntries((r.stdout || "").split(/\r?\n/).filter((l) => l.includes("="))
  .map((l) => [l.slice(0, l.indexOf("=")), l.slice(l.indexOf("=") + 1)]));

const run = launch({ ...process.env, CLAUDE_PLUGIN_ROOT: root }, [token, rootArg, exitCode], payload);
const got = seen(run);
need(got.token === token, `the argv token did not reach the script (${ctx(run)}); exit 0 with no output means the launcher's main never ran`);
need(got.stdin === String(Buffer.byteLength(payload)), `the script read ${got.stdin} stdin bytes, expected ${Buffer.byteLength(payload)}`);
need(run.status === 2, `the script's own exit 2 came back as exit ${run.status}, so a blocking guard would stop blocking`);
need(got.rootenv === root, `CLAUDE_PLUGIN_ROOT reached the script as ${JSON.stringify(got.rootenv)}, expected ${JSON.stringify(root)}`);
need(got.rootarg === rootArg, `a script argument reached the script as ${JSON.stringify(got.rootarg)}, expected ${JSON.stringify(rootArg)}`);
if (win) {
  need(/^(MINGW|MSYS|CYGWIN)/.test(got.uname || ""), `the script ran under uname ${JSON.stringify(got.uname)}, not Git Bash`);
  const hidden = { SystemRoot: process.env.SystemRoot, ProgramFiles: emptyDir, "ProgramFiles(x86)": emptyDir, LOCALAPPDATA: emptyDir };
  const none = launch({ ...hidden, PATH: emptyDir }, [token, rootArg, exitCode], "");
  need(none.status === 1 && !none.stdout && firstLine(none).includes(path.basename(script)) && firstLine(none).includes("enforces nothing"),
    `with no bash to find the launcher must exit 1, write nothing to stdout and lead stderr with a line naming ${path.basename(script)} and saying it enforces nothing (${ctx(none)}, stdout ${JSON.stringify(none.stdout)})`);
  const viaPath = launch({ ...hidden, PATH: gitBin }, [token, rootArg, exitCode], payload);
  need(seen(viaPath).token === token, `with the fixed Git roots hidden the launcher did not find bash through PATH ${gitBin} (${ctx(viaPath)})`);
}
if (problems.length) {
  for (const p of problems) console.error(`LAUNCHER-PROBE: ${p}`);
  process.exitCode = 1;
} else {
  console.log("check-exec-form-windows-probe: launcher probe delivered argv, stdin, exit 2 and a backslash CLAUDE_PLUGIN_ROOT through lib/exec-bash.mjs" +
    (win ? ", and Git Bash identity, the no-bash failure line and the PATH lookup held." : " (Git Bash identity, the no-bash failure line and the PATH lookup are Windows-only and were skipped)."));
}
JS
}

run_launcher() {
  local node_exe="$1" tmp script launcher empty driver gitbin="" exit_code=2 token out rc=0
  launcher="$PWD/lib/exec-bash.mjs"
  if [[ ! -f "$launcher" ]]; then
    echo "LAUNCHER-PROBE: lib/exec-bash.mjs not found, so the launcher every hook row runs was not exercised and cannot clear a fleet sweep." >&2
    return 1
  fi
  if [[ "${EXEC_FORM_WINDOWS_PROBE_SIMULATE_LAUNCHER_DROP:-}" == 1 ]]; then
    exit_code=0
  fi
  token="exec-bash-probe-token-$$"
  tmp="$(mktemp -d)"
  script="$tmp/exec-bash-probe-guard.sh"
  empty="$tmp/empty"
  driver="$tmp/launcher-probe.cjs"
  mkdir "$empty"
  launcher_driver_js >"$driver"
  cat >"$script" <<'SH'
LC_ALL=C
IFS= read -r -d '' payload
printf 'token=%s\nrootarg=%s\nrootenv=%s\nstdin=%s\nuname=%s\n' \
  "$1" "$2" "${CLAUDE_PLUGIN_ROOT-}" "${#payload}" "$(uname -s 2>/dev/null)"
exit "$3"
SH
  if ((windows)); then
    gitbin="$(dirname "$BASH")"
    if ! out="$(bash scripts/emit-windows-path.sh "$script" "$launcher" "$empty" "$gitbin" "$driver")"; then
      rm -rf "$tmp"
      echo "LAUNCHER-PROBE: could not emit native paths for the launcher probe, so the launcher was not exercised and cannot clear a fleet sweep." >&2
      return 1
    fi
    {
      read -r script
      read -r launcher
      read -r empty
      read -r gitbin
      read -r driver
    } <<<"$out"
  fi
  if out="$("$node_exe" "$driver" "$launcher" "$script" "$token" "$exit_code" "$empty" "$gitbin")"; then
    note "$out"
  else
    rc=1
  fi
  rm -rf "$tmp"
  return "$rc"
}

if ((windows)) || [[ "${EXEC_FORM_WINDOWS_PROBE_FORCE:-}" == 1 ]]; then
  # shellcheck disable=SC2310 # false-positive: resolve_node/run_spawn/run_launcher report their own failures; a miss is a skip or a finding, not an abort
  if node_exe="$(resolve_node)"; then
    if ! run_spawn "$node_exe"; then
      errors=$((errors + 1))
    fi
    if ! run_launcher "$node_exe"; then
      errors=$((errors + 1))
    fi
  elif [[ "${EXEC_FORM_WINDOWS_PROBE_REQUIRE_SPAWN:-}" == 1 ]]; then
    echo "SPAWN-PROBE: Windows exec-form spawn was required but no real node.exe was found on PATH. The spawn did not run, so it cannot clear a fleet sweep." >&2
    errors=$((errors + 1))
  else
    note "SKIP: Windows exec-form spawn and launcher probes: node.exe not on PATH. anthropics/claude-code#90495 was not exercised. A skip does not authorize converting .sh rows to exec form."
  fi
else
  note "SKIP: Windows exec-form spawn probe not exercised (OSTYPE=${OSTYPE:-unset}). A skip does not show that anthropics/claude-code#90495 is absent and does not authorize converting .sh rows to exec form."
fi

live_signature() {
  local text="$1"
  [[ "$text" == *eval_stdin* || "$text" == *"SyntaxError: Unexpected token"* || "$text" == *"bash.exe -c"* || "$text" == *'bash.exe" -c'* ]]
}

run_live() {
  local tmp script marker sentinel script_arg marker_arg settings out rc seen bytes exec_path image
  local -a claude_cmd
  tmp="$(mktemp -d)"
  sentinel="live-sentinel-$$"
  marker="$tmp/marker.json"
  script="$tmp/probe.cjs"
  cat >"$script" <<'JS'
const fs = require("fs");
const marker = process.argv[2];
const sentinel = process.argv[3];
let stdin = "";
try { stdin = fs.readFileSync(0, "utf8"); } catch (e) { stdin = ""; }
const argv = process.argv.slice(2);
fs.writeFileSync(marker, JSON.stringify({
  argv: argv,
  sentinelSeen: argv.includes(sentinel),
  stdinBytes: Buffer.byteLength(stdin),
  execPath: process.execPath
}));
JS
  script_arg="$script"
  marker_arg="$marker"
  if ((windows)); then
    if ! script_arg="$(bash scripts/emit-windows-path.sh "$script")" ||
      ! marker_arg="$(bash scripts/emit-windows-path.sh "$marker")"; then
      rm -rf "$tmp"
      note "SKIP: live Claude Code exec-form probe could not emit a native path for the probe script. A skip does not clear anthropics/claude-code#90495 and does not authorize a fleet sweep."
      return 0
    fi
  fi
  settings="$tmp/settings.json"
  if ! jq -n --arg script "$script_arg" --arg marker "$marker_arg" --arg sentinel "$sentinel" \
    '{hooks:{PreToolUse:[{matcher:"Bash",hooks:[{type:"command",command:"node",args:[$script,$marker,$sentinel],timeout:20}]}]}}' \
    >"$settings"; then
    rm -rf "$tmp"
    echo "LIVE-PROBE: could not write the live-probe settings file. Fleet sweep stopped." >&2
    return 1
  fi
  claude_cmd=("$(command -v claude)")
  if command -v timeout >/dev/null 2>&1; then
    claude_cmd=(timeout 90 "${claude_cmd[@]}")
  fi
  set +e
  out="$("${claude_cmd[@]}" -p 'Run exactly this bash command and reply with its output: echo probe-ok' --settings "$settings" </dev/null 2>&1)"
  rc=$?
  set -e
  if [[ -f "$marker" ]]; then
    seen="$(jq -r '.sentinelSeen' "$marker" 2>/dev/null || true)"
    bytes="$(jq -r '.stdinBytes' "$marker" 2>/dev/null || true)"
    exec_path="$(jq -r '.execPath' "$marker" 2>/dev/null || true)"
    rm -rf "$tmp"
    image="$(image_name "$exec_path")"
    # shellcheck disable=SC2310 # false-positive: is_shell_image is a pure match
    if [[ "$seen" == "true" && "$bytes" != "0" && "$bytes" != "null" ]] && ! is_shell_image "$image"; then
      note "check-exec-form-windows-probe: live probe delivered args and stdin to ${image}. This host did not reproduce anthropics/claude-code#90495. No .sh row was converted."
      return 0
    fi
    echo "ARGS-DROP: live exec-form probe lost args, stdin, or the node image (anthropics/claude-code#90495). Fleet sweep stopped." >&2
    return 1
  fi
  rm -rf "$tmp"
  # shellcheck disable=SC2310 # false-positive: live_signature is a pure match; set -e staying off is the point of the test
  if live_signature "$out"; then
    echo "ARGS-DROP: live exec-form probe reproduced args-drop (anthropics/claude-code#90495: hook still routed through bash, script never started). Fleet sweep stopped." >&2
    return 1
  fi
  note "SKIP: live Claude Code exec-form probe did not observe a hook execution (claude exit ${rc}, no marker). A skip does not clear anthropics/claude-code#90495 and does not authorize a fleet sweep."
  return 0
}

if [[ "${EXEC_FORM_WINDOWS_PROBE_LIVE:-}" == 1 ]]; then
  if ((windows == 0)) && [[ "${EXEC_FORM_WINDOWS_PROBE_FORCE:-}" != 1 ]]; then
    note "SKIP: live Claude Code exec-form probe requested off Windows. anthropics/claude-code#90495 is a Windows hook-runner bug. A skip does not authorize a fleet sweep."
  elif ! command -v claude >/dev/null 2>&1; then
    note "SKIP: live Claude Code exec-form probe requested but claude is not on PATH. A skip does not clear anthropics/claude-code#90495 and does not authorize a fleet sweep."
  else
    # shellcheck disable=SC2310 # false-positive: run_live returns 1 for a reproduced args-drop; that is a finding, not an abort
    if ! run_live; then
      errors=$((errors + 1))
    fi
  fi
else
  note "SKIP: live Claude Code exec-form probe not requested (EXEC_FORM_WINDOWS_PROBE_LIVE unset). A skip does not clear anthropics/claude-code#90495 and does not authorize a fleet sweep."
fi

if ((errors > 0)); then
  echo "check-exec-form-windows-probe: ${errors} finding(s). Fleet sweep of .sh rows stays stopped." >&2
  exit 1
fi

printf 'check-exec-form-windows-probe: %d exec-form row(s) name a real Windows executable.\n' "$ok_rows"
if ((${#notes[@]} > 0)); then
  printf '%s\n' "${notes[@]}"
fi
exit 0
