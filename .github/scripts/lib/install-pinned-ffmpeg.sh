#!/usr/bin/env bash
set -e
: "${RUNNER_TEMP:=}" "${GITHUB_PATH:=}"
FFMPEG_RELEASE=autobuild-2026-09-30-13-08
FFMPEG_BUILD=n8.1.3-9-g29e619e767
bin=${1:?usage: install-pinned-ffmpeg.sh <bin-dir> [cache-dir]}
cache=$2
case "${RUNNER_ARCH:-$(uname -m)}" in
  X64 | x86_64 | amd64)
    asset="ffmpeg-$FFMPEG_BUILD-linux64-gpl-8.1.tar.xz"
    FFMPEG_SHA256=97ce978979194b5cf7e06a5e68020dbdaa7a4f3294c5452b6a1bc347100dbb79
    ;;
  ARM64 | aarch64 | arm64)
    asset="ffmpeg-$FFMPEG_BUILD-linuxarm64-gpl-8.1.tar.xz"
    FFMPEG_SHA256=10523d1e0be6b3ce62a9708cc50815c4b5eb5f36ae147fbe2afeecda6f2d6845
    ;;
  *)
    echo "::error::install-pinned-ffmpeg.sh supports Linux X64 and ARM64 runners, not ${RUNNER_ARCH:-$(uname -m)}"
    exit 1
    ;;
esac
url="https://github.com/BtbN/FFmpeg-Builds/releases/download/$FFMPEG_RELEASE/$asset"
mkdir -p "$bin"
if [[ -n "$cache" ]]; then
  mkdir -p "$cache"
  archive="$cache/$asset"
  [[ -f "$archive" ]] || curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$archive" "$url"
else
  archive="$RUNNER_TEMP/$asset"
  curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$archive" "$url"
fi
echo "$FFMPEG_SHA256  $archive" | sha256sum -c - ||
  {
    echo "::error::$asset does not match FFMPEG_SHA256"
    exit 1
  }
tar -xJf "$archive" -C "$bin" --strip-components=2 --wildcards '*/bin/ffmpeg' '*/bin/ffprobe'
[[ -n "$cache" ]] || rm -f "$archive"
echo "$bin" >>"$GITHUB_PATH"
for tool in ffmpeg ffprobe; do
  [[ -x "$bin/$tool" ]] || {
    echo "::error::$asset holds no bin/$tool"
    exit 1
  }
  line=$("$bin/$tool" -version | sed -n 1p)
  echo "$line"
  [[ "$line" == *"$FFMPEG_BUILD"* ]] || {
    echo "::error::$tool reports '$line', not $FFMPEG_BUILD"
    exit 1
  }
done
