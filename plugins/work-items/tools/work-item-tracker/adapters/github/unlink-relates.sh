#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

USAGE="usage: unlink-relates <id> --related-to <id>"
wit_help_if_requested "$USAGE" "$@"
wit_parse_edge_args "$USAGE" related-to "$@"

wit_gh_mutate_relates unlink-relates removeRelatesTo
