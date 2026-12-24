import { spawnSync } from "node:child_process";
import {
  appendFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { join } from "node:path";

const env = process.env;
const args = process.argv.slice(2);
const command = args.join(" ");
if (
  env.PP_STUB_DURING_LIST &&
  existsSync(env.PP_STUB_DURING_LIST) &&
  command === "plugin list --json"
) {
  const { argv, cwd } = JSON.parse(readFileSync(env.PP_STUB_DURING_LIST, "utf8"));
  rmSync(env.PP_STUB_DURING_LIST);
  spawnSync(process.execPath, argv, { cwd, env, stdio: "ignore" });
}
const calls =
  env.PP_STUB_CALLS && existsSync(env.PP_STUB_CALLS)
    ? readFileSync(env.PP_STUB_CALLS, "utf8").split("\n").filter(Boolean).length
    : 0;
if (env.PP_STUB_CALLS) appendFileSync(env.PP_STUB_CALLS, `${command}\n`);
if (env.PP_STUB_ENV) appendFileSync(env.PP_STUB_ENV, `${JSON.stringify({ argv: args, env })}\n`);
if (env.PP_STUB_TOUCH && calls < Number(env.PP_STUB_TOUCH_TIMES ?? 0)) {
  const doc = existsSync(env.PP_STUB_TOUCH)
    ? JSON.parse(readFileSync(env.PP_STUB_TOUCH, "utf8"))
    : {};
  doc.permissions ??= {};
  doc.permissions.allow = [...(doc.permissions.allow ?? []), `Bash(stub-writer-${calls + 1})`];
  writeFileSync(env.PP_STUB_TOUCH, `${JSON.stringify(doc, null, 2)}\n`);
}
if (command === "plugin list --json") process.stdout.write(readFileSync(env.PP_STUB_LIST, "utf8"));
else if (command === "plugin marketplace list --json")
  process.stdout.write(readFileSync(env.PP_STUB_MARKETPLACES, "utf8"));
else if (command === "agents --json")
  process.stdout.write(env.PP_STUB_AGENTS ? readFileSync(env.PP_STUB_AGENTS, "utf8") : "[]");
else if (
  args[0] === "plugin" &&
  args[1] === "install" &&
  args.length === 5 &&
  args[3] === "--scope" &&
  args[4] === "user"
) {
  if (env.PP_STUB_INSTALL_FAIL) {
    process.stderr.write(`${env.PP_STUB_INSTALL_FAIL}\n`);
    process.exitCode = 1;
  } else {
    const id = args[2];
    const installPath = join(env.HOME, "installs", id.split("@")[0]);
    mkdirSync(join(installPath, ".claude-plugin"), { recursive: true });
    writeFileSync(
      join(installPath, ".claude-plugin", "plugin.json"),
      JSON.stringify({ name: id.split("@")[0] }),
    );
    const list = JSON.parse(readFileSync(env.PP_STUB_LIST, "utf8"));
    list.push({ id, version: "1.0.0", scope: "user", enabled: true, installPath });
    writeFileSync(env.PP_STUB_LIST, JSON.stringify(list));
    const settings = join(env.HOME, ".claude", "settings.json");
    const doc = existsSync(settings) ? JSON.parse(readFileSync(settings, "utf8")) : {};
    doc.enabledPlugins = { ...doc.enabledPlugins, [id]: true };
    mkdirSync(join(env.HOME, ".claude"), { recursive: true });
    writeFileSync(settings, `${JSON.stringify(doc, null, 2)}\n`);
  }
} else if (env.PP_STUB_HANG) {
  process.on("SIGTERM", () => {
    appendFileSync(env.PP_STUB_HANG, "SIGTERM\n");
    process.exit(143);
  });
  writeFileSync(env.PP_STUB_HANG, `${process.pid}\n`);
  setInterval(() => {}, 1000);
} else process.exitCode = Number(env.PP_STUB_EXIT ?? 1);
