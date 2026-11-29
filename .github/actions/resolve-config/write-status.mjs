export const FIELD_API = { "X-GitHub-Api-Version": "2026-03-10" };

export const RESTART_GAP_MS = 3000;

const NAME_REFUSED = new Set([400, 422]);
const AGENT_READY = "agent-ready";
const titleCased = (name) => name.charAt(0).toUpperCase() + name.slice(1);

export async function postOptionNames(post, values, titled, log = console.log) {
  const send = async (batch) => {
    try {
      return { rows: await post(batch) };
    } catch (error) {
      if (!NAME_REFUSED.has(error?.status)) {
        throw error;
      }
      return { error };
    }
  };
  const title = (value) => (titled.has(value.field_id) ? { ...value, value: titleCased(value.value) } : value);
  let { rows, error } = await send(values);
  if (error) {
    log(`GitHub refused the lowercase field names (${error.status} ${error.detail}); sending them Title-cased`);
    ({ rows, error } = await send(values.map(title)));
  }
  if (!error) {
    return rows;
  }
  log(`GitHub refused the Title-cased field names too (${error.status} ${error.detail}); sending each field on its own`);
  const answered = [];
  for (const value of values) {
    let write = await send([value]);
    if (write.error) {
      write = await send([title(value)]);
    }
    if (write.error) {
      throw write.error;
    }
    answered.push(...(Array.isArray(write.rows) ? write.rows : []));
  }
  return answered;
}

export class StatusWriteError extends Error {
  constructor(message, options) {
    super(message, options);
    this.name = "StatusWriteError";
  }
}

export async function writeState({ github, repository, number, state, config, current }) {
  const fail = (why, cause) => {
    throw new StatusWriteError(`#${number}'s Work status field was not set to \`${state}\`: ${why}`, cause === undefined ? undefined : { cause });
  };
  if (!config) {
    fail("models.issue-status is not set");
  }
  let option;
  try {
    const { statusOption } = await import("./issue-status.mjs");
    option = statusOption(state, config);
  } catch (error) {
    fail(error?.message ?? error, error);
  }
  if (current !== undefined && current !== null && Number(current) === option) {
    return { outcome: "unchanged", state, option };
  }
  const fieldId = config["field-id"];
  let written;
  try {
    written = await github(
      "POST",
      `/repos/${repository}/issues/${number}/issue-field-values`,
      { issue_field_values: [{ field_id: fieldId, value: state }] },
      FIELD_API,
      { resendOnce: true },
    );
  } catch (error) {
    fail(error?.message ?? error, error);
  }
  const row = (Array.isArray(written) ? written : []).find((value) => value?.issue_field_id === fieldId);
  if (row?.single_select_option?.id !== option) {
    fail(`GitHub kept option ${row?.single_select_option?.id ?? "none"}, not ${option}; models.issue-status has drifted from the field`);
  }
  return { outcome: "written", state, option };
}

export async function statusWriter({ env, github, repository, sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)) }) {
  let config;
  let trustedActors;
  let failure;
  try {
    const { issueStatusFromBase } = await import("./resolve-config.mjs");
    config = issueStatusFromBase(env);
  } catch (error) {
    failure = new StatusWriteError(`models.issue-status could not be read: ${error?.message ?? error}`, { cause: error });
  }
  const wrote = new Map();
  const readField = async (number) => {
    try {
      const { fieldStatusSetter, HOLD_STATES, loadTrustedActors } = await import("./read-status.mjs");
      trustedActors ??= loadTrustedActors(env);
      const { state, setter } = await fieldStatusSetter({ github, repository, number, config, trustedActors });
      const person = (trustedActors?.actors ?? []).some((actor) => actor?.kind === "human" && actor?.id === setter);
      return { state, personHold: person && HOLD_STATES.includes(state) };
    } catch (error) {
      throw new StatusWriteError(`#${number}'s Work status field could not be read: ${error?.message ?? error}`, { cause: error });
    }
  };
  const set = async (number, state, { fields, keepHold, releases, from } = {}) => {
    if (failure) {
      throw failure;
    }
    const guarded = keepHold || (state === AGENT_READY && config);
    const fresh = guarded || Array.isArray(from);
    if (fresh) {
      const now = await readField(number);
      if (guarded && now.personHold && now.state !== releases) {
        return { outcome: "held", state: now.state };
      }
      if (now.state === state) {
        return { outcome: "unchanged", state };
      }
      if (Array.isArray(from) && !from.includes(now.state ?? null)) {
        return { outcome: "moved", state: now.state };
      }
    }
    const current = fresh ? null : (wrote.get(number) ?? fields?.[String(config?.["field-id"])]?.option);
    const result = await writeState({ github, repository, number, state, config, current });
    wrote.set(number, result.option);
    return result;
  };
  const leaveAgentReady = async (number, state, { orUnset = false } = {}) => {
    if (failure) {
      throw failure;
    }
    const { state: held } = await readField(number);
    const leave = held === "agent-ready" || (orUnset && (held === null || held === undefined));
    return leave ? set(number, state) : { outcome: "unchanged", state: held };
  };
  const restart = async (number, { from } = {}) => {
    if (failure) {
      throw failure;
    }
    const now = await readField(number);
    if (now.personHold) {
      return { outcome: "held", state: now.state };
    }
    if (Array.isArray(from) && !from.includes(now.state ?? null)) {
      return { outcome: "moved", state: now.state };
    }
    try {
      await github("DELETE", `/repos/${repository}/issues/${number}/issue-field-values/${config["field-id"]}`, undefined, FIELD_API);
      await sleep(RESTART_GAP_MS);
    } catch (error) {
      if (!/\bstatus 404\b/.test(String(error?.message ?? error))) {
        throw new StatusWriteError(`#${number}'s Work status field was not cleared for a restart: ${error?.message ?? error}`, { cause: error });
      }
    }
    wrote.delete(number);
    const result = await writeState({ github, repository, number, state: "agent-ready", config, current: null });
    wrote.set(number, result.option);
    return result;
  };
  return { set, leaveAgentReady, restart };
}
