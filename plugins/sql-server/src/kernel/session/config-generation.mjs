import { effectiveSettings } from '../config/defaults.mjs';
import { ConfigError } from '../config/model.mjs';
import { bindAllowList, bindReload, reloadProblems } from '../config/registration.mjs';
import { classifyConfigDiff, planReload } from '../policy/config-diff.mjs';
import { anyFenceRefusal, resolveFences } from '../policy/project-fence.mjs';
import { ToolInputError } from '../policy/refusals.mjs';
import { configFingerprint, fileFingerprint } from './config-fingerprint.mjs';
import { compareConnectionIdentity } from './pool-registry.mjs';
import { formatEvent } from './session.mjs';

/** A read this close to the file's mtime is repeated on the next call: a second write in the same mtime tick leaves the markers equal (S77). */
const SAME_TICK_MS = 2_000;

const NO_ENVIRONMENTS = Object.freeze(new Map());
const NO_CLOSED = Object.freeze(new Map());
const ROLES = Object.freeze(['read', 'write']);

const firstProblem = (message) => {
  const [head, next] = message.split('\n');
  return next === undefined ? head : `${head} ${next}`;
};
const sameMarkers = (a, b) => a !== undefined && b !== undefined && a.mtimeMs === b.mtimeMs && a.ctimeMs === b.ctimeMs && a.size === b.size;
const authOf = (binding, role) => (role === 'write' ? binding.write?.auth : binding.auth);
const pointers = (changes) => changes.map(({ pointer }) => pointer);
const encoder = new TextEncoder();
const KEEP_TEXT_FLAGS = Object.freeze([
  ['keepText', (audit) => audit?.keepText],
  ['scripts.keepText', (audit) => audit?.scripts?.keepText],
]);

/**
 * @typedef {object} Generation
 * @property {number} number Counts each config applied, from 1 at start.
 * @property {object} config The parsed config in force.
 * @property {string} fingerprint The fileFingerprint of the bytes it was read from, or the configFingerprint of
 *   a config built from the narrowing keys of a change.
 * @property {import('../policy/tool-registry.mjs').ServerState} state
 */

/**
 * The config generations one server process runs on. Each call takes the generation in force
 * when it starts and finishes on it. Before each call the file's markers are compared; on a
 * change its bytes are read, and only bytes with a new fingerprint are parsed and validated.
 * A valid change is planned against the generation in force (planReload): its narrowing keys
 * apply on that call and its widening keys are held as pending until the next server start, each
 * named. An environment a change closes refuses every call until the next start, whatever later
 * changes say. A first valid config after an invalid start is widening. An invalid file keeps the
 * generation in force for reads and refuses writes. Each reload attempt writes one stderr line.
 *
 * @param {object} options
 * @param {import('../ports/ports.mjs').ConfigSource} options.source
 * @param {(bytes: Uint8Array, source: string) => object} options.parse Bytes to a parsed config; throws a ConfigError.
 * @param {{ environments: readonly string[], write: boolean }} options.launch The launch allow-list.
 * @param {(bound: ReadonlyMap<string, object>, context: { config: object }) => Map<string, object>} options.serve
 *   The executors for a set of bindings; reaches no database.
 * @param {(event: { environment: string, role: 'read' | 'write', auth: object, removed: boolean }) => void} options.retire
 *   An applied change removed an environment or role, or changed its connection identity: its pooled
 *   connections and remembered secrets must not serve another call.
 * @param {import('../ports/ports.mjs').Clock} options.clock
 * @param {import('../policy/project-fence.mjs').ResolveRoot} [options.resolveRoot] Resolves each allowedProjectRoots entry
 *   once per config in force; without it, every fenced environment refuses.
 * @param {(line: string) => void} [options.log]
 * @param {(state: { fingerprint?: string, pending: string[], narrowingHeld?: string[], closed?: string[], since: string } | undefined) => void} [options.publish]
 *   Hears the held keys and closed environments after each reload attempt, undefined when none is held or closed.
 */
export function createConfigGenerations({ source, parse, launch, serve, retire, clock, resolveRoot, log = () => {}, publish = () => {} }) {
  /** @type {Generation | undefined} */
  let inForce;
  let startFailure;
  /** @type {{ error: string, fingerprint?: string } | undefined} */
  let invalid;
  /** The widening keys and the narrowing keys held with them, from the file whose fingerprint is named. */
  /** @type {{ keys: string[], held: string[], reason?: string, fingerprint: string, since: string } | undefined} */
  let pending;
  /** The environments closed until the next start, each with its reason; a later reload never reopens one. */
  /** @type {Map<string, string>} */
  const closed = new Map();
  let closedSince;
  /** The markers and time of the last read, and the fingerprint of the last bytes judged. */
  let seen;
  let judged;
  let dirty = false;

  const closedList = () => [...closed].map(([environment, reason]) => ({ environment, reason }));
  const report = (outcome, fields) =>
    log(formatEvent({ event: 'config-reload', path: source.path, generation: inForce?.number ?? 0, outcome, ...fields, ...(closed.size === 0 ? {} : { closed: JSON.stringify([...closed.keys()]) }) }));
  const announce = () => {
    try {
      publish(
        pending === undefined && closed.size === 0
          ? undefined
          : {
              fingerprint: inForce?.fingerprint,
              pending: pending === undefined ? [] : [...pending.keys],
              ...(pending === undefined || pending.held.length === 0 ? {} : { narrowingHeld: [...pending.held] }),
              ...(closed.size === 0 ? {} : { closed: [...closed.keys()] }),
              since: pending?.since ?? closedSince,
            },
      );
    } catch (error) {
      log(formatEvent({ event: 'reload-state-not-written', error }));
    }
  };
  const statOrUndefined = () => {
    try {
      return source.stat();
    } catch {
      return undefined;
    }
  };

  function start() {
    const markers = statOrUndefined();
    let bytes;
    try {
      bytes = source.read();
      judged = fileFingerprint(bytes);
      const config = parse(bytes, `--config ${source.path}`);
      const bound = bindAllowList(config, launch.environments, { write: launch.write });
      inForce = { number: 1, config, fingerprint: judged, state: Object.freeze({ write: launch.write, environments: serve(bound, { config }), closed: NO_CLOSED, fences: resolveFences(config, resolveRoot) }) };
    } catch (error) {
      if (!(error instanceof ConfigError)) throw error;
      startFailure = `no environment is served: the config ${source.path} is not in force: ${firstProblem(error.message)}`;
      invalid = { error: firstProblem(error.message), ...(judged === undefined ? {} : { fingerprint: judged }) };
    }
    seen = { markers, readAt: clock.now() };
  }

  /** Retires each environment and role the change removed or whose connection identity it changed. */
  function retireChanged(previous, bound) {
    for (const [name, old] of previous) {
      const next = bound.get(name);
      for (const role of ROLES) {
        const auth = authOf(old.binding, role);
        if (auth === undefined) continue;
        if (next === undefined || authOf(next, role) === undefined) {
          retire({ environment: name, role, auth, removed: true });
        } else if (!compareConnectionIdentity(old.binding, next, role, effectiveSettings(old.binding), effectiveSettings(next)).same) {
          retire({ environment: name, role, auth, removed: false });
        }
      }
    }
  }

  /**
   * One audit line per audit text flag the change in force turned off for a served environment, so
   * a cut to what later lines keep is itself recorded; a line it cannot write is one stderr line.
   */
  function recordTextDropped(previous, served, configFingerprint) {
    let written = Promise.resolve();
    for (const [environment, { binding, audit }] of served) {
      const before = previous.get(environment)?.binding.audit;
      for (const [flag, read] of KEEP_TEXT_FLAGS) {
        if (!read(before) || read(binding.audit)) continue;
        const notRecorded = (reason, error) => log(formatEvent({ event: 'audit-text-dropped-not-recorded', environment, flag, reason, ...(error === undefined ? {} : { error }) }));
        if (audit?.textDropped === undefined) {
          notRecorded('no audit directory is set');
          continue;
        }
        written = written.then(() => audit.textDropped({ environment, flag, configFingerprint }).catch((error) => notRecorded('the audit sink cannot record', error)));
      }
    }
  }

  function judge(bytes, fingerprint) {
    let config;
    try {
      config = parse(bytes, `--config ${source.path}`);
      const problems = reloadProblems(config, launch.environments, { write: launch.write });
      if (problems.length > 0) throw new ConfigError(`the config breaks a rule across its keys:\n${problems.join('\n')}`);
    } catch (error) {
      invalid = { error: error instanceof ConfigError ? firstProblem(error.message) : 'the config could not be checked', fingerprint };
      report('invalid', { reason: invalid.error, ...(error instanceof ConfigError ? {} : { error }) });
      return;
    }
    invalid = undefined;
    const plan = planReload(inForce?.config, config, problemOf);
    const held = plan.widening.length + plan.held.length > 0;
    pending = held
      ? { keys: pointers(plan.widening), held: pointers(plan.held), ...(plan.reason === undefined ? {} : { reason: plan.reason }), fingerprint, since: new Date(clock.now()).toISOString() }
      : undefined;
    const named = {
      ...(plan.applied.length === 0 ? {} : { narrowing: JSON.stringify(pointers(plan.applied)) }),
      ...(held ? { widening: JSON.stringify(pending.keys) } : {}),
      ...(plan.held.length === 0 ? {} : { narrowingHeld: JSON.stringify(pending.held), reason: plan.reason }),
    };
    if (plan.applied.length === 0) {
      if (!held) inForce = { ...inForce, fingerprint };
      report(held ? 'held' : 'unchanged', named);
      announce();
      return;
    }
    for (const { environment, reason } of plan.closed) {
      if (launch.environments.includes(environment) && !closed.has(environment)) closed.set(environment, reason);
    }
    if (closed.size > 0) closedSince ??= new Date(clock.now()).toISOString();
    const previous = inForce.state.environments;
    const bound = bindReload(plan.config, launch.environments, {
      write: launch.write,
      previous: new Map([...previous].map(([name, served]) => [name, served.binding])),
      closed,
    });
    inForce = {
      number: inForce.number + 1,
      config: plan.config,
      fingerprint: held ? configFingerprint(plan.config) : fingerprint,
      state: Object.freeze({ write: launch.write, environments: serve(bound, { config: plan.config }), closed: new Map(closed), fences: resolveFences(plan.config, resolveRoot) }),
    };
    retireChanged(previous, bound);
    recordTextDropped(previous, inForce.state.environments, inForce.fingerprint);
    report(held ? 'partial' : 'applied', named);
    announce();
  }

  /** The first problem of a config built from a change's narrowing keys, under every check a file gets; undefined when none. */
  function problemOf(config) {
    try {
      parse(encoder.encode(JSON.stringify(config)), `--config ${source.path}`);
      return reloadProblems(config, launch.environments, { write: launch.write })[0];
    } catch (error) {
      if (!(error instanceof ConfigError)) return 'the config could not be checked';
      const [head, problem] = error.message.split('\n');
      return problem ?? head;
    }
  }

  /** Reads the file when its markers moved, a watcher marked it, or the last read fell inside its mtime tick. */
  function refresh() {
    const markers = statOrUndefined();
    const sameTick = markers !== undefined && seen?.readAt !== undefined && Math.abs(seen.readAt - markers.mtimeMs) < SAME_TICK_MS;
    if (!dirty && !sameTick && sameMarkers(markers, seen?.markers)) return;
    dirty = false;
    let bytes;
    try {
      bytes = source.read();
    } catch (error) {
      seen = undefined;
      const reason = error instanceof ConfigError ? error.message : `cannot read --config ${source.path}`;
      if (invalid?.error !== reason || invalid.fingerprint !== undefined) {
        invalid = { error: reason };
        judged = undefined;
        report('invalid', { reason });
      }
      return;
    }
    seen = { markers, readAt: clock.now() };
    const fingerprint = fileFingerprint(bytes);
    if (fingerprint === judged) return;
    judged = fingerprint;
    judge(bytes, fingerprint);
  }

  const notes = () => {
    const extras = {};
    const generation = inForce?.number ?? 0;
    if (pending !== undefined) extras.pendingWidening = [...pending.keys];
    if (pending !== undefined || closed.size > 0) {
      const next = [
        pending !== undefined &&
          (pending.held.length === 0
            ? 'the keys in widening widen access, so they wait for the next server start (an /mcp reconnect); every other key of the change is in force'
            : 'the keys in widening widen access, and the keys in narrowingHeld wait with them for the reason given, until the next server start (an /mcp reconnect); every other key of the change is in force'),
        closed.size > 0 && 'each environment in closed refuses every call until the next server start (an /mcp reconnect), for the reason given; a later change does not reopen it',
      ].filter(Boolean);
      extras.configHeld = {
        generation,
        widening: pending === undefined ? [] : [...pending.keys],
        ...(pending === undefined || pending.held.length === 0 ? {} : { narrowingHeld: [...pending.held], reason: pending.reason }),
        ...(closed.size === 0 ? {} : { closed: closedList() }),
        fingerprint: pending?.fingerprint ?? inForce?.fingerprint,
        since: pending?.since ?? closedSince,
        next: next.join('; '),
      };
    }
    if (invalid !== undefined) {
      extras.configInvalid = { path: source.path, error: invalid.error, generation, ...(invalid.fingerprint === undefined ? {} : { fingerprint: invalid.fingerprint }) };
    }
    return extras;
  };

  const handle = Object.freeze({
    /** The fingerprint of the file the generation in force was read from. */
    fingerprint: () => inForce?.fingerprint,
    /**
     * apply_config: writes configText over the config file when the file's fingerprint is
     * expectedFingerprint and the text is a valid config, then reloads it under the same plan as
     * any reload. Refused (config-widening) when any key of the change from the config in force
     * widens, and with no config in force, since a first valid config widens.
     * A widening change is refused even though a person approves the call: one approved prompt could
     * otherwise point an existing credential at another server at the next start. Refused
     * (project-not-allowed) while any environment of the config in force fences the session's project, or, with none in force, any environment of configText does. Returns
     * what applied and what is held by pointer and rule, never a value.
     *
     * @param {{ configText: string, expectedFingerprint: string, inside?: import('../policy/project-fence.mjs').ProjectInside }} change
     */
    apply({ configText, expectedFingerprint, inside }) {
      const fenced = inForce === undefined ? undefined : anyFenceRefusal(inForce.state.fences, inside);
      if (fenced !== undefined) throw fenced;
      const bytes = encoder.encode(configText);
      let config;
      try {
        config = parse(bytes, 'configText');
        const problems = reloadProblems(config, launch.environments, { write: launch.write });
        if (problems.length > 0) throw new ConfigError(`the config breaks a rule across its keys:\n${problems.join('\n')}`);
      } catch (error) {
        if (!(error instanceof ConfigError)) throw error;
        throw new ToolInputError(`configText is not a valid config, so nothing was written: ${firstProblem(error.message)}`);
      }
      const candidate = inForce === undefined ? anyFenceRefusal(resolveFences(config, resolveRoot), inside) : undefined;
      if (candidate !== undefined) throw candidate;
      const { widening } = classifyConfigDiff(inForce?.config, config);
      if (widening.length > 0) {
        const named = widening.map(({ pointer, rule }) => `${pointer === '' ? '(whole config)' : pointer} (${rule})`).join(', ');
        throw new ToolInputError(`configText widens ${named}, so nothing was written; a person makes a widening change in the config file by hand and restarts the server`, { code: 'config-widening' });
      }
      let current;
      try {
        current = fileFingerprint(source.read());
      } catch (error) {
        if (!(error instanceof ConfigError)) throw error;
        throw new ToolInputError(`the config file cannot be read, so nothing was written: ${firstProblem(error.message)}`, { code: 'config-invalid' });
      }
      if (current !== expectedFingerprint) {
        throw new ToolInputError(`the config file's fingerprint is not expectedFingerprint, so nothing was written`, { code: 'config-fingerprint-mismatch' });
      }
      const plan = planReload(inForce?.config, config, problemOf);
      source.replace(bytes);
      dirty = true;
      refresh();
      return {
        written: true,
        fingerprint: fileFingerprint(bytes),
        generation: inForce?.number ?? 0,
        narrowing: plan.applied,
        widening: plan.widening,
        ...(plan.held.length === 0 ? {} : { narrowingHeld: plan.held, reason: plan.reason }),
        ...(closed.size === 0 ? {} : { closed: closedList() }),
        pendingWidening: pending === undefined ? [] : [...pending.keys],
      };
    },
  });

  /** The state in force without a freshness check. */
  function peek() {
    if (inForce === undefined) return Object.freeze({ failure: startFailure, environments: NO_ENVIRONMENTS, config: handle });
    const { state } = inForce;
    if (invalid === undefined) return Object.freeze({ ...state, config: handle });
    return Object.freeze({ ...state, config: handle, invalid: `the config ${source.path} is not valid, so writes are refused until it is fixed: ${invalid.error}` });
  }

  start();
  const stopWatching = source.watch(() => {
    dirty = true;
  });

  return Object.freeze({
    /** The state a call runs on, after a freshness check of the file. */
    current() {
      refresh();
      return peek();
    },
    peek,
    /** The notes every result carries while a widening is held or the file is invalid; empty otherwise. */
    notes,
    /** The generation number in force, 0 before any valid config. */
    generation: () => inForce?.number ?? 0,
    close: () => stopWatching(),
  });
}
