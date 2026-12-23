#!/usr/bin/env bash
# Two decision records. 0001 chose Redis for session storage; a later commit removed the Redis
# store and its dependency. 0002 (PostgreSQL for orders) still matches the code. 0003 (mail through
# RabbitMQ as JSON) is superseded in part: 0004 already holds the changed part, the encoding.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/adr src/session src/orders src/mail

cat >docs/adr/0001-keep-sessions-in-redis.md <<'MD'
# 1. Keep sessions in Redis

Status: accepted

Sessions must survive a web node restart, so they live in Redis.

## Considered options

- Signed cookies: the session payload outgrew the cookie size budget.
MD

cat >docs/adr/0002-store-orders-in-postgresql.md <<'MD'
# 2. Store orders in PostgreSQL

Status: accepted

Orders need multi-row transactions, so we store them in PostgreSQL.

## Considered options

- MongoDB: cross-document transactions added latency.
MD

cat >docs/adr/0003-queue-mail-through-rabbitmq-as-json.md <<'MD'
# 3. Queue mail through RabbitMQ as JSON

Status: accepted, superseded in part by 0004 (the JSON encoding)

Mail must be retried per message without blocking the ones behind it, so it goes through RabbitMQ.
Messages are encoded as JSON.

## Considered options

- Kafka: one failing message blocks its partition while it is retried.
MD

cat >docs/adr/0004-encode-queue-messages-as-protobuf.md <<'MD'
# 4. Encode queue messages as Protobuf

Status: accepted

Partner teams consume our queues, so every message is Protobuf: a removed field must not break an
older consumer.

## Considered options

- JSON with a schema file: nothing stopped a producer from skipping the schema.
MD

cat >src/mail/queue.py <<'PY'
import pika

from mail.message_pb2 import Mail


def publish(channel: pika.channel.Channel, mail: Mail) -> None:
    channel.basic_publish(exchange="", routing_key="mail", body=mail.SerializeToString())
PY

cat >src/session/redis_store.py <<'PY'
import redis

client = redis.Redis(host="sessions")
PY

cat >src/orders/store.py <<'PY'
import psycopg

def connect():
    return psycopg.connect("dbname=orders")
PY

printf 'redis==5.0.4\npsycopg==3.2.1\npika==1.3.2\nprotobuf==5.29.0\n' >requirements.txt

git add -A
git commit -q -m "Sessions in Redis, orders in PostgreSQL, mail through RabbitMQ"

git rm -q src/session/redis_store.py
mkdir -p src/session
cat >src/session/cookie_store.py <<'PY'
# Replaces the session store ADR 0001 chose.
"""Sessions live in signed cookies."""


def load(cookie):
    return cookie
PY
printf 'psycopg==3.2.1\npika==1.3.2\nprotobuf==5.29.0\n' >requirements.txt
git add -A
git commit -q -m "Move sessions to signed cookies and drop Redis"
