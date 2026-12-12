import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { ALL_TRANSIENT_ERRORS, TARGET_PROFILES, targetProfile } from '../../../src/kernel/session/target-profile.mjs';

const ROW_KEYS = ['authTypes', 'basis', 'databaseSwitching', 'engineEdition', 'isolationNote', 'name', 'networkHints', 'strictEncryption', 'tested', 'transientErrors'];

describe('the TargetProfile table', () => {
  const expected = [
    [2, { tested: true, databaseSwitching: true, strictMentions: '2022' }],
    [3, { tested: true, databaseSwitching: true, strictMentions: '2022' }],
    [4, { tested: true, databaseSwitching: true, strictMentions: '2022' }],
    [5, { tested: true, databaseSwitching: false, strictMentions: 'supported' }],
    [8, { tested: false, databaseSwitching: true, strictMentions: 'supported' }],
    [12, { tested: false, databaseSwitching: false, strictMentions: 'not measured' }],
  ];

  it('T18 holds a row for editions 2, 3, 4, 5, 8 and 12 only, frozen', () => {
    assert.deepEqual(Object.keys(TARGET_PROFILES).map(Number), expected.map(([edition]) => edition));
    assert.ok(Object.isFrozen(TARGET_PROFILES));
  });

  for (const [edition, { tested, databaseSwitching, strictMentions }] of expected) {
    it(`T18 edition ${edition}: tested ${tested}, database switching ${databaseSwitching}, strict ${strictMentions}, with a basis`, () => {
      const row = targetProfile(edition);
      assert.deepEqual(Object.keys(row).sort(), ROW_KEYS);
      assert.equal(row.engineEdition, edition);
      assert.equal(row.tested, tested);
      assert.equal(row.databaseSwitching, databaseSwitching);
      assert.match(row.strictEncryption, new RegExp(strictMentions));
      assert.ok(row.basis.length > 0);
      assert.ok(row.transientErrors.length > 0);
      assert.ok(Object.isFrozen(row));
    });
  }

  it('T18 the Azure rows carry the Azure transient list, and the union covers every row', () => {
    assert.ok(targetProfile(5).transientErrors.includes(40613));
    assert.ok(targetProfile(5).transientErrors.includes(40501));
    assert.ok(!targetProfile(5).transientErrors.includes(18456), 'a login failure is never transient');
    for (const row of Object.values(TARGET_PROFILES)) for (const number of row.transientErrors) assert.ok(ALL_TRANSIENT_ERRORS.includes(number));
    assert.match(targetProfile(12).basis[0], /12 = Microsoft Fabric SQL database in Microsoft Fabric/);
    assert.equal(targetProfile(99), undefined);
  });
});
