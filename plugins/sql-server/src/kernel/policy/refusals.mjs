/** Each refusal code a tool call can return, with the next step it suggests. */
export const REFUSALS = Object.freeze({
  'config-invalid':
    "fix the config file the message names; the fix's narrowing keys apply on the next call and its widening keys wait for the next server start, and a first valid config after an invalid start waits whole",
  'config-fingerprint-mismatch':
    "the config file changed since its fingerprint was read; take the current fingerprint from a result's configHeld or configInvalid note when it carries one, else from describe_environments, rebuild the change on the current file, and apply it again",
  'config-widening':
    'apply_config writes only changes that narrow the config in force; a person makes a widening change in the config file by hand and restarts the server (an /mcp reconnect), and when the widening named is a hand edit already in the file and waiting for that restart, restarting first lets the narrowing change apply',
  'environment-required': 'name one of the allowed environments in the environment argument; describe_environments lists them',
  'environment-not-allowed': 'use an environment from the allow-list; reaching another takes a registration a person makes',
  'project-not-allowed':
    "start the session from a project directory inside one of the environment's allowedProjectRoots; changing that list is a config change a person makes",
  'environment-closed':
    'a config change closed this environment, so it refuses every call until the next server start; an /mcp reconnect serves it from the config file again, and other environments are unaffected',
  'database-required': 'name the database in the database argument; describe_environments lists what the environment allows',
  'database-not-allowed': 'use a database the environment allows; describe_environments lists its names and patterns',
  'write-not-opted-in': 'run the write from a registration started with --write on an environment whose write block names a write login',
  'expected-rows-above-max': "split the write so each call expects no more rows than the environment's write.maxRows",
  'preview-token-required': "run preview_write with the same environment, database, sql and expectedRows, and pass the previewToken it returns; the environment's write.confirmAbove asks for one above it",
  'preview-token-mismatch': 'a preview token is good once, for the environment, database, sql and expectedRows it was issued for; run preview_write again for this write',
  'preview-token-expired': 'the preview token is past its lifetime; run preview_write again',
  'client-not-accepted': "the environment's acceptedClients does not list this client's name; use a listed client, or change acceptedClients",
  'audit-unavailable': 'set audit.dir to an existing directory outside the project that this user can write, or fix the cause the message names; nothing was sent',
  'statement-refused': 'rewrite the statement so the reject list accepts it',
  'statement-too-long': "shorten the statement to the environment's limits.maxStatementChars or less; describe_environments gives the cap in force",
  'scripts-not-opted-in': 'run scripts on an environment that sets scripts.mode approve, from a registration started with --write',
  'script-refused': 'rewrite the script so the rule the message names accepts it; nothing was sent',
  'script-token-unknown': 'run script_dry_run for this script and pass the token it returns',
  'script-token-reused': 'a script token is good once; run script_dry_run again',
  'script-token-expired': 'the script token is past its lifetime; run script_dry_run again',
  'script-token-mismatch': 'a script token is good only for the script, environment, database, server, login and config of its dry run; run script_dry_run again',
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
