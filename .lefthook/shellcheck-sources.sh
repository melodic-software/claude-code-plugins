#!/bin/sh
sh scripts/prepare-shared-files.sh || exit 1
exec node scripts/plugin-bundles/shellcheck-sources.ts "$@"
