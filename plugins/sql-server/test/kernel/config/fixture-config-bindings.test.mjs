// test-scope: plugins/sql-server/test/fixtures/*.json
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { loadConfig } from '../../../src/adapters/config/file.mjs';
import { ConfigError } from '../../../src/kernel/config/model.mjs';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';

const fixture = (name) => fileURLToPath(new URL(`../../fixtures/${name}`, import.meta.url));
const snapshot = JSON.parse(readFileSync(fixture('fixture-config-bindings.json'), 'utf8'));
const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
after(() => rmSync(projectDir, { recursive: true, force: true }));

const project = (registration) => ({
  server: registration.server,
  port: registration.port ?? null,
  databases: [...registration.databases],
  auth: registration.auth,
  limits: { ...registration.limits },
  writeAuth: registration.write?.auth ?? null,
});

const writeRefusalKey = (name, environment) => `${name}#${environment}`;

describe(`every valid fixture binds as it did at ${snapshot.commit}`, () => {
  for (const [name, environments] of Object.entries(snapshot.valid)) {
    for (const [environment, expected] of Object.entries(environments)) {
      it(`${name} ${environment}, without and with --write`, () => {
        const config = loadConfig(fixture(name), { projectDir });
        assert.deepEqual(project(bindRegistration(config, environment)), expected.read);
        const refusal = snapshot.writeRefusals[writeRefusalKey(name, environment)];
        if (refusal === undefined) {
          assert.deepEqual(project(bindRegistration(config, environment, { write: true })), expected.write);
        } else {
          assert.throws(() => bindRegistration(config, environment, { write: true }), (e) => e instanceof ConfigError && e.message === refusal);
        }
      });
    }
  }

  it('covers each valid fixture recorded in the snapshot', () => {
    assert.deepEqual(Object.keys(snapshot.valid).sort(), ['valid-entra.json', 'valid-sql-login.json', 'valid-write.json']);
  });
});

describe(`every invalid fixture is refused for the reason it was at ${snapshot.commit}`, () => {
  const reworded = { 'unknown-schema-version.json': 'unsupported schemaVersion; this plugin reads schemaVersion 1' };
  for (const [name, reason] of Object.entries(snapshot.invalid)) {
    it(name, () => {
      const expected = reworded[name] ?? reason;
      assert.throws(() => loadConfig(fixture(name), { projectDir }), (e) => e instanceof ConfigError && e.message === expected);
    });
  }
});
