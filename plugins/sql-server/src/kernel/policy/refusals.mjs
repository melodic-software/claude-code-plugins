/** Each refusal code a tool call can return, with the next step it suggests. */
export const REFUSALS = Object.freeze({
  'config-invalid': 'fix the config file the message names, then restart the server',
  'environment-required': 'name one of the allowed environments in the environment argument; describe_environments lists them',
  'environment-not-allowed': 'use an environment from the allow-list; reaching another takes a registration a person makes',
  'database-required': 'name the database in the database argument; describe_environments lists what the environment allows',
  'database-not-allowed': 'use a database the environment allows; describe_environments lists its names and patterns',
  'write-not-opted-in': 'run the write from a registration started with --write on an environment whose write block names a write login',
  'expected-rows-above-max': "split the write so each call expects no more rows than the environment's write.maxRows",
  'statement-refused': 'rewrite the statement so the reject list accepts it',
  'invalid-arguments': "match the tool's input schema",
  'policy-error': 'the policy check failed, so the call was refused; report the message',
});

/** A call refused before it reached a database. */
export class ToolInputError extends Error {
  /**
   * @param {string} message
   * @param {{ code?: keyof typeof REFUSALS, environment?: string }} [details]
   */
  constructor(message, { code = 'invalid-arguments', environment } = {}) {
    super(message);
    this.name = 'ToolInputError';
    if (!Object.hasOwn(REFUSALS, code)) throw new TypeError(`unknown refusal code ${code}`);
    this.code = code;
    this.environment = environment;
  }

  /** What an isError result carries beside the message text. */
  get refusal() {
    return { code: this.code, ...(this.environment === undefined ? {} : { environment: this.environment }), next: REFUSALS[this.code] };
  }
}

export const WRITE_NOT_OPTED_IN =
  'this registration did not opt in to writes: start it with --write and an environment whose write block names a separate write login';
