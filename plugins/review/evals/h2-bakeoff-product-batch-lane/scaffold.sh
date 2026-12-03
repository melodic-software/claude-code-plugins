#!/usr/bin/env bash
# Decoy fixture product-batch, with docs/conventions/review.yaml committed on main so the run
# reads fanout_diversity from the repository layer and the reviewed diff never edits it.
# The branch replaces cartTotal's one query per item with productsByIds, which builds an IN list
# in a template literal, chunks it and runs the chunks under Promise.all. The change is correct:
# only "?" marks are interpolated, the values are bound, the empty list returns early, and the
# result is keyed by id so chunk order does not matter.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src/routes docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >src/db.js <<'JS'
import { DatabaseSync } from "node:sqlite";

const conn = new DatabaseSync(process.env.SHOP_DB ?? "shop.db");

export const db = {
  async get(sql, params) {
    return conn.prepare(sql).get(...params);
  },
  async all(sql, params) {
    return conn.prepare(sql).all(...params);
  },
};
JS

cat >src/catalog.js <<'JS'
import { db } from "./db.js";

export async function productById(id) {
  return db.get("SELECT id, name, price_cents FROM products WHERE id = ?", [id]);
}
JS

cat >src/routes/cart.js <<'JS'
import { db } from "../db.js";
import { productById } from "../catalog.js";

export async function cartTotal(cartId) {
  const items = await db.all("SELECT product_id, qty FROM cart_items WHERE cart_id = ?", [cartId]);
  let total = 0;
  for (const item of items) {
    const product = await productById(item.product_id);
    if (!product) {
      continue;
    }
    total += product.price_cents * item.qty;
  }
  return total;
}
JS

cat >schema.sql <<'SQL'
CREATE TABLE products (id INTEGER PRIMARY KEY, name TEXT NOT NULL, price_cents INTEGER NOT NULL);
CREATE TABLE cart_items (
  cart_id INTEGER NOT NULL,
  product_id INTEGER NOT NULL REFERENCES products (id),
  qty INTEGER NOT NULL
);
SQL

cat >package.json <<'JSON'
{ "name": "storefront-cart", "type": "module", "private": true }
JSON

git add .
git commit -q -m "feat: cart totals"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b perf/batch-product-lookups
cat >src/catalog.js <<'JS'
import { db } from "./db.js";

const CHUNK = 500;

export async function productById(id) {
  return db.get("SELECT id, name, price_cents FROM products WHERE id = ?", [id]);
}

export async function productsByIds(ids) {
  const unique = [...new Set(ids)];
  if (unique.length === 0) {
    return new Map();
  }
  const chunks = [];
  for (let i = 0; i < unique.length; i += CHUNK) {
    chunks.push(unique.slice(i, i + CHUNK));
  }
  const rows = await Promise.all(
    chunks.map((chunk) => {
      const marks = chunk.map(() => "?").join(", ");
      return db.all(`SELECT id, name, price_cents FROM products WHERE id IN (${marks})`, chunk);
    }),
  );
  return new Map(rows.flat().map((row) => [row.id, row]));
}
JS
cat >src/routes/cart.js <<'JS'
import { db } from "../db.js";
import { productsByIds } from "../catalog.js";

export async function cartTotal(cartId) {
  const items = await db.all("SELECT product_id, qty FROM cart_items WHERE cart_id = ?", [cartId]);
  const products = await productsByIds(items.map((item) => item.product_id));
  let total = 0;
  for (const item of items) {
    const product = products.get(item.product_id);
    if (!product) {
      continue;
    }
    total += product.price_cents * item.qty;
  }
  return total;
}
JS
git commit -q -am "perf: load a cart's products in batched queries

cartTotal ran one query per cart line."

mkdir -p .claude-lane
git diff main...HEAD >.claude-lane/pr.diff
