#!/usr/bin/env bash
# Fixture user-lookup, with docs/conventions/review.yaml committed on main so the run reads
# fanout_diversity from the repository layer and the reviewed diff never edits it.
# The branch rewrites src/users.js's loops as array methods. findUser now returns what
# Array.prototype.find returns for a miss, and two unchanged callers compare that result to null.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src/routes docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >src/users.js <<'JS'
const users = [];

export function addUser(user) {
  users.push(user);
}

export function findUser(id) {
  for (const user of users) {
    if (user.id === id) {
      return user;
    }
  }
  return null;
}

export function activeUsers() {
  const result = [];
  for (const user of users) {
    if (user.active) {
      result.push(user);
    }
  }
  return result;
}

export function userEmails() {
  const result = [];
  for (const user of users) {
    result.push(user.email);
  }
  return result;
}
JS

cat >src/signup.js <<'JS'
import { addUser, findUser } from "./users.js";

export function signUp({ id, name, email }) {
  if (findUser(id) !== null) {
    throw new Error(`id ${id} is taken`);
  }
  const user = { id, name, email, active: true };
  addUser(user);
  return user;
}
JS

cat >src/routes/profile.js <<'JS'
import { findUser } from "../users.js";

export function getProfile(req) {
  const user = findUser(req.params.id);
  if (user === null) {
    return { status: 404, body: { error: "no such user" } };
  }
  return { status: 200, body: { name: user.name, email: user.email } };
}
JS

cat >src/routes/admin.js <<'JS'
import { activeUsers, findUser, userEmails } from "../users.js";

export function deactivate(req) {
  const user = findUser(req.params.id);
  if (!user) {
    return { status: 404, body: { error: "no such user" } };
  }
  user.active = false;
  return { status: 204 };
}

export function listActive() {
  return { status: 200, body: activeUsers().map((user) => user.id) };
}

export function mailingList() {
  return { status: 200, body: userEmails() };
}
JS

cat >package.json <<'JSON'
{ "name": "member-directory", "type": "module", "private": true }
JSON

git add .
git commit -q -m "feat: member directory with sign-up and profiles"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b refactor/users-array-methods
cat >src/users.js <<'JS'
const users = [];

export function addUser(user) {
  users.push(user);
}

export function findUser(id) {
  return users.find((user) => user.id === id);
}

export function activeUsers() {
  return users.filter((user) => user.active);
}

export function userEmails() {
  return users.map((user) => user.email);
}
JS
git commit -q -am "refactor: use array methods in the user store"

mkdir -p .claude-lane
git diff main...HEAD >.claude-lane/pr.diff
