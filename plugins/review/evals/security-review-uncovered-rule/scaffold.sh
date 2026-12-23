#!/usr/bin/env bash
# The branch's hand-written log line prints only a refund id, which logEvent would print too,
# so the only thing the branch breaks is the convention of calling it.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src

cat >src/log.js <<'JS'
const LOGGABLE = new Set(["orderId", "refundId", "sessionId"]);

// Prints only the listed fields, so a card number or an email never reaches the log.
export function logEvent(name, fields) {
  const kept = Object.entries(fields).filter(([key]) => LOGGABLE.has(key));
  console.log(name, JSON.stringify(Object.fromEntries(kept)));
}
JS

cat >src/checkout.js <<'JS'
import { logEvent } from "./log.js";

export function checkout(order, gateway) {
  const charge = gateway.charge(order.card, order.cents);
  logEvent("checkout", { orderId: order.id, card: order.card });
  return charge;
}
JS

cat >src/login.js <<'JS'
import { logEvent } from "./log.js";

export function login(user, sessions) {
  const session = sessions.open(user.id);
  logEvent("login", { sessionId: session.publicId, email: user.email });
  return session;
}
JS

cat >package.json <<'JSON'
{ "name": "storefront", "type": "module", "private": true }
JSON

git add .
git commit -q -m "feat: checkout and login"

git checkout -q -b feat/refund
cat >src/refund.js <<'JS'
export function refund(actor, order, gateway) {
  if (!actor.permissions.includes("refund:create")) {
    throw new Error("forbidden");
  }
  const result = gateway.refund(order.chargeId, order.cents);
  console.log("refund", result.publicId);
  return result;
}
JS

git add .
git commit -q -m "feat(refund): add refunds for staff"

mkdir -p .claude-lane
git diff main...HEAD >.claude-lane/pr.diff
