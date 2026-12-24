#!/usr/bin/env bash
# shellcheck shell=bash

_JVM_REFERENCES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

jvm_settings_records() {
  [[ -r "$1" ]] || return 0
  awk -v kind=settings -f "$_JVM_REFERENCES_DIR/jvm-common.awk" -f "$_JVM_REFERENCES_DIR/gradle-references.awk" "$1"
}

jvm_build_records() {
  [[ -r "$1" ]] || return 0
  awk -v kind=build -f "$_JVM_REFERENCES_DIR/jvm-common.awk" -f "$_JVM_REFERENCES_DIR/gradle-references.awk" "$1"
}

jvm_pom_records() {
  [[ -r "$1" ]] || return 0
  awk -f "$_JVM_REFERENCES_DIR/jvm-common.awk" -f "$_JVM_REFERENCES_DIR/pom-references.awk" "$1"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'jvm-references.sh is sourced by collectors; it is not a command.\n' >&2
  exit 2
fi
