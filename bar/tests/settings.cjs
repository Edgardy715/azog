const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const settings = {};
vm.createContext(settings);
vm.runInContext(fs.readFileSync(__dirname + '/../Singletons/Settings.js', 'utf8').replace(/^\.pragma library\s*/, ''), settings);
const context = { home: '/home/test', configHome: '/config', cacheHome: '/cache' };
const validate = doc => settings.validate(doc, context);
assert.equal(validate({}).effective.appearance.glassAlpha, 0.34);
assert.equal(validate({}).effective.appearance.materialDepth, 0.25);
assert.equal(validate({}).effective.appearance.mediaTransitions, true);
assert.equal(validate({}).effective.appearance.menuSelectionAnchor, true);
for (const value of [0, 0.6, 1])
    assert.equal(validate({ appearance: { materialDepth: value } }).effective.appearance.materialDepth, value);
assert.equal(validate({}).effective.appearance.reduceTransparency, false);
assert.equal(validate({ appearance: { reduceTransparency: true } }).effective.appearance.reduceTransparency, true);
for (const key of ['mediaTransitions', 'menuSelectionAnchor', 'reduceTransparency']) {
    assert.equal(validate({ appearance: { [key]: false } }).effective.appearance[key], false);
    assert.equal(validate({ appearance: { [key]: 'false' } }).ok, false);
}
for (const value of [-0.01, 1.01, NaN])
    assert.equal(validate({ appearance: { materialDepth: value } }).ok, false);
assert.equal(validate({}).effective.appearance.barLayout, 'split');
assert.equal(validate({}).effective.appearance.workspaceStyle, 'numbers');
assert.equal(validate({}).effective.appearance.workspaceFlashStyle, 'reel');
for (const workspaceFlashStyle of ['reel', 'orbit', 'wave', 'deck'])
    assert.equal(validate({ appearance: { workspaceFlashStyle } }).effective.appearance.workspaceFlashStyle, workspaceFlashStyle);
assert.equal(validate({ appearance: { workspaceFlashStyle: 'other' } }).ok, false);
for (const workspaceStyle of ['numbers', 'dots', 'bars', 'capsules', 'pacman'])
    assert.equal(validate({ appearance: { workspaceStyle } }).effective.appearance.workspaceStyle, workspaceStyle);
assert.equal(validate({ appearance: { workspaceStyle: 'other' } }).ok, false);
// The removed pixel-pet style falls back to the default without an error.
assert.equal(validate({ appearance: { workspaceStyle: 'pet' } }).ok, true);
assert.equal(validate({ appearance: { workspaceStyle: 'pet' } }).effective.appearance.workspaceStyle, 'numbers');
assert.equal(validate({}).effective.pets, undefined);
assert.equal(settings.fields.pets, undefined);
assert.equal(validate({ appearance: { barLayout: 'compact' } }).effective.appearance.barLayout, 'compact');
for (const [key, maximum] of [['uiScale', 3], ['topGap', 4], ['appGap', 4]]) {
    assert.equal(validate({ appearance: { [key]: maximum } }).ok, true);
    assert.equal(validate({ appearance: { [key]: maximum + 0.01 } }).ok, false);
    assert.equal(validate({ appearance: { [key]: 1e308 } }).ok, false);
}
assert.equal(validate({}).effective.paths.paletteFile, '/cache/matugen/palette.json');
assert.equal(validate({ paths: { wallpaperDir: '~/Pictures' } }).effective.paths.wallpaperDir, '/home/test/Pictures');
assert.deepEqual(JSON.parse(JSON.stringify(validate({}).effective.agenda)), { enabled: false, paths: [], leadMinutes: 10 });
const agendaPaths = ['~/Calendar', '/tmp/calendars/*/*.ics'];
assert.deepEqual(Array.from(validate({ agenda: { paths: agendaPaths } }).effective.agenda.paths), agendaPaths);
for (const paths of ['~/Calendar', [false], [' '], ['/bad\0path']])
    assert.equal(validate({ agenda: { paths } }).ok, false);
assert.equal(validate({ agenda: { leadMinutes: 0 } }).ok, true);
assert.equal(validate({ agenda: { leadMinutes: 0.5 } }).ok, false);
assert.equal(validate(JSON.parse(fs.readFileSync(__dirname + '/../shell.json.example'))).ok, true);
for (const doc of [null, [], 'text', { version: 2 }, { appearance: [] }, { appearance: null },
    { appearance: { glassAlpha: -1 } }, { appearance: { motionScale: 100 } },
    { appearance: { fontScale: NaN } }, { appearance: { uiScale: Infinity } },
    { appearance: { reduceMotion: 'true' } }, { appearance: { fontFamily: '' } },
    { appearance: { barLayout: 'wide' } }, { appearance: { barLayout: true } },
    { paths: { wallpaperDir: 'relative' } }, { paths: { wallpaperDir: '/bad\0path' } }]) {
    assert.equal(validate(doc).ok, false, JSON.stringify(doc));
}
const companionDefaults = {
    sleepAfterSeconds: 180, reactToCode: true, reactToMusic: true,
    reactAtNight: true, followPointer: true, mischief: 'rare', remember: true, reactToSystem: true, followFocus: true
};
assert.deepEqual(JSON.parse(JSON.stringify(validate({}).effective.companion)), companionDefaults);
for (const sleepAfterSeconds of [60, 180, 1800])
    assert.equal(validate({ companion: { sleepAfterSeconds } }).effective.companion.sleepAfterSeconds, sleepAfterSeconds);
for (const sleepAfterSeconds of [59, 1801, 180.5, NaN, Infinity, '180', null])
    assert.equal(validate({ companion: { sleepAfterSeconds } }).ok, false);
for (const key of ['reactToCode', 'reactToMusic', 'reactAtNight', 'followPointer', 'remember', 'reactToSystem', 'followFocus']) {
    assert.equal(validate({ companion: { [key]: false } }).effective.companion[key], false);
    assert.equal(validate({ companion: { [key]: 'false' } }).ok, false);
}
for (const mischief of ['never', 'rare', 'normal'])
    assert.equal(validate({ companion: { mischief } }).effective.companion.mischief, mischief);
for (const companion of [null, [], { mischief: 'frequent' }, { mischief: false }])
    assert.equal(validate({ companion }).ok, false);
const companionPatch = settings.merge({ companion: { reactToMusic: false, extension: 42 }, custom: { keep: 7 } },
    { companion: { sleepAfterSeconds: 600, mischief: 'normal' } });
assert.equal(companionPatch.companion.reactToMusic, false);
assert.equal(companionPatch.companion.extension, 42);
assert.equal(companionPatch.custom.keep, 7);
assert.equal(validate(companionPatch).ok, true);
const original = { appearance: { time12h: false, extension: 42 }, extra: { keep: true } };
const next = settings.merge(original, { appearance: { fontScale: 1.2 } });
assert.equal(next.appearance.time12h, false);
assert.equal(next.appearance.extension, 42);
assert.equal(next.extra.keep, true);
assert.equal(next.version, 1);
assert.equal(original.appearance.fontScale, undefined);
assert.equal(validate(next).ok, true);
assert.throws(() => settings.merge(original, JSON.parse('{"__proto__":{"polluted":true}}')));
assert.throws(() => settings.merge(original, { appearance: JSON.parse('{"__proto__":{}}') }));
const schema = settings.schema(context);
assert.deepEqual(Array.from(schema.sections.appearance.barLayout.options), ['split', 'compact']);
assert.deepEqual(Array.from(schema.sections.appearance.barLayout.optionLabels), ['Separada', 'Compacta']);
assert.equal(schema.sections.appearance.barLayout.control, 'choice');
assert.equal(schema.sections.companion.sleepAfterSeconds.integer, true);
assert.deepEqual(Array.from(schema.sections.companion.mischief.options), ['never', 'rare', 'normal']);
assert.equal(schema.sections.appearance.fontScale.minimum, 0.75);
assert.equal(schema.sections.appearance.materialDepth.maximum, 1);
assert.equal(schema.sections.appearance.mediaTransitions.control, 'toggle');
assert.equal(schema.sections.appearance.menuSelectionAnchor.control, 'toggle');
assert.equal(schema.sections.paths.wallpaperDir.default, '/home/test/Wallpapers');
assert.equal(schema.sections.appearance.fontScale.label, 'Tamaño de texto');
assert.equal(schema.sections.appearance.reduceTransparency.control, 'toggle');
assert.deepEqual(Array.from(schema.sections.appearance.reduceTransparency.options), [false, true]);
assert.equal(schema.sections.appearance.reduceMotion.control, 'toggle');
assert.deepEqual(Array.from(schema.sections.appearance.reduceMotion.options), [false, true]);
assert.equal(schema.sections.paths.wallpaperDir.control, 'path');
assert.deepEqual(Array.from(schema.sections.paths.wallpaperDir.acceptedForms), ['absolute', '~', '~/relative']);
for (const [sectionName, sectionFields] of Object.entries(settings.fields)) {
    assert.ok(schema.sections[sectionName], `schema section ${sectionName}`);
    for (const [fieldName, field] of Object.entries(sectionFields)) {
        const exposed = schema.sections[sectionName][fieldName];
        assert.equal(typeof exposed.label, 'string', `${sectionName}.${fieldName} label`);
        assert.equal(typeof exposed.description, 'string', `${sectionName}.${fieldName} description`);
        assert.equal(typeof exposed.control, 'string', `${sectionName}.${fieldName} control`);
        assert.equal(typeof exposed.availability, 'string', `${sectionName}.${fieldName} availability`);
        assert.deepEqual(exposed.default, field.path
            ? (context[field.base] + field.suffix)
            : field.default, `${sectionName}.${fieldName} default`);
        if (field.minimum !== undefined) assert.equal(exposed.minimum, field.minimum);
        if (field.maximum !== undefined) assert.equal(exposed.maximum, field.maximum);
    }
}
const catalog = settings.catalog(context);
assert.equal(catalog.version, settings.version);
assert.ok(catalog.sectionOrder.some(section => section.id === 'companion' && section.label === 'Amalgam'
    && section.description.includes('vidrio líquido')));
assert.equal(catalog.availabilityIsLive, false);
assert.deepEqual(Array.from(catalog.sectionOrder, item => item.id).sort(), Object.keys(settings.fields).sort());
assert.equal(catalog.sectionOrder[0].id, 'activities', 'display order leads with activities');
assert.equal(catalog.requiredModules.length, 1);
assert.equal(catalog.requiredModules[0].id, 'pill');
assert.equal(catalog.requiredModules[0].configurable, false);
assert.deepEqual(Array.from(catalog.optionalModules, item => item.setting), [
    'modules.workspaceRail', 'modules.systemStatus', 'modules.apps',
    'modules.audio', 'modules.network', 'modules.userAvatar', 'modules.battery'
]);
assert.equal(catalog.surfaces.length, 20);
assert.deepEqual(Array.from(catalog.surfaces, item => item.id).sort(),
    fs.readdirSync(__dirname + '/../surfaces').filter(file => file.endsWith('Surface.qml'))
        .map(file => file.slice(0, -11).toLowerCase()).sort(), 'catalog covers every routed surface');
assert.deepEqual(Array.from(catalog.surfaces, item => item.id), [
    'auth', 'calendar', 'clipboard', 'connectivity', 'focus', 'launcher',
    'media', 'mixer', 'notifs', 'overview', 'perf', 'recording', 'session', 'settings', 'capture', 'files', 'shortcuts', 'switcher', 'utils', 'wallpaper'
]);
assert.ok(catalog.surfaces.every(surface => surface.availability === 'routed'
    && Array.isArray(surface.dependsOn) && Array.isArray(surface.optionalDependsOn)));
const capabilityIds = new Set(catalog.capabilities.map(capability => capability.id));
const moduleSettingIds = new Set(catalog.optionalModules.map(module => module.setting));
for (const module of catalog.requiredModules) {
    for (const dependency of module.dependsOn) assert.ok(capabilityIds.has(dependency), `required module dependency ${dependency}`);
}
for (const module of catalog.optionalModules) {
    assert.ok(settings.fields.modules[module.id], `module setting ${module.id}`);
    assert.equal(module.setting, `modules.${module.id}`);
    for (const dependency of module.dependsOn) {
        assert.ok(capabilityIds.has(dependency) || moduleSettingIds.has(dependency), `module dependency ${dependency}`);
    }
    for (const dependency of module.visibleWhen || []) assert.ok(moduleSettingIds.has(dependency), `visibleWhen ${dependency}`);
    if (module.parentModule) assert.ok(catalog.optionalModules.some(parent => parent.id === module.parentModule), `parent module ${module.parentModule}`);
}
for (const surface of catalog.surfaces) {
    for (const dependency of [...surface.dependsOn, ...surface.optionalDependsOn]) {
        assert.ok(capabilityIds.has(dependency), `surface ${surface.id} dependency ${dependency}`);
    }
}
assert.ok(catalog.capabilities.some(capability => capability.id === 'upower.laptopBattery'
    && capability.availability === 'runtime-conditional'));
assert.equal(catalog.sections.companion.mischief.availability, 'inactive');
assert.equal(catalog.sections.appearance.clockSeconds.availability, 'partial');
assert.ok(catalog.optionalModules.find(item => item.id === 'battery').dependsOn.includes('upower.laptopBattery'));
assert.equal(validate({}).effective.paths.userAvatar, '/home/test/.face');
assert.equal(validate({ profile: { displayName: 'Nombre' } }).effective.profile.displayName, 'Nombre');
assert.equal(validate({ profile: { displayName: 123 } }).ok, false);
// A leftover pets section from older files is unknown, preserved and harmless.
assert.equal(validate({ pets: { enabled: true, name: 'Nube' } }).ok, true);
assert.equal(settings.merge({ pets: { legacy: 42 } }, { modules: { audio: false } }).pets.legacy, 42);
assert.equal(validate({ paths: { userAvatar: 'relative.png' } }).ok, false);
for (const key of Object.keys(settings.fields.modules)) {
    assert.equal(validate({}).effective.modules[key], true);
    assert.equal(validate({ modules: { [key]: false } }).effective.modules[key], false);
    assert.equal(validate({ modules: { [key]: 'false' } }).ok, false);
}
assert.equal(validate(settings.merge({ modules: { audio: false } }, { modules: { network: false } })).effective.modules.audio, false);
console.log('PASS: settings defaults, legacy format, validation, paths, patch isolation, extension preservation');
