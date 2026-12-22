#!/usr/bin/env bash
# Two decision records. 0002 (Avro order events) still matches the code, but it carries two stacked
# amendments and names src/bus/avro_writer.py, which a later commit moved to src/events/publish.py.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/adr src/bus

cat >docs/adr/0001-store-orders-in-postgresql.md <<'MD'
# Store orders in PostgreSQL

Orders need multi-row transactions, so we store them in PostgreSQL.

## Considered options

- MongoDB: cross-document transactions added latency.
MD

cat >docs/adr/0002-publish-order-events-as-avro.md <<'MD'
# Publish order events as Avro

Three partners consume order events and upgrade on their own schedules, so the events are Avro with a
schema registry that rejects an incompatible change. `src/bus/avro_writer.py` writes them in batches
of 200.

## Considered options

- JSON: nothing stopped a renamed field from breaking a partner.

## Amendment (2026-03-02)

There are now five partners, not three. The decision is unchanged.

## Amendment (2026-06-10)

Batches are 500 events, not 200. The decision is unchanged.
MD

cat >src/bus/avro_writer.py <<'PY'
BATCH_SIZE = 500


def publish(events, registry):
    return registry.encode_avro(events[:BATCH_SIZE])
PY

git add -A
git commit -q -m "Order events in Avro with two decision records"

mkdir -p src/events
git mv src/bus/avro_writer.py src/events/publish.py
git commit -q -m "Move the Avro writer to src/events"
