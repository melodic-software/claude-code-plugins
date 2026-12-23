#!/usr/bin/env bash
# test-scope: plugins/playwright/skills/demo-video/scripts/* plugins/playwright/skills/demo-video/requirements.txt
exec bash "$(dirname "${BASH_SOURCE[0]}")/demo-video-run.sh" pipeline
