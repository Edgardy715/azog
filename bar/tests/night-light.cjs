const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');

const qmlJs = name => vm.runInNewContext(
    fs.readFileSync(`${__dirname}/../Singletons/${name}.js`, 'utf8').replace(/^\.pragma library\s*/, '') + '\nthis');
const { inSchedule } = qmlJs('NightLightSchedule');
const { validate } = qmlJs('Settings');

const local = (hour, minute = 0) => new Date(2026, 0, 1, hour, minute);
for (const [hour, minute, expected] of [
    [20, 59, false], [21, 0, true], [23, 59, true], [0, 0, true], [6, 59, true], [7, 0, false],
]) {
    assert.equal(inSchedule(local(hour, minute), '21:00', '07:00'), expected);
}
assert.equal(inSchedule(local(9), '09:00', '17:00'), true);
assert.equal(inSchedule(local(17), '09:00', '17:00'), false);
assert.equal(inSchedule(local(9), '09:00', '09:00'), false);

const check = nightLight => validate({ nightLight }, { home: '/tmp', configHome: '/tmp', cacheHome: '/tmp' });
assert.deepEqual({ ...check({}).effective.nightLight },
    { enabled: false, mode: 'manual', temperature: 3800, start: '21:00', end: '07:00' });
assert.equal(check({ mode: 'schedule', start: '00:00', end: '23:59', temperature: 4500 }).ok, true);
for (const settings of [{ mode: 'auto' }, { start: '24:00' }, { end: '7:00' }, { end: '07:60' }, { temperature: 999 }]) {
    assert.equal(check(settings).ok, false);
}
console.log('PASS: horario de luz nocturna y validación de ajustes');
