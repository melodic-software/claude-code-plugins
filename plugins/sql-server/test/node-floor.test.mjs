// test-scope: plugins/sql-server/package.json plugins/sql-server/prerequisites.json plugins/sql-server/README.md
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { meetsNodeFloor } from '../skills/setup/scripts/check-setup.mjs';

const pluginText = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');

describe('the setup check compares the whole Node.js version against the floor', () => {
  for (const [version, expected] of [
    ['22.19.0', false],
    ['22.19.9', false],
    ['22.9.0', false],
    ['21.99.99', false],
    ['22.20.0', true],
    ['22.20.1', true],
    ['22.100.0', true],
    ['24.0.0', true],
  ]) {
    it(`${expected ? 'accepts' : 'refuses'} ${version} against >=22.20`, () => {
      assert.equal(meetsNodeFloor(version, '>=22.20'), expected);
    });
  }
});

describe('every place that states the Node.js floor agrees', () => {
  const engines = JSON.parse(pluginText('package.json')).engines.node;
  const node = JSON.parse(pluginText('prerequisites.json')).requires.find((row) => row.id === 'node');

  it('package.json sets the floor at 22.20', () => assert.equal(engines, '>=22.20'));
  it('prerequisites.json detects the same minimum', () => assert.equal(node.detect.version.min, '22.20.0'));
  it('the README states the same floor', () => assert.match(pluginText('README.md'), /Node\.js 22\.20 or later/));
});
