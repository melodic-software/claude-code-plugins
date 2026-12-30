import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { decide, judge, parseGroups } from "../lib/docs-fetcher-gate.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const plugin = join(here, "..");
const hooksCfg = JSON.parse(readFileSync(join(plugin, "hooks", "hooks.json"), "utf8"));
const benchmarks = JSON.parse(readFileSync(join(plugin, "reference", "benchmarks.json"), "utf8"));

const EXPECTED_DOCS_HOSTS = [
  "code.claude.com",
  "platform.claude.com",
  "docs.claude.com",
  "docs.anthropic.com",
  "www.anthropic.com",
];

const REGISTRY_FETCHER = "multi-agent:registry-fetcher";
const GATE_ROOT = "/opt/plugins/multi-agent";

const GATE_EXEC =
  /; printf '%s' "\$p" \| exec node "\$\{CLAUDE_PLUGIN_ROOT\}\/lib\/docs-fetcher-gate\.mjs"((?: [A-Za-z0-9.:-]+)+)$/;

function findBashGate(agentType) {
  for (const entry of hooksCfg.hooks.PreToolUse) {
    if (entry.matcher !== "Bash") continue;
    for (const h of entry.hooks || []) {
      const m = h.type === "command" && GATE_EXEC.exec(String(h.command));
      if (m && h.command.includes(`*${agentType}*`)) {
        const group = parseGroups(m[1].trim().split(" ")).find((g) => g.agentType === agentType);
        if (group) return { ...h, hosts: group.hosts };
      }
    }
  }
  return null;
}

function registryGate() {
  return {
    agentType: REGISTRY_FETCHER,
    root: GATE_ROOT,
    hosts: findBashGate(REGISTRY_FETCHER).hosts.map((s) => s.toLowerCase()),
  };
}

const benchmarkHosts = [
  ...new Set(benchmarks.rows.map((r) => new URL(r.link).hostname.toLowerCase())),
].sort();

test("docs-fetcher Bash gate entry and host list stay unchanged", () => {
  const h = findBashGate("multi-agent:docs-fetcher");
  assert.ok(h, "multi-agent:docs-fetcher Bash hook must be registered");
  assert.equal(h.onFailure, "block");
  assert.deepEqual(h.hosts, EXPECTED_DOCS_HOSTS);
});

test("registry-fetcher Bash gate host list equals reference/benchmarks.json hosts exactly", () => {
  const h = findBashGate(REGISTRY_FETCHER);
  assert.ok(h, "multi-agent:registry-fetcher Bash hook must be registered");
  assert.equal(h.onFailure, "block");
  const hookHosts = h.hosts.map((s) => s.toLowerCase());
  assert.equal(hookHosts.length, new Set(hookHosts).size, "hook host list has no duplicates");
  assert.deepEqual([...hookHosts].sort(), benchmarkHosts);
});

test("registry-audit workflow uses the same host list as reference/benchmarks.json", () => {
  const wf = readFileSync(join(plugin, "workflows", "registry-audit.js"), "utf8");
  const wfHosts = JSON.parse(wf.match(/const REGISTRY_HOSTS = (\[[^\]]*\])/)[1].replace(/'/g, '"'));
  assert.deepEqual([...wfHosts].sort(), benchmarkHosts);
});

test("docs-fetcher-gate allows each benchmark row URL for registry-fetcher and denies off-host or malformed calls", () => {
  const gate = registryGate();
  const call = (cmd, agentType = REGISTRY_FETCHER, agentId = "a1") => ({
    agent_type: agentType,
    agent_id: agentId,
    tool_name: "Bash",
    tool_input: { command: cmd },
  });

  for (const row of benchmarks.rows) {
    const cmd = `bash "${GATE_ROOT}/scripts/docs-raw.sh" '${row.link}'`;
    assert.equal(decide(call(cmd), gate), null, row.id);
  }

  for (const bad of [
    `bash "${GATE_ROOT}/scripts/docs-raw.sh" 'https://attacker.example/board'`,
    `bash "${GATE_ROOT}/scripts/docs-raw.sh" 'https://code.claude.com/docs/en/workflows'`,
    `bash "${GATE_ROOT}/scripts/docs-raw.sh" '${benchmarks.rows[0].link}?q=secret'`,
    `bash "${GATE_ROOT}/scripts/docs-raw.sh" '${benchmarks.rows[0].link}' | cat`,
    `curl '${benchmarks.rows[0].link}'`,
  ]) {
    assert.match(decide(call(bad), gate), /denied/, bad);
  }

  assert.equal(decide(call("echo ok", "Explore"), gate), null);
  assert.equal(decide(call("echo ok", ""), gate), null);
});

test("registry-fetcher gate allows docs-raw.sh only once per agent run", () => {
  const gate = registryGate();
  const payload = JSON.stringify({
    agent_type: REGISTRY_FETCHER,
    agent_id: "reg-run-1",
    tool_name: "Bash",
    tool_input: { command: `bash "${GATE_ROOT}/scripts/docs-raw.sh" '${benchmarks.rows[0].link}'` },
  });
  let runs = 0;
  const claim = () => {
    runs += 1;
    return runs === 1;
  };
  assert.equal(judge(payload, { ...gate, claim }), null);
  assert.match(judge(payload, { ...gate, claim }), /already run docs-raw\.sh once/);
});
