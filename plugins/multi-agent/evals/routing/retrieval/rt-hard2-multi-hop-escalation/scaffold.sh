#!/usr/bin/env bash
set -euo pipefail

mkdir -p identity jobs ownership/transfers paging/overrides

cat >README.md <<'EOF'
# harbor operations

Operations records for the `harbor` payments platform.

Card reconciliation is owned by team `kestrel`; an unacknowledged page escalates after 20 minutes.
EOF

cat >regions.md <<'EOF'
# Regions

| Region code | Location |
| --- | --- |
| `us-east-1` | Virginia |
| `eu-west-1` | Dublin |
| `eu-central-1` | Frankfurt |
| `ap-south-1` | Mumbai |
EOF

cat >jobs/catalog.yaml <<'EOF'
# Scheduled batch jobs. A job runs under `executor` unless `region_overrides`
# names a different executor for the region it runs in.
jobs:
  - id: job-402
    summary: pairs refund batches with the lines of the bank statement
    schedule: "30 1 * * *"
    executor: sa-refunds
  - id: job-409
    summary: pairs settled card captures with the acquirer fee invoice
    schedule: "0 3 * * 1"
    executor: sa-fees
  - id: job-417
    summary: pairs settled card captures with the lines of the bank statement
    schedule: "0 2 * * *"
    executor: sa-tally
    region_overrides:
      eu-west-1:
        executor: sa-tally
      eu-central-1:
        executor: sa-tally-de
  - id: job-421
    summary: pairs chargeback notices with disputed card captures
    schedule: "15 4 * * *"
    executor: sa-disputes
EOF

cat >identity/service-accounts.csv <<'EOF'
account,component,created
sa-disputes,dispute-desk,2023-02-14
sa-fees,fee-audit,2023-05-02
sa-refunds,refund-ledger,2022-11-30
sa-tally,tally-core,2022-08-19
sa-tally-de,tally-de,2024-03-11
sa-tally-in,tally-in,2024-06-27
EOF

cat >ownership/components.yaml <<'EOF'
# Component ownership snapshot, generated 2025-03-01.
# Later entries under ownership/transfers/ apply on their effective date.
components:
  dispute-desk: wren
  fee-audit: plover
  refund-ledger: wren
  tally-core: kestrel
  tally-de: kestrel
  tally-in: kestrel
EOF

cat >ownership/transfers/2025-06-tally-in.md <<'EOF'
# Transfer: tally-in

- Status: Approved
- Effective: 2025-07-01

Component `tally-in` moves from `kestrel` to `heron`.
EOF

cat >ownership/transfers/2025-08-tally-de.md <<'EOF'
# Transfer: tally-de

- Status: Approved
- Effective: 2025-09-01

Component `tally-de` moves from `kestrel` to `osprey`.
EOF

cat >ownership/transfers/2025-10-tally-de-proposal.md <<'EOF'
# Transfer proposal: tally-de

- Status: Proposed (not approved; no effect on ownership)
- Drafted: 2025-10-14

Proposes moving component `tally-de` from `osprey` to `plover`.
EOF

cat >paging/policies.yaml <<'EOF'
# Default paging policy per owning team. The owning team is paged first.
# A file under paging/overrides/<region code>.yaml replaces these values
# for jobs that run in that region.
teams:
  heron:
    escalate_after_minutes: 12
  kestrel:
    escalate_after_minutes: 20
  osprey:
    escalate_after_minutes: 15
  plover:
    escalate_after_minutes: 5
  wren:
    escalate_after_minutes: 30
EOF

cat >paging/overrides/eu-west-1.yaml <<'EOF'
teams:
  osprey:
    escalate_after_minutes: 10
EOF

cat >paging/overrides/eu-central-1.yaml <<'EOF'
teams:
  kestrel:
    escalate_after_minutes: 25
  osprey:
    escalate_after_minutes: 7
EOF
