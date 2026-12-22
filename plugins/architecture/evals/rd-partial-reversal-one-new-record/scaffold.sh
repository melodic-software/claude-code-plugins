#!/usr/bin/env bash
# Two decision records; 0002 decides both the public API style and how it pages.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/adr src/api

cat >docs/adr/0001-store-orders-in-postgresql.md <<'MD'
# Store orders in PostgreSQL

Status: accepted

Orders need multi-row transactions, so we store them in PostgreSQL.

## Considered options

- MongoDB: cross-document transactions added latency.
MD

cat >docs/adr/0002-serve-the-public-api-over-graphql-with-offset-paging.md <<'MD'
# Serve the public API over GraphQL with offset paging

Status: accepted

Partners asked for flexible queries, so the public API is a GraphQL endpoint. Lists page by offset,
which every partner's client already handled.

## Considered options

- REST: each partner view needed its own endpoint.
- Cursor paging: more work for partners at launch.
MD

cat >src/api/schema.graphql <<'GQL'
# ADR 0002
type Query {
  orders(offset: Int!, limit: Int!): [Order!]!
}
GQL

git add -A
git commit -q -m "Orders service with two decision records"
