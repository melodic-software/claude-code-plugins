import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { isPluginFrame } from '../../../src/kernel/session/session.mjs';

const WINDOWS_ROOT = 'C:\\Users\\EXAMPL~1\\my plugins\\sql-server\\src\\';

describe('which stack frames are plugin source', () => {
  const cases = [
    ['S86 a Windows file URL frame under a root holding a short name and a space', 'at run (file:///C:/Users/EXAMPL~1/my%20plugins/sql-server/src/main.mjs:10:5)', WINDOWS_ROOT, true],
    ['S86 a Windows path frame under the same root', 'at C:\\Users\\EXAMPL~1\\my plugins\\sql-server\\src\\main.mjs:10:5', WINDOWS_ROOT, true],
    ['S86 a dependency beside the source is not plugin source', 'at x (file:///C:/Users/EXAMPL~1/my%20plugins/sql-server/node_modules/pkg/index.js:1:1)', WINDOWS_ROOT, false],
    ['S86 a root holding a non-ASCII name', 'at run (file:///C:/Users/J%C3%BCrgen/p/src/main.mjs:1:1)', 'C:\\Users\\Jürgen\\p\\src\\', true],
    ['S86 a POSIX file URL frame under a root holding a space', 'at run (file:///home/a%20b/p/src/main.mjs:1:1)', '/home/a b/p/src/', true],
    ['S86 a POSIX frame outside the root', 'at run (file:///home/a%20b/other/main.mjs:1:1)', '/home/a b/p/src/', false],
    ['S86 a node internal frame', 'at process.processTicksAndRejections (node:internal/process/task_queues:105:5)', WINDOWS_ROOT, false],
  ];
  for (const [name, frame, root, expected] of cases) it(name, () => assert.equal(isPluginFrame(frame, root), expected));
});
