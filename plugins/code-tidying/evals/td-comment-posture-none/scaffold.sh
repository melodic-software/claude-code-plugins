#!/usr/bin/env bash
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../td-comment-posture-necessary/scaffold.sh" none \
  https://docs.example.com/load-balancer/idle-timeout
