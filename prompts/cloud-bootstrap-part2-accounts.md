# Part 2: per-account cloud environment setup

Hub: [cloud-bootstrap-rollout.md](cloud-bootstrap-rollout.md). Takes ~2 minutes per account.

For each claude.ai account, at [claude.ai/code](https://claude.ai/code) → environment selector →
edit **Default** (one environment per account; see
[One environment per account?](cloud-bootstrap-rollout.md#one-environment-per-account)):

1. **Network access**: **Full** (operator decision 2026-08-22; rationale in
   [cloud-fleet-setup.md](../docs/cloud-fleet-setup.md#step-1-the-shared-environment-claudeai-ui-one-time)).
   For an account that handles sensitive material, use the complete **Custom** recipe there.
2. **Environment variables**: none (who can read them is in
   [Set environment variables](https://code.claude.com/docs/en/cloud-environments#set-environment-variables)).
3. **Setup script**: paste the canonical stub below (same as
   [cloud-fleet-setup.md](../docs/cloud-fleet-setup.md) step 1), save. Saving rebuilds the
   environment cache, which is also how a later standards component change is picked up early:
   any trivial edit-and-save forces a rebuild.

   ```bash
   #!/bin/bash
   curl -fsSL https://raw.githubusercontent.com/melodic-software/standards/main/components/cloud-environment/setup.sh \
     -o /tmp/melodic-env-setup.sh && bash /tmp/melodic-env-setup.sh
   exit 0
   ```

4. **Verify**: run the
   [verification checklist](../docs/cloud-fleet-setup.md#verification-checklist), starting with the
   completion stamp.
