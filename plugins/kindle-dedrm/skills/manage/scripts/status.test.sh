#!/usr/bin/env bash
set -uo pipefail

SUT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/status.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

mkdir -p "${TMP}/bin" "${TMP}/relocated" "${TMP}/home/Documents"
printf '#!/usr/bin/env bash\nexit 0\n' >"${TMP}/bin/powershell.exe"
chmod +x "${TMP}/bin/powershell.exe"
content="${TMP}/home/Documents/My Kindle Content"

fails=0
assert_synced() {
  local label="$1" want="$2" got
  got="$(PATH="${TMP}/bin:${PATH}" HOME="${TMP}/home" USERPROFILE="${TMP}/home" \
    LOCALAPPDATA="${TMP}/home" APPDATA="${TMP}/home" bash "${SUT}" | grep -o 'synced=[0-9]*')"
  if [[ "${got}" == "synced=${want}" ]]; then
    printf 'ok   - %s\n' "${label}"
  else
    printf 'FAIL - %s (want synced=%s, got %s)\n' "${label}" "${want}" "${got:-no count}" >&2
    fails=$((fails + 1))
  fi
}

assert_synced "a missing content folder holds no books" 0

ln -s "${TMP}/relocated" "${content}"
assert_synced "an empty content folder holds no books" 0

mkdir "${content}/B01_EBOK" "${content}/"$'B02\nextra_EBOK' "${content}/cover-cache"
assert_synced "books are counted through a link, and a name with a line break counts once" 2

((fails == 0))
