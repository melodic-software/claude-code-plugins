#!/usr/bin/env bash
# shellcheck shell=bash

_RUST_REFERENCES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

rust_manifest_records() {
  [[ -r "$1" ]] || return 0
  awk -f "$_RUST_REFERENCES_DIR/manifest-common.awk" -f "$_RUST_REFERENCES_DIR/toml-common.awk" -f "$_RUST_REFERENCES_DIR/rust-references.awk" "$1"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'rust-references.sh is sourced by collectors; it is not a command.\n' >&2
  exit 2
fi
