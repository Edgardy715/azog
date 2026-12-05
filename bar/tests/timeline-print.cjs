// TimelinePrint: stable per-song print, recorded energy replaces it where heard, bounded cache.
const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const load = () => {
    const context = {};
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(__dirname + '/../components/TimelinePrint.js', 'utf8').replace(/^\.pragma library\s*/, ''), context);
    return context;
};
const print = load();
// Arrays come from another VM realm: compare plain copies.
const plain = values => Array.from(values);
const a = print.values('Mabe|Fred again..', 96);
assert.equal(a.length, 96);
assert.ok(a.every(v => v >= 0.13 && v <= 1), 'values stay in range');
assert.deepEqual(plain(load().values('Mabe|Fred again..', 96)), plain(a), 'same song, same print across loads');
assert.notDeepEqual(plain(print.values('Other|Artist', 96)), plain(a), 'different songs differ');
assert.equal(print.values('', 10).length, 10, 'empty key still draws');

// Silence heard at the start flattens that stretch; loud audio raises it. The rest keeps the print.
const key = 'Heard|Song';
const before = print.values(key, 8);
const r0 = print.revision(key);
for (let i = 0; i < 40; i++) print.record(key, 0.02, 0);
for (let i = 0; i < 40; i++) print.record(key, 0.14, 1);
const after = print.values(key, 8);
assert.ok(print.revision(key) > r0, 'recording bumps the revision');
assert.ok(Math.abs(after[0] - 0.14) < 1e-6, 'silence draws the floor');
assert.ok(Math.abs(after[1] - 1) < 1e-6, 'full energy draws the top');
assert.deepEqual(plain(after.slice(2)), plain(before.slice(2)), 'unheard stretches keep the print');
print.record(key, NaN, 1); print.record(key, 1.5, 1); print.record('', 0.5, 1);

// Bounded: old songs fall out of the cache.
for (let i = 0; i < 40; i++) print.values('Song ' + i, 4);
assert.equal(print.revision(key), 0, 'old recordings are forgotten past the limit');
console.log('PASS: timeline print is stable per song, records heard energy and stays bounded');
