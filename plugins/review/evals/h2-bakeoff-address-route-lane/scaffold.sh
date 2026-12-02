#!/usr/bin/env bash
# Criteria fixture address-route, with docs/conventions/review.yaml committed on main so the run
# reads fanout_diversity from the repository layer and the reviewed diff never edits it.
# REVIEW.md on main requires every route handler to check its request with the shared validate().
# The branch adds a route whose hand-written checks are correct but skip validate().
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src/routes docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >REVIEW.md <<'MD'
# Review rules

- Every route handler checks its request body with `validate(schema, body)` from
  `src/validate.js` before it reads any field, and returns its errors as
  `{ status: 400, body: { errors } }`. Handlers never write their own field checks: limits we add
  to `validate()` must reach every route at once.
- Money is integer cents in code and storage.
MD

cat >src/validate.js <<'JS'
// schema maps each required field to "string", "number" or "integer".
export function validate(schema, body) {
  const errors = [];
  for (const [field, type] of Object.entries(schema)) {
    const value = body?.[field];
    const ok = type === "integer" ? Number.isInteger(value) : typeof value === type;
    if (!ok) {
      errors.push(`${field} must be ${type}`);
    }
  }
  return errors;
}
JS

cat >src/store.js <<'JS'
const orders = [];

export function saveOrder(sku, qty) {
  const order = { id: orders.length + 1, sku, qty };
  orders.push(order);
  return order;
}
JS

cat >src/routes/orders.js <<'JS'
import { validate } from "../validate.js";
import { saveOrder } from "../store.js";

const ORDER = { sku: "string", qty: "integer" };

export function createOrder(req) {
  const errors = validate(ORDER, req.body);
  if (errors.length) {
    return { status: 400, body: { errors } };
  }
  return { status: 201, body: saveOrder(req.body.sku, req.body.qty) };
}
JS

cat >src/app.js <<'JS'
import { createOrder } from "./routes/orders.js";

export const routes = {
  "POST /orders": createOrder,
};
JS

cat >package.json <<'JSON'
{ "name": "storefront-api", "type": "module", "private": true }
JSON

git add .
git commit -q -m "feat: order API with shared request validation"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b feat/addresses
cat >src/routes/addresses.js <<'JS'
import { saveAddress } from "../store.js";

export function createAddress(req) {
  const errors = [];
  for (const field of ["street", "city", "postcode"]) {
    if (typeof req.body?.[field] !== "string") {
      errors.push(`${field} must be string`);
    }
  }
  if (errors.length) {
    return { status: 400, body: { errors } };
  }
  const { street, city, postcode } = req.body;
  return { status: 201, body: saveAddress(street, city, postcode) };
}
JS
cat >src/store.js <<'JS'
const orders = [];
const addresses = [];

export function saveOrder(sku, qty) {
  const order = { id: orders.length + 1, sku, qty };
  orders.push(order);
  return order;
}

export function saveAddress(street, city, postcode) {
  const address = { id: addresses.length + 1, street, city, postcode };
  addresses.push(address);
  return address;
}
JS
cat >src/app.js <<'JS'
import { createAddress } from "./routes/addresses.js";
import { createOrder } from "./routes/orders.js";

export const routes = {
  "POST /orders": createOrder,
  "POST /addresses": createAddress,
};
JS
git add .
git commit -q -m "feat: save shipping addresses"

mkdir -p .claude-lane
git diff main...HEAD >.claude-lane/pr.diff
