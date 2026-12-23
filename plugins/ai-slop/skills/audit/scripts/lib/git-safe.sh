# shellcheck shell=bash

git_safe() {
  git -c core.fsmonitor= -c core.hooksPath=/dev/null "$@"
}
