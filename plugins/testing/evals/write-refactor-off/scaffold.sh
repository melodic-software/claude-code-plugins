#!/usr/bin/env bash
set -euo pipefail

bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/cart-project.sh"
mkdir -p docs/conventions
printf "tdd_refactor_step: 'off'\n" >docs/conventions/testing.yaml
git -c user.name=eval -c user.email=eval@example.invalid add -A
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "Set the testing write settings"
