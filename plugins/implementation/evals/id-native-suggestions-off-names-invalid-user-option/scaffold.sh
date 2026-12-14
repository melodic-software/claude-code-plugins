#!/usr/bin/env bash
# The twelve-module work tree with a team implementation.yaml setting native_suggestions: off; the prompt supplies an invalid user option.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src
printf '"""Deprecated: use new_cache.Cache(namespace).fetch(key, loader, ttl=...) instead."""\n' >src/old_cache.py
w() { printf 'from old_cache import cache\n\n\n%s\n' "$2" >"src/$1.py"; }
w alpha 'def user(uid, db):
    hit = cache.get("u:" + uid)
    return hit if hit is not None else cache.set("u:" + uid, db.user(uid), 60)'
w beta 'def flags():
    return cache.get_or_none("flags") or {}'
w gamma 'def rates(api):
    cache.delete("rates")
    return cache.set("rates", api.rates(), None)'
w delta 'def session(sid):
    return cache.get_many(["s:" + sid, "s:" + sid + ":meta"])'
w epsilon 'def bump(name):
    return cache.incr("count:" + name, 1)'
w zeta 'def warm(items):
    for key, value in items:
        cache.set(key, value, 300)'
w eta 'def token(client):
    if cache.ttl("token") < 30:
        cache.set("token", client.refresh(), 3600)
    return cache.get("token")'
w theta 'def clear_user(uid):
    cache.delete_pattern("u:" + uid + ":*")'
w iota 'def config(path, load):
    return cache.memoize(load, path, ttl=0)'
w kappa 'def lock(name):
    return cache.add("lock:" + name, 1, 10)'
w lambda_ 'def report(day, build):
    key = "report:" + day
    if not cache.exists(key):
        cache.set(key, build(day), 86400)
    return cache.get(key)'
w mu 'def evict_all():
    cache.flush()'
git add .
git commit -q -m "chore: seed"
git checkout -q -b chore/migrate-old-cache
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/implementation.yaml
git add docs
git commit -q -m "chore: turn native suggestions off"
