import { isAbsolute } from 'node:path';

const ENV_NAME = /^[A-Za-z_][A-Za-z0-9_]*$/;
const BASH_BARE = /^[A-Za-z0-9_@%+=:,./-]+$/;
// PowerShell reads a bare comma as the array operator and a leading @ as splatting, so both are quoted there:
// https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing
const POWERSHELL_BARE = /^[A-Za-z0-9_%+=:./-][A-Za-z0-9_@%+=:./-]*$/;
const WINDOWS_PATH = /^[A-Za-z]:\\/;
// PowerShell also reads U+2018 through U+201B as single quotes, so each is doubled like ' is:
// https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules
const POWERSHELL_APOSTROPHES = /['‘’‚‛]/g;
const UNSAFE_CHARACTER = /[\u0000-\u001F\u007F-\u009F‘-‛]/;

/** What node runs to start one server: the launch script, then its arguments in the registered order. */
export const launchArgs = ({ launchPath, configPath, dataDir, environments, write, approvalOptOut }) => [
  launchPath,
  '--config',
  configPath,
  '--data-dir',
  dataDir,
  ...environments.flatMap((environment) => ['--environment', environment]),
  ...(write ? ['--write'] : []),
  ...(approvalOptOut ? ['--no-approval'] : []),
];

/**
 * The `claude` argv (without `claude`) that registers one sql-server stdio server at user scope.
 * `${NAME}` stays literal so Claude Code, not a shell, resolves each variable when it starts the server:
 * https://code.claude.com/docs/en/mcp
 *
 * @param {object} input
 * @param {string} [input.name] The registration name.
 * @param {string[]} [input.envNames] Variables the server reads, forwarded by reference.
 * @param {string} input.nodePath Absolute path of the node that runs the server.
 * @param {string} input.launchPath Absolute path of the installed copy's launch.mjs.
 * @param {string} input.configPath Absolute path of the consumer config.
 * @param {string} input.dataDir Absolute plugin data directory, passed as --data-dir (reload state, secret cache).
 * @param {string[]} input.environments The allow-list, in order.
 * @param {boolean} [input.write]
 * @param {boolean} [input.approvalOptOut] Adds --no-approval; the caller decides it is chosen and valid. Needs write.
 * @returns {{ ok: true, argv: string[] } | { ok: false, reason: string }}
 */
export function registrationArgv({
  name = 'sql-server',
  envNames = [],
  nodePath,
  launchPath,
  configPath,
  dataDir,
  environments = [],
  write = false,
  approvalOptOut = false,
}) {
  const refuse = (reason) => ({ ok: false, reason });
  const inputs = [['registration name', name], ['nodePath', nodePath], ['launchPath', launchPath], ['configPath', configPath], ['dataDir', dataDir]];
  for (const value of environments) inputs.push(['environment name', value]);
  for (const value of envNames) inputs.push(['env name', value]);
  const unsafe = inputs.find(([, value]) => typeof value === 'string' && UNSAFE_CHARACTER.test(value));
  if (unsafe !== undefined) return refuse(`the ${unsafe[0]} ${JSON.stringify(unsafe[1])} holds a control character or a quote look-alike (U+2018 to U+201B)`);
  if (typeof name !== 'string' || name === '' || name.startsWith('-')) return refuse(`the registration name ${JSON.stringify(name)} is empty or starts with -`);
  const badName = envNames.find((envName) => !ENV_NAME.test(envName));
  if (badName !== undefined) return refuse(`the env name ${JSON.stringify(badName)} is not a variable name ([A-Za-z_][A-Za-z0-9_]*)`);
  if (approvalOptOut && !write) return refuse('--no-approval needs --write; without write it has nothing to opt out of');
  for (const [label, path] of [['nodePath', nodePath], ['launchPath', launchPath], ['configPath', configPath], ['dataDir', dataDir]]) {
    if (typeof path !== 'string' || !isAbsolute(path)) return refuse(`${label} ${JSON.stringify(path)} is not an absolute path`);
  }
  if (environments.length === 0) return refuse('no environment is given; pass at least one');
  const badEnvironment = environments.find((environment) => environment === '' || environment.startsWith('-'));
  if (badEnvironment !== undefined) return refuse(`the environment name ${JSON.stringify(badEnvironment)} is empty or starts with -`);
  const repeated = environments.find((environment, i) => environments.indexOf(environment) !== i);
  if (repeated !== undefined) return refuse(`the environment ${repeated} is given more than once`);

  return {
    ok: true,
    argv: [
      'mcp',
      'add',
      ...envNames.flatMap((envName) => ['--env', `${envName}=\${${envName}}`]),
      '--scope',
      'user',
      '--transport',
      'stdio',
      name,
      '--',
      nodePath,
      ...launchArgs({ launchPath, configPath, dataDir, environments, write, approvalOptOut }),
    ],
  };
}

const quote = (bare, escape) => (text) => (bare.test(text) && !text.includes('${') ? text : `'${escape(text)}'`);
const bashQuote = quote(BASH_BARE, (text) => text.replaceAll("'", "'\\''"));
const powershellQuote = quote(POWERSHELL_BARE, (text) => text.replace(POWERSHELL_APOSTROPHES, '$&$&'));

/**
 * The argv as a command a person can paste, once per shell. On win32 a drive path prints with
 * forward slashes, which Git Bash leaves unconverted: https://www.msys2.org/docs/filesystem-paths/
 *
 * @param {string[]} argv
 * @param {{ platform?: string }} [options]
 * @returns {Array<{ shell: 'bash' | 'powershell', text: string, note?: string }>}
 */
export function printedCommands(argv, { platform = process.platform } = {}) {
  const shown = platform === 'win32' ? argv.map((arg) => (WINDOWS_PATH.test(arg) ? arg.replaceAll('\\', '/') : arg)) : argv;
  const bash = { shell: 'bash', text: ['claude', ...shown.map(bashQuote)].join(' ') };
  if (platform === 'win32') {
    bash.note = 'In Git Bash, prefix the command with MSYS_NO_PATHCONV=1 if an argument still reaches claude converted';
  }
  return [bash, { shell: 'powershell', text: ['claude', ...shown.map(powershellQuote)].join(' ') }];
}
