import { samePrincipal } from '../config/merge.mjs';
import { OutcomeError } from '../policy/outcomes.mjs';
import { ToolInputError } from '../policy/refusals.mjs';
import { ALL_TRANSIENT_ERRORS } from './target-profile.mjs';

const LOGIN_FAILED = 18456;
const LOGIN_FAILURE_WINDOW_MS = 60_000;
const THROTTLED = 40501;
const THROTTLED_FLOOR_MS = 10_000;
const JITTER = 0.2;

const TRANSIENT = new Set(ALL_TRANSIENT_ERRORS);
const DATABASE_REFUSALS = new Set([4060, 40613]);

/** A call the client cancelled; never reported as an outcome, only logged. */
export class CallCancelled extends Error {
  constructor() {
    super('the call was cancelled');
    this.name = 'AbortError';
    this.cancelled = true;
  }
}

/** One pool per environment and principal: two roles signing in as one login share it. */
export const poolKey = (environment, principal) => `${environment}\u0000${principal}`;

const roleKey = (environment, role) => `${environment}\u0000${role}`;

const retiredError = (environment) =>
  new ToolInputError(`${environment}: its connections were retired by a config change; retry the call`, { code: 'config-invalid', environment });

const hostKey = ({ server, port }) => `${server.toLowerCase()}:${port ?? ''}`;

/** The driver target fields a pooled connection was opened with, for one environment and role. */
function connectionIdentity(binding, role, settings) {
  const auth = role === 'write' ? binding.write?.auth : binding.auth;
  const { encrypt, trustServerCertificate, hostNameInCertificate, caFile } = settings.connection;
  return {
    server: binding.server.toLowerCase(),
    port: binding.port,
    database: JSON.stringify([binding.databases, binding.defaultDatabase ?? null]),
    role: auth,
    tls: JSON.stringify([encrypt, trustServerCertificate, hostNameInCertificate ?? null, caFile ?? null]),
  };
}

/**
 * Whether a key's pooled connections still match a new binding: which of its server, port,
 * databases, principal and TLS settings changed. A reload retires a key whose identity changed.
 */
export function compareConnectionIdentity(before, after, role, settingsBefore, settingsAfter) {
  const a = connectionIdentity(before, role, settingsBefore);
  const b = connectionIdentity(after, role, settingsAfter);
  const changed = ['server', 'port', 'database', 'role', 'tls'].filter((field) =>
    field === 'role' ? !(a.role && b.role && samePrincipal(a.role, b.role)) : a[field] !== b[field],
  );
  return { same: changed.length === 0, changed };
}

/**
 * The connections of every environment one process serves: a pool per (environment, principal)
 * with FIFO waiters, each holding the deadline its call started with; idle and lifetime
 * closes; per-pool, process, per-host and per-environment caps; one breaker per environment;
 * and a connect that retries a transient failure once, inside the budget, for reads only.
 *
 * @param {object} ports
 * @param {import('../ports/ports.mjs').Driver} ports.driver
 * @param {import('../ports/ports.mjs').Clock} ports.clock
 * @param {(fields: object) => void} [ports.log] One structured event per call; never values from outside plugin code.
 * @param {{ maxPools?: number, maxInFlightPerHost?: number }} [ports.limits] Process-wide caps, off when unset.
 * @param {(event: { environment: string, role: string, windowMs: number }) => boolean | Promise<boolean>} [ports.onLoginFailure]
 *   Called at most once per (environment, role) per window when the server refuses a sign-in; true retries the connect once.
 * @param {() => number} [ports.random] The jitter source, in [0, 1).
 */
export function createPoolRegistry({ driver, clock, log = () => {}, limits = {}, onLoginFailure, random = Math.random }) {
  const pools = new Map();
  const waiters = [];
  const inFlightByHost = new Map();
  const inFlightByEnvironment = new Map();
  const breakers = new Map();
  const loginFailures = new Map();
  const retiredRoles = new Set();
  /** Pools a retire with replace took out of the map; they count toward maxPools until their last connection closes. */
  const replaced = new Set();
  let closed = false;
  let nextEntry = 0;

  const heldPools = () => [...pools.values(), ...replaced].filter((pool) => pool.open > 0).length;

  function poolFor(key, binding, role, settings) {
    let pool = pools.get(key);
    if (pool === undefined) {
      pool = { key, environment: binding.environment, role, roles: new Set(), settings, host: hostKey(binding), open: 0, idle: [], retired: false, closing: 0 };
      pools.set(key, pool);
    }
    pool.roles.add(role);
    return pool;
  }

  function closeEntry(pool, entry, reason) {
    clock.clearTimeout(entry.idleTimer);
    const at = pool.idle.indexOf(entry);
    if (at >= 0) pool.idle.splice(at, 1);
    if (reason !== 'retired' && reason !== 'idle') log({ event: 'discard', environment: pool.environment, role: pool.role, reason });
    let closing;
    try {
      closing = Promise.resolve(entry.connection.close());
    } catch (error) {
      log({ event: 'close-failed', environment: pool.environment, role: pool.role, error });
      closing = Promise.resolve();
    }
    return closing
      .catch((error) => log({ event: 'close-failed', environment: pool.environment, role: pool.role, error }))
      .finally(() => {
        pool.open -= 1;
        pump();
      });
  }

  function expired(pool, entry) {
    return clock.monotonic() - entry.openedAt >= pool.settings.connection.maxLifetimeMs;
  }

  /** An idle connection opened to the same database, server, port and TLS settings as target, or undefined. */
  function takeIdle(pool, target) {
    for (const entry of [...pool.idle]) {
      if (entry.connection.broken()) closeEntry(pool, entry, 'broken');
      else if (expired(pool, entry)) closeEntry(pool, entry, 'lifetime');
    }
    const at = pool.idle.findIndex((entry) => entry.target === target);
    if (at < 0) return undefined;
    const [entry] = pool.idle.splice(at, 1);
    clock.clearTimeout(entry.idleTimer);
    return entry;
  }

  /** The environment's own limits.maxInFlight replaces the process-wide per-host cap for its calls. */
  function inFlightAllows(pool) {
    const own = pool.settings.limits.maxInFlight;
    if (own !== undefined) return (inFlightByEnvironment.get(pool.environment) ?? 0) < own;
    return limits.maxInFlightPerHost === undefined || (inFlightByHost.get(pool.host) ?? 0) < limits.maxInFlightPerHost;
  }

  function countInFlight(pool, delta) {
    inFlightByHost.set(pool.host, (inFlightByHost.get(pool.host) ?? 0) + delta);
    inFlightByEnvironment.set(pool.environment, (inFlightByEnvironment.get(pool.environment) ?? 0) + delta);
  }

  function freeAPool() {
    const idleOnly = [...pools.values()].find((pool) => pool.open > 0 && pool.idle.length === pool.open);
    if (idleOnly) for (const entry of [...idleOnly.idle]) closeEntry(idleOnly, entry, 'pool-cap');
  }

  /** A grant for the waiter, or undefined while it must wait; may start closes that free room. */
  function tryGrant(pool, target) {
    if (!inFlightAllows(pool)) return undefined;
    const entry = takeIdle(pool, target);
    if (entry) return { entry };
    const poolCapReached = limits.maxPools !== undefined && pool.open === 0 && heldPools() >= limits.maxPools;
    if (pool.open < pool.settings.connection.poolMax && !poolCapReached) {
      pool.open += 1;
      return { slot: true };
    }
    if (pool.open >= pool.settings.connection.poolMax && pool.idle.length > 0) closeEntry(pool, pool.idle[0], 'evicted');
    else if (poolCapReached) freeAPool();
    return undefined;
  }

  function admit(pool, grant) {
    countInFlight(pool, 1);
    return grant;
  }

  function pump() {
    for (const pool of replaced) if (pool.open === 0) replaced.delete(pool);
    const seen = new Set();
    for (const waiter of [...waiters]) {
      if (seen.has(waiter.pool)) continue;
      seen.add(waiter.pool);
      const grant = tryGrant(waiter.pool, waiter.target);
      if (grant) {
        waiters.splice(waiters.indexOf(waiter), 1);
        waiter.settle(() => waiter.resolve(admit(waiter.pool, grant)));
      }
    }
  }

  function wait(pool, target, deadline, signal, environment) {
    const queued = waiters.filter((waiter) => waiter.pool === pool).length;
    const { maxQueue } = pool.settings.limits;
    if (maxQueue !== undefined && queued >= maxQueue) {
      return Promise.reject(
        new OutcomeError(`${environment}: ${queued} calls already wait for a connection, the limits.maxQueue cap`, { code: 'busy', phase: 'queue', environment }),
      );
    }
    return new Promise((resolve, reject) => {
      const waiter = { pool, target, resolve, reject, done: false };
      const leave = () => {
        const at = waiters.indexOf(waiter);
        if (at >= 0) waiters.splice(at, 1);
      };
      waiter.settle = (action) => {
        if (waiter.done) return;
        waiter.done = true;
        clock.clearTimeout(waiter.timer);
        signal?.removeEventListener('abort', waiter.onAbort);
        action();
      };
      waiter.timer = clock.setTimeout(() => {
        leave();
        waiter.settle(() =>
          reject(
            new OutcomeError(`${environment}: every connection the environment allows stayed in use for the whole time budget`, {
              code: 'busy',
              phase: 'queue',
              environment,
            }),
          ),
        );
      }, Math.max(0, deadline - clock.monotonic()));
      waiter.onAbort = () => {
        leave();
        waiter.settle(() => reject(new CallCancelled()));
      };
      signal?.addEventListener('abort', waiter.onAbort, { once: true });
      waiters.push(waiter);
    });
  }

  function breakerFor(environment, settings) {
    let breaker = breakers.get(environment);
    if (breaker === undefined) {
      breaker = { failures: 0, open: false, openedAt: 0, breakMs: settings.breaker.breakMs, trial: false };
      breakers.set(environment, breaker);
    }
    return breaker;
  }

  /** Throws when the breaker is open; returns whether this call is the half-open trial. A breaker turned off holds no state. */
  function passBreaker(environment, settings) {
    if (settings.breaker.enabled === false) {
      breakers.delete(environment);
      return false;
    }
    const breaker = breakerFor(environment, settings);
    if (!breaker.open) return false;
    if (clock.monotonic() - breaker.openedAt >= breaker.breakMs && !breaker.trial) {
      breaker.trial = true;
      return true;
    }
    throw new OutcomeError(`${environment}: recent connects failed, so the breaker holds calls off until its break ends`, {
      code: 'unreachable',
      phase: 'breaker',
      environment,
    });
  }

  function recordConnect(environment, settings, trial, outcome) {
    if (settings.breaker.enabled === false) return;
    const breaker = breakerFor(environment, settings);
    if (trial) breaker.trial = false;
    if (outcome === 'success' || outcome === 'reachable') {
      if (breaker.open) log({ event: 'breaker-closed', environment });
      Object.assign(breaker, { failures: 0, open: false, breakMs: settings.breaker.breakMs });
      return;
    }
    if (trial) {
      breaker.breakMs = Math.min(breaker.breakMs * 2, settings.breaker.maxBreakMs);
      breaker.openedAt = clock.monotonic();
      log({ event: 'breaker-open', environment, breakMs: breaker.breakMs });
      return;
    }
    breaker.failures += 1;
    if (!breaker.open && breaker.failures >= settings.breaker.failureThreshold) {
      Object.assign(breaker, { open: true, openedAt: clock.monotonic() });
      log({ event: 'breaker-open', environment, breakMs: breaker.breakMs });
    }
  }

  const noop = () => {};

  /** Races work against the budget; on expiry runs onExpire and rejects with a timeout naming the phase. */
  function within(work, { deadline, phase, environment, signal, onExpire = noop }) {
    return new Promise((resolve, reject) => {
      let done = false;
      const finish = (action) => {
        if (done) return;
        done = true;
        clock.clearTimeout(timer);
        signal?.removeEventListener('abort', onAbort);
        action();
      };
      const timer = clock.setTimeout(() => {
        onExpire();
        finish(() => reject(new OutcomeError(`${environment}: the call ran out of its time budget in the ${phase} phase`, { code: 'timeout', phase, environment })));
      }, Math.max(0, deadline - clock.monotonic()));
      const onAbort = () => {
        onExpire();
        finish(() => reject(new CallCancelled()));
      };
      if (signal?.aborted) onAbort();
      else signal?.addEventListener('abort', onAbort, { once: true });
      Promise.resolve()
        .then(work)
        .then(
          (value) => finish(() => resolve(value)),
          (error) => finish(() => reject(error)),
        );
    });
  }

  function connectOutcome(error, environment) {
    if (error instanceof OutcomeError || error instanceof CallCancelled || error instanceof ToolInputError) return error;
    const message = `${environment}: ${error?.message ?? 'the connection failed'}`;
    switch (error?.kind) {
      case 'login':
        if (DATABASE_REFUSALS.has(error.number)) return new OutcomeError(message, { code: 'database-unavailable', phase: 'connect', environment, cause: error });
        if (TRANSIENT.has(error.number)) return new OutcomeError(message, { code: 'unreachable', phase: 'connect', environment, cause: error });
        return new OutcomeError(message, { code: 'auth-failed', phase: 'connect', environment, cause: error });
      case 'tls':
        return new OutcomeError(message, { code: 'tls', phase: 'connect', environment, cause: error });
      case 'timeout':
        return new OutcomeError(message, { code: 'timeout', phase: 'connect', environment, cause: error });
      case 'config':
        return new ToolInputError(message, { code: 'config-invalid', environment });
      default:
        return new OutcomeError(message, { code: 'unreachable', phase: 'connect', environment, cause: error });
    }
  }

  const transient = (error) => error?.transient === true || (error?.kind === 'login' && TRANSIENT.has(error.number));
  const countsForBreaker = (error) =>
    error instanceof OutcomeError && (error.code === 'unreachable' || (error.code === 'timeout' && error.phase === 'connect'));

  async function attempt(request, authentication, connectDeadline, signal) {
    const { binding, settings, database, appName } = request;
    const [server, instanceName] = binding.server.split('\\');
    const target = {
      server,
      ...(binding.port !== undefined ? { port: binding.port } : instanceName !== undefined ? { instanceName } : {}),
      database,
      appName,
      authentication,
      tls: {
        encrypt: settings.connection.encrypt,
        trustServerCertificate: settings.connection.trustServerCertificate === true,
        ...(settings.connection.hostNameInCertificate === undefined ? {} : { hostNameInCertificate: settings.connection.hostNameInCertificate }),
        ...(settings.connection.caFile === undefined ? {} : { caFile: settings.connection.caFile }),
      },
      connectTimeoutMs: Math.max(1, connectDeadline - clock.monotonic()),
    };
    const controller = new AbortController();
    let closing;
    const opening = Promise.resolve().then(() => driver.open(target, { signal: controller.signal }));
    try {
      return await within(() => opening, {
        deadline: connectDeadline,
        phase: 'connect',
        environment: binding.environment,
        signal,
        onExpire: () => controller.abort(),
      });
    } catch (error) {
      closing = error?.closed;
      if (closing === undefined) closing = opening.then((connection) => connection.close(), (failure) => failure?.closed);
      error.closing = closing;
      throw error;
    }
  }

  async function connect(pool, request) {
    const { binding, settings, role, deadline, signal, identity, auth } = request;
    const environment = binding.environment;
    const trial = passBreaker(environment, settings);
    const signIn = () =>
      within(
        () => identity.authFor(environment, auth, { role, signal, server: binding.server, port: binding.port }),
        { deadline, phase: 'secret', environment, signal },
      ).catch((error) => {
        if (trial) breakerFor(environment, settings).trial = false;
        if (error instanceof OutcomeError || error instanceof CallCancelled) throw error;
        throw new OutcomeError(error instanceof Error ? error.message : `${environment}: the identity provider failed`, {
          code: 'auth-failed',
          phase: 'secret',
          environment,
        });
      });
    let authentication = await signIn();

    let tries = 0;
    const mayRetry = () => role === 'read' && request.retried !== true && tries <= settings.retry.maxRetries;
    for (;;) {
      tries += 1;
      const connectDeadline = Math.min(deadline, clock.monotonic() + settings.connection.connectTimeoutMs);
      try {
        const connection = await attempt(request, authentication, connectDeadline, signal);
        recordConnect(environment, settings, trial, 'success');
        return connection;
      } catch (raw) {
        const error = connectOutcome(raw, environment);
        if (raw?.closing !== undefined && error !== raw) error.closing = raw.closing;
        if (error instanceof CallCancelled) {
          if (trial) breakerFor(environment, settings).trial = false;
          throw error;
        }
        const refused = request.refusalExpected === true && raw?.kind === 'login';
        if (!refused && raw?.kind === 'login' && raw.number === LOGIN_FAILED && (await loginHook(environment, role)) && mayRetry()) {
          authentication = await signIn();
          continue;
        }
        const left = deadline - clock.monotonic();
        if (!refused && transient(raw) && mayRetry()) {
          const floor = raw.number === THROTTLED ? Math.max(settings.retry.baseDelayMs, THROTTLED_FLOOR_MS) : settings.retry.baseDelayMs;
          const delay = Math.min(floor + floor * JITTER * random(), settings.retry.maxDelayMs);
          if (left - delay > 0) {
            log({ event: 'retry', environment, role, delayMs: Math.round(delay), number: raw.number });
            await raw.closing?.catch(() => {});
            let timer;
            try {
              await within(
                () => new Promise((resolve) => (timer = clock.setTimeout(resolve, delay))),
                { deadline, phase: 'connect', environment, signal },
              );
            } catch (stopped) {
              clock.clearTimeout(timer);
              if (trial) breakerFor(environment, settings).trial = false;
              throw stopped;
            }
            continue;
          }
        }
        if (refused || (raw?.kind === 'login' && DATABASE_REFUSALS.has(raw.number))) {
          if (trial) breakerFor(environment, settings).trial = false;
        } else {
          recordConnect(environment, settings, trial, countsForBreaker(error) ? 'failure' : 'reachable');
        }
        throw error;
      }
    }
  }

  async function loginHook(environment, role) {
    if (onLoginFailure === undefined) return false;
    const key = roleKey(environment, role);
    const last = loginFailures.get(key);
    if (last !== undefined && clock.monotonic() - last < LOGIN_FAILURE_WINDOW_MS) return false;
    loginFailures.set(key, clock.monotonic());
    try {
      return (await onLoginFailure({ environment, role, windowMs: LOGIN_FAILURE_WINDOW_MS })) === true;
    } catch (error) {
      log({ event: 'login-hook-failed', environment, role, error });
      return false;
    }
  }

  function lease(pool, entry) {
    let released = false;
    return {
      connection: entry.connection,
      database: entry.database,
      entry,
      fresh: entry.uses === 0,
      /** Returns the connection to its pool when reusable is true, else closes it; reason names why. */
      release({ reusable, reason = 'unclean' } = {}) {
        if (released) return Promise.resolve();
        released = true;
        entry.uses += 1;
        countInFlight(pool, -1);
        if (reusable && !closed && !pool.retired && !entry.connection.broken() && !expired(pool, entry)) {
          entry.idleTimer = clock.setTimeout(() => closeEntry(pool, entry, 'idle'), pool.settings.connection.idleTimeoutMs);
          entry.idleTimer?.unref?.();
          pool.idle.push(entry);
          pump();
          return Promise.resolve();
        }
        const why = pool.retired ? 'retired' : entry.connection.broken() ? 'broken' : expired(pool, entry) ? 'lifetime' : reason;
        return closeEntry(pool, entry, why);
      },
    };
  }

  return {
    /**
     * A connection to one database for one call, inside the call's budget.
     *
     * @param {object} request
     * @param {import('../config/registration.mjs').BoundEnvironment} request.binding
     * @param {'read' | 'write'} request.role
     * @param {ReturnType<typeof import('../config/defaults.mjs').effectiveSettings>} request.settings
     * @param {import('../ports/ports.mjs').IdentityProvider} request.identity
     * @param {object} request.auth
     * @param {string} request.database
     * @param {string} request.appName
     * @param {number} request.deadline The budget's end, on the clock's monotonic scale.
     * @param {AbortSignal} [request.signal]
     * @param {boolean} [request.refusalExpected] The login may lack access to this database, so a refused sign-in
     *   is an answer: it neither invalidates the principal's credential nor retries.
     */
    async checkout(request) {
      const { binding, role, settings, database, deadline, signal } = request;
      const environment = binding.environment;
      if (closed) throw new OutcomeError(`${environment}: the server is shutting down`, { code: 'unreachable', phase: 'queue', environment });
      if (signal?.aborted) throw new CallCancelled();
      if (retiredRoles.has(roleKey(environment, role))) throw retiredError(environment);
      const pool = poolFor(poolKey(environment, request.identity.principalKey(request.auth)), binding, role, settings);
      if (pool.retired) throw retiredError(environment);
      const { server, port, tls } = connectionIdentity(binding, role, settings);
      const target = JSON.stringify([database, server, port ?? null, tls]);
      const queuedAhead = waiters.some((waiter) => waiter.pool === pool);
      const grant = queuedAhead ? undefined : tryGrant(pool, target);
      const granted = grant ? admit(pool, grant) : await wait(pool, target, deadline, signal, environment);
      if (granted.entry) return lease(pool, granted.entry);
      try {
        const connection = await connect(pool, request);
        return lease(pool, { id: ++nextEntry, connection, database, target, openedAt: clock.monotonic(), uses: 0, idleTimer: undefined });
      } catch (error) {
        countInFlight(pool, -1);
        Promise.resolve(error?.closing)
          .catch(() => {})
          .finally(() => {
            pool.open -= 1;
            pump();
          });
        throw error;
      }
    },

    /**
     * Retires one environment and role: idle connections of its pools close now, in-use ones on
     * release, and waiters are refused. Without replace, new checkouts are refused too; with
     * replace (a changed connection identity), the next checkout opens a new pool under the same
     * key, and the replaced pool counts toward maxPools until its last connection closes. Resolves
     * once its idle connections closed.
     *
     * @param {string} environment
     * @param {'read' | 'write'} role
     * @param {{ replace?: boolean }} [options]
     */
    retire(environment, role, { replace = false } = {}) {
      if (!replace) retiredRoles.add(roleKey(environment, role));
      const retiring = [...pools.values()].filter((pool) => pool.environment === environment && pool.roles.has(role));
      for (const pool of retiring) {
        pool.retired = true;
        if (replace || [...pool.roles].some((other) => !retiredRoles.has(roleKey(environment, other)))) {
          pools.delete(pool.key);
          if (pool.open > 0) replaced.add(pool);
        }
      }
      for (const waiter of waiters.filter((candidate) => retiring.includes(candidate.pool))) {
        waiters.splice(waiters.indexOf(waiter), 1);
        waiter.settle(() => waiter.reject(retiredError(environment)));
      }
      return Promise.all(retiring.flatMap((pool) => [...pool.idle].map((entry) => closeEntry(pool, entry, 'retired')))).then(() => undefined);
    },

    /**
     * A reused connection's request was refused as a failed sign-in: the principal's idle
     * connections close, since they signed in with the same credential, and the login-failure
     * hook runs inside its window. Resolves true when the hook fetched the credential again.
     *
     * @param {{ environment: string, role: 'read' | 'write', auth: object, identity: import('../ports/ports.mjs').IdentityProvider }} request
     */
    async authFailed({ environment, role, auth, identity }) {
      const pool = pools.get(poolKey(environment, identity.principalKey(auth)));
      if (pool !== undefined) await Promise.all([...pool.idle].map((entry) => closeEntry(pool, entry, 'auth-failed')));
      return loginHook(environment, role);
    },

    /** Open connections, idle connections and waiters per key, and calls in flight per host and per environment. */
    stats() {
      return {
        pools: Object.fromEntries([...pools.values()].map((pool) => [pool.key, { open: pool.open, idle: pool.idle.length, waiters: waiters.filter((waiter) => waiter.pool === pool).length }])),
        heldPools: heldPools(),
        inFlightByHost: Object.fromEntries(inFlightByHost),
        inFlightByEnvironment: Object.fromEntries(inFlightByEnvironment),
      };
    },

    async close() {
      closed = true;
      for (const waiter of waiters.splice(0)) {
        waiter.settle(() => waiter.reject(new OutcomeError('the server is shutting down', { code: 'unreachable', phase: 'queue' })));
      }
      await Promise.all([...pools.values()].flatMap((pool) => [...pool.idle].map((entry) => closeEntry(pool, entry, 'retired'))));
    },
  };
}
