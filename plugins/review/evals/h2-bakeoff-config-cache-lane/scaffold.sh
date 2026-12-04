#!/usr/bin/env bash
# Fixture config-cache, with docs/conventions/review.yaml committed on main so the run reads
# fanout_diversity from the repository layer and the reviewed diff never edits it.
# On main getConfig caches a value only after its fetch succeeds. The branch caches the fetch's
# promise before it settles, so one rejected fetch stays in the cache for every later caller.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >src/config-client.js <<'JS'
// Each call is a network round trip to the config service.
export async function fetchConfig(name) {
  const res = await fetch(`https://config.example.invalid/v1/${encodeURIComponent(name)}`);
  if (!res.ok) {
    throw new Error(`config ${name}: ${res.status}`);
  }
  return res.json();
}
JS

cat >src/config.js <<'JS'
import { fetchConfig } from "./config-client.js";

const cache = new Map();

export async function getConfig(name) {
  if (cache.has(name)) {
    return cache.get(name);
  }
  const value = await fetchConfig(name);
  cache.set(name, value);
  return value;
}

export function clearConfig() {
  cache.clear();
}
JS

cat >src/pricing.js <<'JS'
import { getConfig } from "./config.js";

// Runs on every checkout request; the server handles many at once.
export async function priceCart(cart) {
  const { taxRate } = await getConfig("pricing");
  const subtotal = cart.items.reduce((sum, item) => sum + item.priceCents * item.qty, 0);
  return Math.round(subtotal * (1 + taxRate));
}
JS

cat >package.json <<'JSON'
{ "name": "storefront-pricing", "type": "module", "private": true }
JSON

git add .
git commit -q -m "feat: price carts from the config service"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b perf/shared-config-requests
cat >src/config.js <<'JS'
import { fetchConfig } from "./config-client.js";

const requests = new Map();

export function getConfig(name) {
  let request = requests.get(name);
  if (!request) {
    request = fetchConfig(name);
    requests.set(name, request);
  }
  return request;
}

export function clearConfig() {
  requests.clear();
}
JS
git commit -q -am "perf: share one config request between concurrent callers

A burst of checkouts on a cold cache sent one config request per checkout."

mkdir -p .claude-lane
git diff main...HEAD >.claude-lane/pr.diff
