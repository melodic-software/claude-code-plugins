#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

playwright=${SETUP_ENV_PLAYWRIGHT:-0}
node_only=0
root=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --playwright) playwright=1 ;;
    --node) node_only=1 ;;
    --root)
      root=${2:?setup-env: --root needs a directory}
      shift
      ;;
    -h | --help)
      cat <<'EOF'
Install what this repository's tests and lane work need: the Python venv, ShellCheck, the locked Node packages, the git hooks.

  bash scripts/setup-env.sh [--playwright] [--node] [--root DIR]

  --playwright  also install Playwright's Chromium (or SETUP_ENV_PLAYWRIGHT=1)
  --node        run only the Node step and the git hooks step
  --root DIR    repository root (default: the current git top level)

The git hooks step runs `lefthook install` when a hook is missing. With CI=true or without lefthook.yml it does nothing.
If it cannot install the hooks, it says why on stderr and the exit code stays 0.
Shared hooks: https://github.com/melodic-software/standards/blob/main/components/lefthook/README.md#setup-on-a-fresh-clone

Exit: 0 installed; 2 an unknown argument; any other nonzero is a failed install step.
EOF
      exit 0
      ;;
    *)
      echo "setup-env: unknown argument: $1" >&2
      exit 2
      ;;
  esac
  shift
done
root=${root:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}
root=$(cd "$root" && pwd)
cd "$root"
if [[ -f scripts/prepare-shared-files.sh ]]; then sh scripts/prepare-shared-files.sh; fi

hash_of() {
  if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}

node_packages() {
  local dir key stamp
  for dir in . scripts/ci-deps; do
    key=$(hash_of "$dir/package-lock.json")
    stamp=$dir/node_modules/.setup-env
    if [[ -f "$stamp" && "$(<"$stamp")" == "$key" ]]; then
      echo "setup-env: $dir/node_modules is current"
    else
      nice npm ci --no-audit --no-fund --prefix "$dir"
      printf '%s\n' "$key" >"$stamp"
      echo "setup-env: installed $dir/package-lock.json into $dir/node_modules"
    fi
  done
}

git_hooks() {
  local hooks hook cause fix search=$PATH:$root/node_modules/.bin
  local -a missing=()
  [[ "${CI:-}" != true && -f lefthook.yml ]] || return 0
  hooks=$(git rev-parse --git-path hooks 2>/dev/null) || return 0
  for hook in pre-commit commit-msg pre-push; do
    [[ -f "$hooks/$hook" ]] || missing+=("$hook")
  done
  if ((${#missing[@]} == 0)); then
    echo "setup-env: pre-commit, commit-msg and pre-push are present in $hooks"
    return 0
  elif ! PATH=$search command -v lefthook >/dev/null; then
    cause="lefthook is not on PATH"
    fix="npm install --global lefthook"
  elif PATH=$search lefthook install; then
    return 0
  else
    cause="lefthook install failed"
    fix="clear the cause that lefthook printed above"
  fi
  echo "setup-env: $cause, so the checks of these git hooks do not run: ${missing[*]} ($hooks). Fix: $fix, then run bash scripts/setup-env.sh --node again. Not a fix: committing without the hooks." >&2
}

if [[ "$node_only" = 1 ]]; then
  node_packages
  git_hooks
  exit 0
fi

want=$(tr -d '[:space:]' <.python-version)
venv=${SETUP_ENV_VENV:-$root/.work/venv}
bin=$venv/bin
[[ -d "$venv/Scripts" ]] && bin=$venv/Scripts
prepend_ld_library_path() {
  local lib=$1
  [[ -n "$lib" ]] || return 0
  case ":${LD_LIBRARY_PATH:-}:" in
    *":$lib:"*) ;;
    *) export LD_LIBRARY_PATH="$lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
  esac
}
py_check="import sys; sys.exit('%d.%d' % sys.version_info[:2] != sys.argv[1])"
find_toolcache_python() {
  local tool_cache tc_arch tc_dir ver_dir ver patch rest name cand best_patch=-1
  tool_cache=${SETUP_ENV_TOOL_CACHE-${RUNNER_TOOL_CACHE-${AGENT_TOOLSDIRECTORY-/opt/hostedtoolcache}}}
  [[ -n "$tool_cache" && -d "$tool_cache/Python" ]] && command -v uname >/dev/null || return 0
  case "$(uname -m)" in
    x86_64 | amd64) tc_arch=x64 ;;
    aarch64 | arm64) tc_arch=arm64 ;;
    *) return 0 ;;
  esac
  for tc_dir in "$tool_cache/Python/$want/$tc_arch" "$tool_cache/Python/$want."*"/$tc_arch"; do
    [[ -d "$tc_dir" ]] || continue
    ver_dir=${tc_dir%/*}
    ver=${ver_dir##*/}
    patch=0
    if [[ "$ver" == "$want."* ]]; then
      rest=${ver#"$want".}
      patch=${rest%%[^0-9]*}
      [[ -n "$patch" ]] || patch=0
    fi
    ((patch >= best_patch)) || continue
    for name in "python$want" python3 python; do
      cand=$tc_dir/bin/$name
      [[ -x "$cand" ]] || continue
      if LD_LIBRARY_PATH="" "$cand" -I -c "$py_check" "$want" 2>/dev/null; then
        py=$cand
        tc_lib=""
        best_patch=$patch
        break
      elif [[ -d "$tc_dir/lib" ]] &&
        LD_LIBRARY_PATH="$tc_dir/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$cand" -I -c "$py_check" "$want" 2>/dev/null; then
        py=$cand
        tc_lib=$tc_dir/lib
        best_patch=$patch
        break
      fi
    done
  done
}
had_ld_lib=0
orig_ld_lib=""
if [[ -v LD_LIBRARY_PATH ]]; then
  had_ld_lib=1
  orig_ld_lib=$LD_LIBRARY_PATH
fi
if [[ -f "$venv/.ld-library-path" ]]; then
  IFS= read -r cached_ld_lib <"$venv/.ld-library-path" || true
  prepend_ld_library_path "$cached_ld_lib"
fi
key="$want $(hash_of .github/requirements-ci.txt)"
if [[ -f "$venv/.setup-env" && "$(<"$venv/.setup-env")" == "$key" ]] && "$bin/python" -I -c "" 2>/dev/null; then
  echo "setup-env: Python $want venv is current: $venv"
else
  if ((had_ld_lib)); then
    export LD_LIBRARY_PATH=$orig_ld_lib
  else
    unset LD_LIBRARY_PATH
  fi
  py=""
  tc_lib=""
  for candidate in "python$want" python3 python; do
    if command -v "$candidate" >/dev/null &&
      "$candidate" -I -c "$py_check" "$want" 2>/dev/null; then
      py=$candidate
      break
    fi
  done
  if [[ -z "$py" ]]; then
    find_toolcache_python
  fi
  if [[ -n "$py" ]]; then
    prepend_ld_library_path "$tc_lib"
    "$py" -I -m venv --clear "$venv"
  else
    uv_bin=""
    if command -v uv >/dev/null; then
      uv_bin=uv
    else
      for cand in "${HOME:-}/.local/bin/uv" "${HOME:-}/.cargo/bin/uv"; do
        if [[ -x "$cand" ]]; then
          uv_bin=$cand
          break
        fi
      done
    fi
    if [[ -n "$uv_bin" ]]; then
      "$uv_bin" venv --quiet --seed --clear --python "$want" "$venv"
    else
      echo "setup-env: no Python $want on PATH or toolcache and no uv to fetch one" >&2
      exit 1
    fi
  fi
  [[ -d "$venv/Scripts" ]] && bin=$venv/Scripts
  "$bin/python" -I -m pip install --quiet --only-binary=:all: --require-hashes \
    --requirement .github/requirements-ci.txt
  if [[ -n "$tc_lib" ]]; then
    printf '%s\n' "$tc_lib" >"$venv/.ld-library-path"
  else
    rm -f "$venv/.ld-library-path"
  fi
  printf '%s\n' "$key" >"$venv/.setup-env"
  echo "setup-env: installed .github/requirements-ci.txt into $venv"
fi

shellcheck_version=0.12.0
shellcheck_sha256=11b3672390576d2dc9d7172d52d51a90f917100b07e0f840a1a96bcc6bc9294e
have=""
for candidate in "$bin/shellcheck" shellcheck; do
  if [[ "$("$candidate" --version 2>/dev/null)" == *"version: $shellcheck_version"* ]]; then
    have=$candidate
    break
  fi
done
if [[ -n "$have" ]]; then
  echo "setup-env: shellcheck $shellcheck_version is current: $have"
elif [[ "$(uname -sm)" == "Linux x86_64" ]]; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  release=shellcheck-v$shellcheck_version
  curl -fsSL --retry 7 --retry-all-errors "https://github.com/koalaman/shellcheck/releases/download/v$shellcheck_version/$release.linux.x86_64.tar.gz" -o "$tmp/$release.tar.gz"
  got=$(hash_of "$tmp/$release.tar.gz")
  if [[ "$got" != "$shellcheck_sha256" ]]; then
    echo "setup-env: the shellcheck $shellcheck_version download failed its checksum" >&2
    exit 1
  fi
  tar -xzf "$tmp/$release.tar.gz" -C "$tmp"
  cp "$tmp/$release/shellcheck" "$bin/shellcheck"
  chmod +x "$bin/shellcheck"
  echo "setup-env: installed shellcheck $shellcheck_version into $bin"
else
  echo "setup-env: no shellcheck $shellcheck_version on PATH; install it to lint as CI does" >&2
fi

node_packages
git_hooks

if [[ "$playwright" = 1 ]]; then
  if sudo -n true 2>/dev/null; then
    node node_modules/playwright/cli.js install --with-deps chromium
  else
    node node_modules/playwright/cli.js install chromium
  fi
fi

if [[ -n "${GITHUB_PATH:-}" ]]; then
  printf '%s\n' "$bin" "$root/node_modules/.bin" >>"$GITHUB_PATH"
fi
if [[ -n "${GITHUB_ENV:-}" && -s "$venv/.ld-library-path" ]]; then
  IFS= read -r venv_ld_lib <"$venv/.ld-library-path" || true
  prepend_ld_library_path "$venv_ld_lib"
  if [[ -n "${LD_LIBRARY_PATH:-}" ]]; then
    printf 'LD_LIBRARY_PATH=%s\n' "$LD_LIBRARY_PATH" >>"$GITHUB_ENV"
  fi
fi
