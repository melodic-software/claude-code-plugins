#!/usr/bin/env bash
set -euo pipefail

sock=/var/run/docker.sock
if [[ -e "$sock" ]]; then
  sudo chmod 600 "$sock"
fi
sudo rm -f /etc/sudoers.d/runner
if sudo -n true 2>/dev/null; then
  echo "::error::sudo still works for the runner user"
  exit 1
fi
if [[ -e "$sock" ]] && [[ -r "$sock" || -w "$sock" ]]; then
  echo "::error::the docker socket is still open to the runner user"
  exit 1
fi
