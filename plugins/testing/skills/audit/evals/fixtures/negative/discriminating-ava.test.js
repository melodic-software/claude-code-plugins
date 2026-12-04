const test = require('ava');
const { add } = require('./subject');

test('adds', (t) => {
  t.is(add(2, 3), 5);
});

test('deep equals', (t) => {
  t.deepEqual([add(1, 1)], [2]);
});
