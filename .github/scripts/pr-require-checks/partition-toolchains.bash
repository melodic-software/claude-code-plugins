# shellcheck shell=bash

check_requirement_locks() {
  local dir stale
  for dir in plugins/animation plugins/playwright/skills/demo-video lib/media-render; do
    stale=$(comm -23 <(grep -oE '^[A-Za-z0-9._-]+==[^ ]+' "$dir/requirements.in" | sort) \
      <(grep -oE '^[A-Za-z0-9._-]+==[^ ]+' "$dir/requirements.txt" | sort) | paste -sd ' ')
    [[ -z "$stale" ]] || {
      echo "::error::$dir/requirements.txt lacks $stale from requirements.in; regenerate the lock"
      exit 1
    }
  done
}

install_python_requirements() {
  local needs="$1"
  local requirements=(--requirement .github/requirements-ci.txt)
  [[ "$needs" != *animation* ]] || requirements+=(--requirement plugins/animation/requirements.txt)
  [[ "$needs" != *demovideo* ]] || requirements+=(--requirement plugins/playwright/skills/demo-video/requirements.txt)
  [[ "$needs" != *mediarender* ]] || requirements+=(--requirement lib/media-render/requirements.txt)
  python -m pip install --user --only-binary=:all: --require-hashes "${requirements[@]}"

  if [[ "$needs" == *mediarender* ]]; then
    python -m playwright install --only-shell chromium
  fi
}

export_tool_paths() {
  [[ -z "${GITHUB_PATH:-}" ]] || {
    echo "${GITHUB_WORKSPACE:-$PWD}/node_modules/.bin" >>"$GITHUB_PATH"
    echo "$HOME/.local/bin" >>"$GITHUB_PATH"
  }
}

install_ffmpeg_and_duckdb() {
  local needs="$1"
  if [[ "$needs" == *demovideo* || "$needs" == *mediarender* ]]; then
    bash .github/scripts/lib/install-pinned-ffmpeg.sh "$HOME/.local/bin" "$HOME/.cache/ci-tools-ffmpeg"
  fi

  if [[ "$needs" == *duckdb* ]]; then
    bash .github/scripts/lib/install-pinned-duckdb.sh "${RUNNER_TEMP:-/tmp}/duckdb" "$HOME/.cache/ci-tools"
  fi
}
