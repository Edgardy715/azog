const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.join(__dirname, '..');
const overlay = fs.readFileSync(path.join(root, 'windows/BeadOverlay.qml'), 'utf8');
for (const module of ['workspaceModule', 'userModule', 'statusModule', 'mediaModule']) {
  const region = overlay.match(new RegExp(`readonly property bool acceptsInput: sideModules\\.${module}\\.interactive[^}]+`));
  assert.ok(region && region[0].includes(`width: acceptsInput ? sideModules.${module}.width : 0`)
    && region[0].includes(`height: acceptsInput ? sideModules.${module}.height : 0`),
    `${module} must receive pointer input while interactive and release it when hidden`);
}
const views = {
  Auth: 'AuthPromptView', Calendar: 'CalendarView',
  Clipboard: 'ClipboardView', Connectivity: 'ConnectivityView', Focus: 'ActivityView', Launcher: 'LauncherView',
  Media: 'MediaView', Mixer: 'MixerView', Notifs: 'NotifsView', Overview: 'OverviewView', Recording: 'ActivityView',
  Session: 'SessionView', Shortcuts: 'ShortcutExplorer', Utils: 'QuickControlsView', Wallpaper: 'WallpaperView'
};
const surfaces = fs.readdirSync(path.join(root, 'surfaces')).filter(n => n.endsWith('Surface.qml')).map(n => n.slice(0, -11)).sort();
assert.deepEqual(surfaces, [...Object.keys(views), 'Capture', 'Files', 'Perf', 'Settings', 'Switcher'].sort(), 'Every surface must have an audited presentation boundary');
assert.ok(fs.readFileSync(path.join(root, 'surfaces', 'SettingsSurface.qml'), 'utf8').includes('EdotsWindow'),
  'Settings surface hosts the existing Config editor');
// Files hosts the explorer embedded: the host owns the glass and the open/close morph.
assert.ok(/FilesView\s*\{[^}]*embedded: true/.test(fs.readFileSync(path.join(root, 'surfaces', 'FilesSurface.qml'), 'utf8')),
  'Files surface embeds the explorer view');
// Perf hosts the Performance Center: PerfView owns the sampler; its pages only read it via `sampler`.
assert.ok(fs.readFileSync(path.join(root, 'surfaces', 'PerfSurface.qml'), 'utf8').includes('PerfView'),
  'Perf surface hosts the Performance Center view');
for (const page of ['PerfOverviewPage', 'PerfProcessesPage', 'PerfShellPage']) {
  const code = fs.readFileSync(path.join(root, 'components', 'perf', page + '.qml'), 'utf8');
  assert.ok(!/\b(?:Process|PerfSampler)\s*\{/.test(code), page + ' must read the shared sampler, not own one');
}
const forbidden = [
  /\b(?:Players|Cava|Hyprland|WinMap|Apps|AppSearch|Auth|Config|Session|Nmcli|Bluetooth|Pipewire|Notifs|Wallpapers|KeepAwake|Brightness|Recording|FocusSession)\./,
  /\b(?:Process|FileView|StdioCollector|XMLHttpRequest)\s*[{(]/,
  /\b(?:execDetached|openUrlExternally)\s*\(/,
  /\b\w+(?:Controller|Adapter|Session|Data)\s*\{/,
  /\.(?:invoke|lock|unlock|execute)\s*\(/
];
for (const view of new Set([...Object.values(views), 'CaptureView', 'FocusTimerView', 'RecordingView', 'RecordingGlyph', 'FluidRecordingCompanion', 'NotifCardView', 'PillHeaderView', 'PillMorphMotion', 'OverlayInputPolicy', 'CompactMediaStatus'])) {
  const file = path.join(root, 'components', view + '.qml');
  assert.ok(fs.existsSync(file), view + ' is missing');
  const code = fs.readFileSync(file, 'utf8').replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/.*$/gm, '');
  for (const expression of forbidden) assert.ok(!expression.test(code), view + ' crosses its presentation boundary: ' + expression);
}
const switcher = fs.readFileSync(path.join(root, 'surfaces', 'SwitcherSurface.qml'), 'utf8');
for (const expression of forbidden) assert.ok(!expression.test(switcher), 'Switcher crosses its presentation boundary: ' + expression);
console.log('PASS: 20 shell surfaces, settings editor, perf center, activity views, pill header/motion and overlay policy have audited boundaries');
