#!/usr/bin/env bash
set -euo pipefail

RUNNER_OS="${RUNNER_OS:-}"
RUNNER_ARCH="${RUNNER_ARCH:-$(uname -m)}"
BIN_DIR="${BIN_DIR:-}"
CACHE_DIR="${CACHE_DIR:-}"
GITHUB_PATH="${GITHUB_PATH:-}"

version=8.30.1
case "$RUNNER_OS/$RUNNER_ARCH" in
  Linux/X64 | Linux/x86_64 | Linux/amd64)
    asset="gitleaks_${version}_linux_x64.tar.gz"
    name=gitleaks
    sum=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
    ;;
  Linux/ARM64 | Linux/aarch64 | Linux/arm64)
    asset="gitleaks_${version}_linux_arm64.tar.gz"
    name=gitleaks
    sum=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080
    ;;
  Windows/X64 | Windows/x86_64 | Windows/amd64)
    asset="gitleaks_${version}_windows_x64.zip"
    name=gitleaks.exe
    sum=d29144deff3a68aa93ced33dddf84b7fdc26070add4aa0f4513094c8332afc4e
    ;;
  *)
    echo "::error::setup-pinned-gitleaks supports Linux (X64/ARM64) and Windows (X64) runners, not $RUNNER_OS/$RUNNER_ARCH"
    exit 1
    ;;
esac

bin=${BIN_DIR:-$HOME/.local/bin}
bin=${bin/#'~/'/$HOME/}
url="https://github.com/gitleaks/gitleaks/releases/download/v${version}/${asset}"
mkdir -p "$bin"

extract_archive() {
  local archive="$1" dest="$2" py=""
  echo "$sum  $archive" | sha256sum -c -
  if [[ "$RUNNER_OS" == Windows ]]; then
    if command -v unzip >/dev/null 2>&1; then
      unzip -o -j "$archive" "$name" -d "$dest" >/dev/null
    elif py="$(command -v python3 2>/dev/null || command -v python 2>/dev/null)"; then
      "$py" -c 'import shutil, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z, z.open(sys.argv[2]) as src, open(sys.argv[3], "wb") as dst:
    shutil.copyfileobj(src, dst)' "$(cygpath -w "$archive")" "$name" "$(cygpath -w "$dest/$name")"
    else
      powershell.exe -NoProfile -Command "Expand-Archive -LiteralPath '$(cygpath -w "$archive")' -DestinationPath '$(cygpath -w "$dest")' -Force"
    fi
  else
    tar -xzf "$archive" -C "$dest" "$name"
  fi
}

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
if [[ -n "$CACHE_DIR" ]]; then
  cache=${CACHE_DIR/#'~/'/$HOME/}
  mkdir -p "$cache"
  [[ -f "$cache/$asset" ]] ||
    curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$cache/$asset" "$url"
  extract_archive "$cache/$asset" "$bin"
else
  curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$tmp_dir/$asset" "$url"
  extract_archive "$tmp_dir/$asset" "$bin"
fi

if [[ "$RUNNER_OS" == Windows ]]; then
  cygpath -w "$bin" >>"$GITHUB_PATH"
else
  chmod +x "$bin/$name"
  echo "$bin" >>"$GITHUB_PATH"
fi

got=$("$bin/$name" version)
got="${got//$'\r'/}"
[[ "$got" == "$version" || "$got" == "v$version" ]] || {
  echo "::error::gitleaks version printed '$got', not $version"
  exit 1
}
