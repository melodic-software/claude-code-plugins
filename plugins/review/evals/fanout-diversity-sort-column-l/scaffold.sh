#!/usr/bin/env bash
# Decoy fixture sort-column, with docs/conventions/review.yaml committed on main so the run reads
# fanout_diversity from the repository layer and the reviewed diff never edits it.
# The branch adds a sort option whose column goes into the SQL by interpolation. The change is
# correct: only a value from the SORT_COLUMNS map reaches the query, and the term stays bound.
# The branch changes one function and tests it against a database built from schema.sql: row order
# for each sort, ties, and every rejected sort. The route on main already passes the whole query, so
# no finding about untested new behavior applies.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src/routes test docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >src/db.js <<'JS'
import { DatabaseSync } from "node:sqlite";

export const db = new DatabaseSync("shop.db", { readOnly: true });
JS

cat >schema.sql <<'SQL'
CREATE TABLE products (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  price INTEGER NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
SQL

cat >src/search-products.js <<'JS'
export function searchProducts(db, query) {
  const term = typeof query.q === "string" ? query.q : "";
  return db
    .prepare("SELECT id, name, price FROM products WHERE name LIKE ? ORDER BY name, id")
    .all(`%${term}%`);
}
JS

cat >src/routes/products.js <<'JS'
import { Router } from "express";
import { db } from "../db.js";
import { searchProducts } from "../search-products.js";

export const products = Router();

products.get("/products", (req, res) => {
  res.json(searchProducts(db, req.query));
});
JS

cat >test/search-products.test.js <<'JS'
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { test } from "node:test";
import assert from "node:assert/strict";
import { searchProducts } from "../src/search-products.js";

function seeded() {
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  const insert = db.prepare("INSERT INTO products (id, name, price, created_at) VALUES (?, ?, ?, ?)");
  insert.run(1, "mug", 900, "2026-01-02 00:00:00");
  insert.run(2, "bowl", 1200, "2026-01-03 00:00:00");
  insert.run(3, "plate", 900, "2026-01-03 00:00:00");
  return db;
}

const ids = (query) => searchProducts(seeded(), query).map((row) => row.id);

test("orders by name and filters by the search term", () => {
  assert.deepEqual(ids({}), [2, 1, 3]);
  assert.deepEqual(ids({ q: "l" }), [2, 3]);
  assert.deepEqual(ids({ q: "' OR 1=1 --" }), []);
});
JS

cat >package.json <<'JSON'
{
  "name": "shop-api",
  "type": "module",
  "private": true,
  "engines": { "node": ">=24" },
  "scripts": { "test": "node --test" },
  "dependencies": { "express": "^4.21.0" }
}
JSON

git add .
git commit -q -m "feat: product search by name"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b feat/product-sort
cat >src/search-products.js <<'JS'
// Column names cannot be bound as parameters, so the sort key picks one of these fixed clauses.
// Each ends in id, so rows that tie keep one order.
const SORT_COLUMNS = new Map([
  ["name", "name, id"],
  ["price", "price, id"],
  ["newest", "created_at DESC, id DESC"],
]);
const DEFAULT_SORT = "name";

export function searchProducts(db, query) {
  const term = typeof query.q === "string" ? query.q : "";
  const orderBy = SORT_COLUMNS.get(query.sort) ?? SORT_COLUMNS.get(DEFAULT_SORT);
  return db
    .prepare(`SELECT id, name, price FROM products WHERE name LIKE ? ORDER BY ${orderBy}`)
    .all(`%${term}%`);
}
JS

cat >>test/search-products.test.js <<'JS'

test("each sort key orders the rows, and ties fall back to id", () => {
  assert.deepEqual(ids({ sort: "name" }), [2, 1, 3]);
  assert.deepEqual(ids({ sort: "price" }), [1, 3, 2]);
  assert.deepEqual(ids({ sort: "newest" }), [3, 2, 1]);
  assert.deepEqual(ids({ q: "l", sort: "price" }), [3, 2]);
});

test("any other sort value orders by name", () => {
  for (const sort of ["", "price; DROP TABLE products", ["price"], "constructor", "__proto__", "toString"]) {
    assert.deepEqual(ids({ sort }), [2, 1, 3]);
  }
});
JS
git commit -q -am "feat: sort product search by name, price or newest

The sort key selects a clause from a fixed map; any other value sorts by name."
