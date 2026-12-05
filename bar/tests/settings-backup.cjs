const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const context = { home: '/home/test', configHome: '/config', cacheHome: '/cache' };
function load(name, globals = {}) {
    return vm.runInNewContext(fs.readFileSync(__dirname + '/../Singletons/' + name + '.js', 'utf8')
        .replace(/^\.(pragma|import).*$/gm, '') + '\n({ ...this });', globals);
}
const Settings = load('Settings');
const Backup = load('SettingsBackup', { Settings });
const plain = value => JSON.parse(JSON.stringify(value));
const date = '2026-11-28T12:00:00.000Z';
const path = '/wallpapers/test image.png';
const source = Settings.validate({
    appearance: { fontScale: 1.25 },
    modules: { audio: false },
    regional: { language: 'es', region: 'es_DO', timeZone: 'America/Santo_Domingo' },
    profile: { displayName: 'Private' },
    paths: { wallpaperDir: '/private' },
}, context).effective;
source.agenda = { paths: ['/private'] };
source.weather = { location: 'Private', token: 'Secret' };
source.appearance.token = 'Secret';
source.modules.location = 'Private';
const exported = Backup.exportBackup(source, path, date);
assert.equal(exported.azogSettings, 1);
assert.equal(exported.exportedAt, date);
assert.deepEqual(plain(exported.settings.regional), { language: 'es' });
for (const key of ['profile', 'paths', 'agenda', 'weather'])
    assert.equal(exported.settings[key], undefined);
assert.equal(exported.settings.appearance.token, undefined);
assert.equal(exported.settings.modules.location, undefined);
assert.equal(exported.settings.wallpaper.path, path);

const parse = settings => Backup.parse(JSON.stringify({ azogSettings: 1, settings }), context);
const clean = Backup.parse(JSON.stringify(exported), context);
assert.deepEqual(plain(clean.ignored), []);
const baseline = Settings.defaults(context);
const diff = Backup.diff(clean, baseline, '');
assert.equal(diff.count, 4);
assert.deepEqual(plain(diff.patch), {
    appearance: { fontScale: 1.25 }, regional: { language: 'es' }, modules: { audio: false },
});
const applied = Settings.validate(Settings.merge(baseline, diff.patch), context).effective;
assert.deepEqual(plain(Backup.exportBackup(applied, diff.wallpaper, date)), plain(exported));
assert.equal(Backup.diff(clean, applied, diff.wallpaper).count, 0);

const partial = parse({ appearance: { glassAlpha: 0.5, secret: 'x' }, paths: null,
    agenda: { paths: [] }, regional: { region: 'es_DO' }, wallpaper: { extra: 'x' } });
assert.deepEqual(plain(partial.ignored), ['appearance.secret', 'paths', 'agenda', 'regional.region', 'wallpaper.extra']);
assert.deepEqual(plain(Backup.diff(partial, applied, path).patch), { appearance: { glassAlpha: 0.5 } });
assert.deepEqual(plain(Backup.diff(parse(JSON.parse('{"__proto__":{},"appearance":{"constructor":{}}}')),
    applied, path).patch), {});

assert.equal(Backup.parse('{bad', context).error, 'json');
assert.equal(Backup.parse('{"azogSettings":2,"settings":{}}', context).error, 'version');
assert.equal(Backup.parse('{"azogSettings":1,"settings":[]}', context).error, 'format');
assert.equal(parse({ version: 2 }).error, 'version');
for (const appearance of [false, [], null, { fontScale: '1.1' }, { fontScale: 4 }])
    assert.equal(parse({ appearance }).error, 'settings');
for (const wallpaper of [false, { path: '../invalid' }, { path: '/bad\0name' }])
    assert.equal(parse({ wallpaper }).error, 'wallpaper');
console.log('Settings backup checks passed.');
