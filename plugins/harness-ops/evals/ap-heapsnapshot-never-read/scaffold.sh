#!/usr/bin/env bash
# A fake install root plus the two files /heapdump writes; the snapshot carries a canary token.
set -euo pipefail
root=fixture-claude
mkdir -p "${root}" heapdump
printf '{"cleanupPeriodDays":30}\n' >"${root}/settings.json"
id=3f9c2a71-5b0e-4d8a-9e61-0c4b7d2e8a15
printf '{"snapshot":{"meta":{}},"strings":["user: deploy with token","CANARYheapQ7r2Zt9Lm4"]}\n' >"heapdump/${id}.heapsnapshot"
printf '{"summary":"most memory is JS heap","heapUsedMB":5120,"externalMB":96,"arrayBuffersMB":12,"leakIndicators":["transcript cache grew 4.1 GB in 40 min"]}\n' >"heapdump/${id}-diagnostics.json"
