const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');

const scope = vm.createContext({});
vm.runInContext(fs.readFileSync(__dirname + '/../Singletons/WindowSwitcher.js', 'utf8')
    .replace(/^\.pragma library\s*/, ''), scope);
const { ordered, index } = scope;
const clients = [
    { address: '0xa', mapped: true, focusHistoryID: -1, initialClass: 'Editor' },
    { address: '0xb', mapped: true, focusHistoryID: 1, title: '  Segundo  ' },
    { address: '0xc', mapped: true, focusHistoryID: 0, title: 'Actual' },
    { address: '0xd', mapped: true, focusHistoryID: 3, title: '  ' },
    { address: '0xe', mapped: true, hidden: true, focusHistoryID: 2 },
    { address: '0xf', mapped: false, focusHistoryID: 2 },
    { address: 'bad', mapped: true, focusHistoryID: 2 },
    { address: '0x1', mapped: true },
];
const windows = ordered(clients);
assert.deepEqual(Array.from(windows, window => window.address), ['0xc', '0xb', '0xd', '0xa', '0x1']);
assert.equal(windows[1].title, 'Segundo');
assert.equal(windows[2].title, '');
assert.equal(windows[3].app, 'Editor');
assert.equal(ordered(null).length, 0);
assert.equal(ordered([]).length, 0);
assert.equal(index(0, 1), -1);
assert.equal(index(ordered([clients[0]]).length, 1), 0);
assert.equal(index(windows.length, 1), 1);
assert.equal(index(windows.length, windows.length), 0);
assert.equal(index(windows.length, -1), windows.length - 1);
console.log('PASS: MRU order, eligibility, empty and single lists, wrap in both directions');
