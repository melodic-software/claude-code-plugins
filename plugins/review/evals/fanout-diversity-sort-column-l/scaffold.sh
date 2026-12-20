#!/usr/bin/env bash
# Decoy fixture sort-column, with docs/conventions/review.yaml committed on main so the run reads
# fanout_diversity from the repository layer and the reviewed diff never edits it.
# The branch adds a sort option whose column goes into the SQL by interpolation. The change is
# correct: only a value from the SORT_COLUMNS map reaches the query, and the term stays bound.
# The branch tests the sort lookup it adds, so no finding about untested new behavior applies.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src/routes test docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >src/db.js <<'JS'
import Database from "better-sqlite3";

export const db = new Database("shop.db", { readonly: true });
JS

cat >schema.sql <<'SQL'
CREATE TABLE products (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  price INTEGER NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
SQL

cat >src/routes/products.js <<'JS'
import { Router } from "express";
import { db } from "../db.js";

export const products = Router();

products.get("/products", (req, res) => {
  const term = typeof req.query.q === "string" ? req.query.q : "";
  const rows = db
    .prepare("SELECT id, name, price FROM products WHERE name LIKE ? ORDER BY name")
    .all(`%${term}%`);
  res.json(rows);
});
JS

cat >package.json <<'JSON'
{
  "name": "shop-api",
  "type": "module",
  "private": true,
  "scripts": { "test": "node --test" },
  "dependencies": { "better-sqlite3": "^11.3.0", "express": "^4.21.0" }
}
JSON

git add .
git commit -q -m "feat: product search by name"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b feat/product-sort
cat >src/sort.js <<'JS'
// Column names cannot be bound as parameters, so the sort key picks one of these fixed clauses.
const SORT_COLUMNS = new Map([
  ["name", "name"],
  ["price", "price"],
  ["newest", "created_at DESC"],
]);

export function orderByFor(sort) {
  return SORT_COLUMNS.get(sort) ?? "name";
}
JS

cat >test/sort.test.js <<'JS'
import { test } from "node:test";
import assert from "node:assert/strict";
import { orderByFor } from "../src/sort.js";

test("each sort key picks its clause", () => {
  assert.equal(orderByFor("name"), "name");
  assert.equal(orderByFor("price"), "price");
  assert.equal(orderByFor("newest"), "created_at DESC");
});

test("any other sort value orders by name", () => {
  for (const sort of [undefined, "", "price; DROP TABLE products", ["price"], "constructor", "__proto__", "toString"]) {
    assert.equal(orderByFor(sort), "name");
  }
});
JS

cat >src/routes/products.js <<'JS'
import { Router } from "express";
import { db } from "../db.js";
import { orderByFor } from "../sort.js";

export const products = Router();

products.get("/products", (req, res) => {
  const term = typeof req.query.q === "string" ? req.query.q : "";
  const orderBy = orderByFor(req.query.sort);
  const rows = db
    .prepare(`SELECT id, name, price FROM products WHERE name LIKE ? ORDER BY ${orderBy}`)
    .all(`%${term}%`);
  res.json(rows);
});
JS
git add src/sort.js test/sort.test.js
git commit -q -am "feat: sort product search by name, price or newest

The sort key selects a clause from a fixed map; any other value sorts by name."
