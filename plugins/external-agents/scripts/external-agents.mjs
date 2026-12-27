import { readFileSync } from "node:fs";

import { models } from "./lib/models.mjs";
import { PRODUCT } from "./lib/provider.mjs";
import { cancel, EXIT, oneLine, result, review, run, status } from "./lib/runner.mjs";
import { update } from "./lib/update.mjs";
import { usage } from "./lib/usage.mjs";

const USAGE = `usage: external-agents <command> [options]

  run <product> --use task|investigate [--mode read-only|write] [--model M] [--effort E]
                [--resume <thread-id>|--last] [--prompt-file F]   (prompt on stdin without --prompt-file)
                [--add-dir <absolute dir>]...   (write runs: another writable directory, repeatable)
                [--unsandboxed <name>]          (write runs only, requires operator permission for the provider, such as antigravity's auto)
  review <product> --base <ref> [--model M] [--effort E] [--brief-file F] [--council]
                (--council: skipped when <product>.council.enabled is false)
  status [<job>]
  result <job>
  cancel <job>
  update <product>
  models <product>   (JSON: the installed CLI's models, effort levels, harness facts and breaker state)
  usage <product>    (JSON: current plan usage remaining, one call outside delegated runs)

exit codes: 0 ok, 1 failed, 2 usage, 3 blocked by the mode, 4 CLI unavailable or skipped
`;

const OPTIONS = {
  run: {
    "--use": "use",
    "--mode": "mode",
    "--model": "model",
    "--effort": "effort",
    "--resume": "resume",
    "--last": null,
    "--prompt-file": "promptFile",
    "--add-dir": "addDirs",
    "--unsandboxed": "unsandboxed",
  },
  review: {
    "--base": "base",
    "--model": "model",
    "--effort": "effort",
    "--brief-file": "briefFile",
    "--council": null,
  },
  status: {},
  result: {},
  cancel: {},
  update: {},
  models: {},
  usage: {},
};

const HANDLERS = {
  run: (options, product, prompt) => run({ ...options, product, prompt }),
  review: (options, product, brief) => review({ ...options, product, brief }),
  status: (_options, jobId) => status({ jobId }),
  result: (_options, jobId) => result({ jobId }),
  cancel: (_options, jobId) => cancel({ jobId }),
  update: (_options, product) => update({ product }),
  models: (_options, product) => models({ product }),
  usage: (_options, product) => usage({ product }),
};

const REPEATED = new Set(["addDirs"]);

function parse(command, rest) {
  const known = OPTIONS[command];
  const parsed = { positional: [] };
  for (let i = 0; i < rest.length; i += 1) {
    const arg = rest[i];
    if (!arg.startsWith("--")) {
      parsed.positional.push(arg);
    } else if (!(arg in known)) {
      throw new Error(`${command}: unknown option ${arg}`);
    } else if (known[arg] === null) {
      parsed[arg.slice(2)] = true;
    } else {
      if (i + 1 >= rest.length) throw new Error(`${command}: ${arg} needs a value`);
      i += 1;
      const value = rest[i];
      parsed[known[arg]] = REPEATED.has(known[arg])
        ? [...(parsed[known[arg]] ?? []), value]
        : value;
    }
  }
  return parsed;
}

const usageError = (message) => {
  process.stderr.write(`external-agents: ${message}\n${USAGE}`);
  return EXIT.usage;
};

export async function main(argv) {
  const [command, ...rest] = argv;
  if (!command || command === "--help" || command === "-h") {
    process.stdout.write(USAGE);
    return 0;
  }
  if (!Object.hasOwn(OPTIONS, command)) return usageError(`${command}: unknown command`);
  let options;
  let text;
  try {
    options = parse(command, rest);
    const file = options.promptFile ?? options.briefFile;
    text = file
      ? readFileSync(file, "utf8")
      : command === "run"
        ? readFileSync(0, "utf8")
        : undefined;
  } catch (error) {
    if (command === "review") {
      const product = PRODUCT.test(rest[0] ?? "") ? rest[0] : "external-agents";
      process.stdout.write(`${product}: failed (${oneLine(error.message)})\n`);
    }
    return usageError(error.message);
  }
  const [first] = options.positional;
  const outcome = await HANDLERS[command](options, first, text);
  process.stdout.write(outcome.stdout);
  process.stderr.write(outcome.stderr);
  return outcome.code;
}
