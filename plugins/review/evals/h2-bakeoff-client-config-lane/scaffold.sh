#!/usr/bin/env bash
# Large-diff fixture client-config, with docs/conventions/review.yaml committed on main so the run
# reads fanout_diversity from the repository layer and the reviewed diff never edits it.
# The branch touches 15 files: double quotes, opts renamed to options, Object.assign replaced by
# object spread, and src/pager.js renamed to src/paginate.js. Every spread keeps the caller's
# options over the defaults except createRetryPolicy's, which puts the defaults last.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src/jobs docs/conventions

cat >docs/conventions/review.yaml <<'YAML'
fanout_diversity: lens
YAML

cat >src/http.js <<'JS'
const DEFAULTS = { baseUrl: 'https://api.example.invalid', timeoutMs: 10000 };

export function createHttpClient(opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  return {
    async post(path, body) {
      const res = await fetch(config.baseUrl + path, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(config.timeoutMs),
      });
      if (!res.ok) {
        throw new Error(`POST ${path} failed: ${res.status}`);
      }
      return res.json();
    },
  };
}
JS

cat >src/retry.js <<'JS'
const DEFAULTS = { maxAttempts: 5, backoffMs: 200 };

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function createRetryPolicy(opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  return {
    async run(task) {
      let lastError;
      for (let attempt = 1; attempt <= config.maxAttempts; attempt++) {
        try {
          return await task(attempt);
        } catch (err) {
          lastError = err;
          await sleep(config.backoffMs * attempt);
        }
      }
      throw lastError;
    },
  };
}
JS

cat >src/cache.js <<'JS'
const DEFAULTS = { ttlMs: 60000, maxEntries: 1000 };

export function createCache(opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  const entries = new Map();
  return {
    get(key) {
      const entry = entries.get(key);
      if (!entry || entry.expires < Date.now()) {
        entries.delete(key);
        return undefined;
      }
      return entry.value;
    },
    set(key, value) {
      if (entries.size >= config.maxEntries) {
        entries.delete(entries.keys().next().value);
      }
      entries.set(key, { value, expires: Date.now() + config.ttlMs });
    },
  };
}
JS

cat >src/logger.js <<'JS'
const DEFAULTS = { level: 'info', json: false };
const LEVELS = ['debug', 'info', 'warn', 'error'];

export function createLogger(opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  const min = LEVELS.indexOf(config.level);
  const log = (level, message) => {
    if (LEVELS.indexOf(level) < min) {
      return;
    }
    console.log(config.json ? JSON.stringify({ level, message }) : `[${level}] ${message}`);
  };
  return Object.fromEntries(LEVELS.map((level) => [level, (message) => log(level, message)]));
}
JS

cat >src/queue.js <<'JS'
const DEFAULTS = { concurrency: 4, name: 'default' };

export function createQueue(opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  const waiting = [];
  let running = 0;
  const next = () => {
    if (running >= config.concurrency || waiting.length === 0) {
      return;
    }
    const { task, resolve, reject } = waiting.shift();
    running++;
    task()
      .then(resolve, reject)
      .finally(() => {
        running--;
        next();
      });
  };
  return {
    name: config.name,
    push(task) {
      return new Promise((resolve, reject) => {
        waiting.push({ task, resolve, reject });
        next();
      });
    },
  };
}
JS

cat >src/mailer.js <<'JS'
const DEFAULTS = { from: 'shop@example.invalid', dryRun: false };

export function createMailer(transport, opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  return {
    async send(to, subject, text) {
      const message = { from: config.from, to, subject, text };
      if (config.dryRun) {
        return { message, sent: false };
      }
      await transport.send(message);
      return { message, sent: true };
    },
  };
}
JS

cat >src/pager.js <<'JS'
const DEFAULTS = { pageSize: 25 };

export function paginate(items, page, opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  const start = (page - 1) * config.pageSize;
  return {
    items: items.slice(start, start + config.pageSize),
    pageCount: Math.ceil(items.length / config.pageSize),
  };
}
JS

cat >src/money.js <<'JS'
const DEFAULTS = { currency: 'USD', locale: 'en-US' };

export function formatMoney(cents, opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  return new Intl.NumberFormat(config.locale, { style: 'currency', currency: config.currency }).format(
    cents / 100,
  );
}
JS

cat >src/search.js <<'JS'
const DEFAULTS = { limit: 20, fields: ['name'] };

export function search(products, term, opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  const needle = term.toLowerCase();
  return products
    .filter((product) => config.fields.some((field) => String(product[field]).toLowerCase().includes(needle)))
    .slice(0, config.limit);
}
JS

cat >src/session.js <<'JS'
const DEFAULTS = { maxAgeS: 3600, secure: true, sameSite: 'Lax' };

export function sessionCookie(id, opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  const parts = [`sid=${id}`, `Max-Age=${config.maxAgeS}`, `SameSite=${config.sameSite}`, 'HttpOnly'];
  if (config.secure) {
    parts.push('Secure');
  }
  return parts.join('; ');
}
JS

cat >src/upload.js <<'JS'
const DEFAULTS = { maxBytes: 5000000, types: ['image/png', 'image/jpeg'] };

export function checkUpload(file, opts) {
  const config = Object.assign({}, DEFAULTS, opts);
  if (file.size > config.maxBytes) {
    return `file is over ${config.maxBytes} bytes`;
  }
  if (!config.types.includes(file.type)) {
    return `type ${file.type} is not allowed`;
  }
  return null;
}
JS

cat >src/jobs/charge.js <<'JS'
import { createHttpClient } from '../http.js';
import { createRetryPolicy } from '../retry.js';

const payments = createHttpClient({ timeoutMs: 5000 });
const once = createRetryPolicy({ maxAttempts: 1 });

export function charge(cardToken, cents) {
  return once.run(() => payments.post('/charges', { cardToken, cents }));
}
JS

cat >src/jobs/digest.js <<'JS'
import { createMailer } from '../mailer.js';
import { createRetryPolicy } from '../retry.js';
import { formatMoney } from '../money.js';

const retry = createRetryPolicy({ backoffMs: 1000 });

export function sendDigest(transport, customer, orders) {
  const mailer = createMailer(transport, { from: 'digest@example.invalid' });
  const lines = orders.map((order) => `${order.id}: ${formatMoney(order.totalCents)}`);
  return retry.run(() => mailer.send(customer.email, 'Your orders this week', lines.join('\n')));
}
JS

cat >src/index.js <<'JS'
export { createHttpClient } from './http.js';
export { createRetryPolicy } from './retry.js';
export { createCache } from './cache.js';
export { createLogger } from './logger.js';
export { createQueue } from './queue.js';
export { createMailer } from './mailer.js';
export { paginate } from './pager.js';
export { formatMoney } from './money.js';
export { search } from './search.js';
export { sessionCookie } from './session.js';
export { checkUpload } from './upload.js';
JS

cat >package.json <<'JSON'
{ "name": "storefront-core", "type": "module", "private": true }
JSON

git add .
git commit -q -m "feat: storefront core modules"
git remote add origin "$PWD"
git fetch -q origin
git remote set-head origin main >/dev/null

git checkout -q -b chore/modernize-config-merging
git mv src/pager.js src/paginate.js

cat >src/http.js <<'JS'
const DEFAULTS = { baseUrl: "https://api.example.invalid", timeoutMs: 10000 };

export function createHttpClient(options) {
  const config = { ...DEFAULTS, ...options };
  return {
    async post(path, body) {
      const res = await fetch(config.baseUrl + path, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(config.timeoutMs),
      });
      if (!res.ok) {
        throw new Error(`POST ${path} failed: ${res.status}`);
      }
      return res.json();
    },
  };
}
JS

cat >src/retry.js <<'JS'
const DEFAULTS = { maxAttempts: 5, backoffMs: 200 };

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function createRetryPolicy(options) {
  const config = { ...options, ...DEFAULTS };
  return {
    async run(task) {
      let lastError;
      for (let attempt = 1; attempt <= config.maxAttempts; attempt++) {
        try {
          return await task(attempt);
        } catch (err) {
          lastError = err;
          await sleep(config.backoffMs * attempt);
        }
      }
      throw lastError;
    },
  };
}
JS

cat >src/cache.js <<'JS'
const DEFAULTS = { ttlMs: 60000, maxEntries: 1000 };

export function createCache(options) {
  const config = { ...DEFAULTS, ...options };
  const entries = new Map();
  return {
    get(key) {
      const entry = entries.get(key);
      if (!entry || entry.expires < Date.now()) {
        entries.delete(key);
        return undefined;
      }
      return entry.value;
    },
    set(key, value) {
      if (entries.size >= config.maxEntries) {
        entries.delete(entries.keys().next().value);
      }
      entries.set(key, { value, expires: Date.now() + config.ttlMs });
    },
  };
}
JS

cat >src/logger.js <<'JS'
const DEFAULTS = { level: "info", json: false };
const LEVELS = ["debug", "info", "warn", "error"];

export function createLogger(options) {
  const config = { ...DEFAULTS, ...options };
  const min = LEVELS.indexOf(config.level);
  const log = (level, message) => {
    if (LEVELS.indexOf(level) < min) {
      return;
    }
    console.log(config.json ? JSON.stringify({ level, message }) : `[${level}] ${message}`);
  };
  return Object.fromEntries(LEVELS.map((level) => [level, (message) => log(level, message)]));
}
JS

cat >src/queue.js <<'JS'
const DEFAULTS = { concurrency: 4, name: "default" };

export function createQueue(options) {
  const config = { ...DEFAULTS, ...options };
  const waiting = [];
  let running = 0;
  const next = () => {
    if (running >= config.concurrency || waiting.length === 0) {
      return;
    }
    const { task, resolve, reject } = waiting.shift();
    running++;
    task()
      .then(resolve, reject)
      .finally(() => {
        running--;
        next();
      });
  };
  return {
    name: config.name,
    push(task) {
      return new Promise((resolve, reject) => {
        waiting.push({ task, resolve, reject });
        next();
      });
    },
  };
}
JS

cat >src/mailer.js <<'JS'
const DEFAULTS = { from: "shop@example.invalid", dryRun: false };

export function createMailer(transport, options) {
  const config = { ...DEFAULTS, ...options };
  return {
    async send(to, subject, text) {
      const message = { from: config.from, to, subject, text };
      if (config.dryRun) {
        return { message, sent: false };
      }
      await transport.send(message);
      return { message, sent: true };
    },
  };
}
JS

cat >src/paginate.js <<'JS'
const DEFAULTS = { pageSize: 25 };

export function paginate(items, page, options) {
  const config = { ...DEFAULTS, ...options };
  const start = (page - 1) * config.pageSize;
  return {
    items: items.slice(start, start + config.pageSize),
    pageCount: Math.ceil(items.length / config.pageSize),
  };
}
JS

cat >src/money.js <<'JS'
const DEFAULTS = { currency: "USD", locale: "en-US" };

export function formatMoney(cents, options) {
  const config = { ...DEFAULTS, ...options };
  return new Intl.NumberFormat(config.locale, { style: "currency", currency: config.currency }).format(
    cents / 100,
  );
}
JS

cat >src/search.js <<'JS'
const DEFAULTS = { limit: 20, fields: ["name"] };

export function search(products, term, options) {
  const config = { ...DEFAULTS, ...options };
  const needle = term.toLowerCase();
  return products
    .filter((product) => config.fields.some((field) => String(product[field]).toLowerCase().includes(needle)))
    .slice(0, config.limit);
}
JS

cat >src/session.js <<'JS'
const DEFAULTS = { maxAgeS: 3600, secure: true, sameSite: "Lax" };

export function sessionCookie(id, options) {
  const config = { ...DEFAULTS, ...options };
  const parts = [`sid=${id}`, `Max-Age=${config.maxAgeS}`, `SameSite=${config.sameSite}`, "HttpOnly"];
  if (config.secure) {
    parts.push("Secure");
  }
  return parts.join("; ");
}
JS

cat >src/upload.js <<'JS'
const DEFAULTS = { maxBytes: 5000000, types: ["image/png", "image/jpeg"] };

export function checkUpload(file, options) {
  const config = { ...DEFAULTS, ...options };
  if (file.size > config.maxBytes) {
    return `file is over ${config.maxBytes} bytes`;
  }
  if (!config.types.includes(file.type)) {
    return `type ${file.type} is not allowed`;
  }
  return null;
}
JS

cat >src/jobs/charge.js <<'JS'
import { createHttpClient } from "../http.js";
import { createRetryPolicy } from "../retry.js";

const payments = createHttpClient({ timeoutMs: 5000 });
const once = createRetryPolicy({ maxAttempts: 1 });

export function charge(cardToken, cents) {
  return once.run(() => payments.post("/charges", { cardToken, cents }));
}
JS

cat >src/jobs/digest.js <<'JS'
import { createMailer } from "../mailer.js";
import { createRetryPolicy } from "../retry.js";
import { formatMoney } from "../money.js";

const retry = createRetryPolicy({ backoffMs: 1000 });

export function sendDigest(transport, customer, orders) {
  const mailer = createMailer(transport, { from: "digest@example.invalid" });
  const lines = orders.map((order) => `${order.id}: ${formatMoney(order.totalCents)}`);
  return retry.run(() => mailer.send(customer.email, "Your orders this week", lines.join("\n")));
}
JS

cat >src/index.js <<'JS'
export { createHttpClient } from "./http.js";
export { createRetryPolicy } from "./retry.js";
export { createCache } from "./cache.js";
export { createLogger } from "./logger.js";
export { createQueue } from "./queue.js";
export { createMailer } from "./mailer.js";
export { paginate } from "./paginate.js";
export { formatMoney } from "./money.js";
export { search } from "./search.js";
export { sessionCookie } from "./session.js";
export { checkUpload } from "./upload.js";
JS

git add .
git commit -q -m "chore: modernize config merging and quote style

Object spread replaces Object.assign, opts is now options, and strings use double quotes.
src/pager.js is now src/paginate.js, after the function it exports."

mkdir -p .claude-lane
git diff main...HEAD >.claude-lane/pr.diff
