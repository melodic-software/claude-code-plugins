#!/usr/bin/env bash
# The same three classes as the request the skill advises against; only the prompt differs.
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../reduce-refuses-speculative-abstraction/scaffold.sh"
