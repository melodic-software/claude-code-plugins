#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

actions="${API_BUDGET_SCRIPT:?API_BUDGET_SCRIPT is required: run setup-api-budget first}"
actions="${actions%/*}/.."
analysis="$actions/check-static-analysis"
ESTATE_ACTION="$actions/check-estate-extras/action.yml"
ACTIONLINT_WINDOWS_VERSION="1.17.1"
ACTIONLINT_WINDOWS_AMD64_SHA256="7a0e1a2466029df6b57e0e2690951a05339d05155fb7a4be80a8b14dc81586b8"
SQRUFF_WINDOWS_VERSION="0.45.0"
SQRUFF_WINDOWS_AMD64_SHA256="19700c9ca083354080b998287db06a067a44aea884361e7779f16be23d20fc37"
# Why: ci-workflows has no gdtoolkit pin yet.
GDTOOLKIT_VERSION="4.8.0"
GH_PREFLIGHT_VERSION="0.14.0"
GH_PREFLIGHT_LINUX_AMD64_SHA256="49c879ac43d6760e55df0223ab9a0f1d67db778981ec1bdacf1cb2ef6d10ccc1"
GH_PREFLIGHT_LINUX_ARM64_SHA256="01cb1d42c7ee59aa76b1f60014d6971e570c01d2c03e511a55728b8fba5ba2b7"
GH_PREFLIGHT_WINDOWS_AMD64_SHA256="b6cc6f52223b97310123cc51eac1d2e930bd17f983a0c14566e256b5033acfa4"
HYPERFINE_VERSION="2.0.0"
HYPERFINE_LINUX_AMD64_SHA256="38e59087bd65520930a13cf513d8a493b7043741e8ad62349a8a9929eb61bc5c"
HYPERFINE_LINUX_ARM64_SHA256="f0591c2cb8f66f2d2624d23979cf96dc99a67cb935f9925c82b9a4e3ffe5b2e1"
HYPERFINE_WINDOWS_AMD64_SHA256="3dec51acee1060908e67948838d6bc0a7aacde0774acebfa4afb220dcf0bc078"

read_pin() {
  local tool=$1 file=$2 expression=$3 version
  version="$(sed -n "$expression" "$file" | head -n 1)" || version=""
  [[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
    echo "::error::install-hook-linters.sh: $file holds no $tool version in the form this script reads. Fix: read the version from where ci-workflows now pins it. Not a fix: a second pin here." >&2
    exit 1
  }
  printf '%s' "$version"
}

require_version() {
  local tool=$1 version=$2 got
  got="$("$tool" --version)"
  [[ "$got" == *"$version"* ]] || {
    echo "::error::install-hook-linters.sh: $tool on PATH reports '$got', not the installed $version." >&2
    exit 1
  }
}

install_wheel() {
  local tool=$1 package=$2 version=$3
  python -m pip install --disable-pip-version-check --only-binary=:all: "$package==$version"
  require_version "$tool" "$version"
}

read_static_pin() {
  local tool=$1 key=${1^^}
  read_pin "$tool" "$analysis/tools/$tool.mjs" 's/^const PINNED_'"${key//-/_}"'_VERSION = "\(.*\)";$/\1/p'
}

read_sqruff_checksum() {
  local arch=$1 expression=$2 checksum
  checksum="$(sed -n "$expression" "$ESTATE_ACTION")"
  [[ "$checksum" =~ ^[0-9a-f]{64}$ ]] || {
    echo "::error::install-hook-linters.sh: $ESTATE_ACTION holds no valid sqruff $arch SHA-256. Fix: read the checksum from where ci-workflows pins it. Not a fix: an unchecked download." >&2
    exit 1
  }
  printf '%s' "$checksum"
}

install_sqruff() {
  local version releases release sha256 sha256_arm64
  version="$(read_pin sqruff "$ESTATE_ACTION" '/^  sqruff-version:/,/^  [a-z]/s/^    default: //p')"
  releases="https://github.com/quarylabs/sqruff/releases/download/v$version"
  if [[ "${RUNNER_OS:?RUNNER_OS is required}" == Windows ]]; then
    require_windows_pin sqruff "$version" "$SQRUFF_WINDOWS_VERSION"
    install_windows_release sqruff "$version" "$releases" sqruff-windows-x86_64.zip "sha256:$SQRUFF_WINDOWS_AMD64_SHA256"
    return
  fi
  sha256="$(read_sqruff_checksum X64 '/^  sqruff-sha256:/,/^  [a-z]/s/^    default: //p')"
  sha256_arm64="$(read_sqruff_checksum ARM64 's/^        SQRUFF_SHA256_ARM64: //p')"
  release="$releases/sqruff-linux"
  URL="$release-x86_64-musl.tar.gz" SHA256="$sha256" \
    URL_ARM64="$release-aarch64-musl.tar.gz" SHA256_ARM64="$sha256_arm64" \
    BIN=sqruff ARCHIVE_MEMBER=sqruff bash "$actions/_shared/install-release.sh"
  require_version "${RUNNER_TEMP:?RUNNER_TEMP is required}/ci-workflows/bin/sqruff" "$version"
}

install_gh_preflight() {
  local releases="https://github.com/melodic-software/gh-preflight/releases/download/v$GH_PREFLIGHT_VERSION"
  if [[ "${RUNNER_OS:?RUNNER_OS is required}" == Windows ]]; then
    URL="$releases/windows-amd64.exe" SHA256="$GH_PREFLIGHT_WINDOWS_AMD64_SHA256" \
      BIN=gh-preflight.exe bash "$actions/_shared/install-release.sh"
    return
  fi
  URL="$releases/linux-amd64" SHA256="$GH_PREFLIGHT_LINUX_AMD64_SHA256" \
    URL_ARM64="$releases/linux-arm64" SHA256_ARM64="$GH_PREFLIGHT_LINUX_ARM64_SHA256" \
    BIN=gh-preflight bash "$actions/_shared/install-release.sh"
}

install_hyperfine() {
  local release="hyperfine-v$HYPERFINE_VERSION" releases
  releases="https://github.com/sharkdp/hyperfine/releases/download/v$HYPERFINE_VERSION/$release"
  if [[ "${RUNNER_OS:?RUNNER_OS is required}" == Windows ]]; then
    URL="$releases-x86_64-pc-windows-msvc.zip" SHA256="$HYPERFINE_WINDOWS_AMD64_SHA256" \
      BIN=hyperfine.exe ARCHIVE_MEMBER="$release-x86_64-pc-windows-msvc/hyperfine.exe" \
      bash "$actions/_shared/install-release.sh"
    return
  fi
  URL="$releases-x86_64-unknown-linux-musl.tar.gz" SHA256="$HYPERFINE_LINUX_AMD64_SHA256" \
    ARCHIVE_MEMBER="$release-x86_64-unknown-linux-musl/hyperfine" \
    URL_ARM64="$releases-aarch64-unknown-linux-musl.tar.gz" SHA256_ARM64="$HYPERFINE_LINUX_ARM64_SHA256" \
    ARCHIVE_MEMBER_ARM64="$release-aarch64-unknown-linux-musl/hyperfine" \
    BIN=hyperfine STRIP_COMPONENTS=1 bash "$actions/_shared/install-release.sh"
}

install_windows_release() {
  local tool=$1 version=$2 release=$3 asset=$4 checksum_spec=$5 bin work
  bin="${RUNNER_TEMP:?RUNNER_TEMP is required}/$tool-bin"
  work="$(mktemp -d "$RUNNER_TEMP/$tool.XXXXXXXX")"
  curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$work/$asset" "$release/$asset"
  if [[ "$checksum_spec" == sha256:* ]]; then
    printf '%s  %s\n' "${checksum_spec#sha256:}" "$asset" | (cd "$work" && sha256sum -c -)
  else
    curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$work/$checksum_spec" "$release/$checksum_spec"
    (cd "$work" && tr -d '\r' <"$checksum_spec" | grep -E "[ *]$asset\$" | sha256sum -c -)
  fi
  mkdir -p "$bin"
  if [[ "$asset" == *.zip ]]; then
    (cd "$work" && python -I -m zipfile -e "$asset" unpacked)
    mv "$work/unpacked/$tool.exe" "$bin/$tool.exe"
  else
    mv "$work/$asset" "$bin/$tool.exe"
  fi
  chmod +x "$bin/$tool.exe"
  require_version "$bin/$tool.exe" "$version"
  if command -v cygpath >/dev/null 2>&1; then bin="$(cygpath -w "$bin")"; fi
  echo "$bin" >>"${GITHUB_PATH:?GITHUB_PATH is required}"
}

require_windows_pin() {
  local tool=$1 version=$2 pinned=$3 prefix="${1^^}_WINDOWS"
  [[ "$version" == "$pinned" ]] || {
    echo "::error::install-hook-linters.sh: $tool pin is $version, but Windows SHA-256 is pinned for $pinned. Fix: update ${prefix}_VERSION and ${prefix}_AMD64_SHA256 together. Not a fix: skipping verification." >&2
    exit 1
  }
}

require_windows() {
  [[ "${RUNNER_OS:?RUNNER_OS is required}" == Windows ]] || {
    echo "::error::install-hook-linters.sh: $1 is installed here on Windows only. Fix: use the ci-workflows action $1 on this runner. Not a fix: a second download here." >&2
    exit 2
  }
}

read_action_pin() {
  read_pin "$1" "$actions/$1/action.yml" '/^  version:/,/^  [a-z]/s/^    default: //p'
}

for tool in "$@"; do
  case "$tool" in
    zizmor)
      version="$(read_action_pin zizmor)"
      install_wheel zizmor zizmor "$version"
      ;;
    yamllint | tombi)
      version="$(read_static_pin "$tool")"
      install_wheel "$tool" "$tool" "$version"
      ;;
    ast-grep)
      version="$(read_static_pin "$tool")"
      install_wheel "$tool" ast-grep-cli "$version"
      ;;
    gdtoolkit) install_wheel gdformat "$tool" "$GDTOOLKIT_VERSION" ;;
    sqruff) install_sqruff ;;
    gh-preflight) install_gh_preflight ;;
    hyperfine) install_hyperfine ;;
    hadolint)
      if [[ "${RUNNER_OS:?RUNNER_OS is required}" == Windows ]]; then
        version="$(read_pin hadolint "$analysis/install-hadolint.sh" 's/^version="\(.*\)"$/\1/p')"
        install_windows_release hadolint "$version" "https://github.com/hadolint/hadolint/releases/download/v$version" \
          hadolint-windows-x86_64.exe checksums.sha256
      else
        bash "$analysis/install-hadolint.sh"
      fi
      ;;
    actionlint)
      require_windows actionlint
      version="$(read_action_pin actionlint)"
      require_windows_pin actionlint "$version" "$ACTIONLINT_WINDOWS_VERSION"
      install_windows_release actionlint "$version" "https://github.com/kjanat/actionlint/releases/download/v$version" \
        "actionlint_${version}_windows_amd64.zip" "sha256:$ACTIONLINT_WINDOWS_AMD64_SHA256"
      ;;
    *)
      echo "::error::install-hook-linters.sh: unknown linter $tool" >&2
      exit 2
      ;;
  esac
done
