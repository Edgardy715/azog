# Body · engine and composition

An engine with no content or media services. `BodyEngine` receives geometry,
mood, time, pointer, music and reduced motion; it publishes pill, bud and light.
`BodyShader` receives that data and the Theme colors from the composition.
`PillBody` connects it to the production pill. With `appearance.waterBody=false`
(default) it keeps the idle handoff to the Phase 3 material. With `true`,
`body.frag` receives geometry and decorations from all the surfaces; `PillMaterial`
unloads its decorations. Morph, content and input remain owned by the pill.
W3 adds drops and necks; W4 adds artwork, reception and accent.

Geometry is in logical pixels, origin at the top left. It reserves 90 ×
`designScale` of margin per side for aura/shadow, so they are not clipped.
`designScale` and `fusionRadius` correspond to S and K in the HTML (QML requires lowercase).
`wallOrigin` is the surface origin on screen; `screenSize` defines
the centered cover. An empty `wallpaperSource` uses Theme's procedural background.
`beatEnvelope: -1` uses 104 bpm; 0..1 replaces that clock.
`manualStep` allows deterministic tests without starting the clocks.
Breathing uses a 33 ms Timer at rest; active=false/reduceMotion stop it.
When inactive it doesn't integrate on geometry/pointer changes either; manualStep allows
explicit refreshes in fixtures. `outsideOpacity` keeps aura/shadow in demos;
PillBody uses 0 for the aura; in water the shadow has its own exposure
and a maximum alpha of 0.14, below the compositor's ignore_alpha=0.15.
Software rendering or a shader error falls back to the existing material.

From the project root:
```sh
(cd bar/body/shaders && /usr/lib/qt6/bin/qsb --qt6 -o body.frag.qsb body.frag)
quickshell -p bar/body-demo.qml
node bar/tests/body-brain.cjs
ISLA_CONFIG=/tmp/isla-body-test.json QT_QPA_PLATFORM=offscreen quickshell -p bar/body-regression.qml
ISLA_CONFIG=/tmp/isla-body-test-gl.json QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl quickshell -p bar/body-regression.qml
/usr/lib/qt6/bin/qmllint bar/body/*.qml bar/body-demo.qml bar/body-regression.qml
```
Restart the demo after recompiling: reload doesn't invalidate the qsb cache.
Offscreen software skips shader compilation; OpenGL/Wayland do check it.
Offscreen is not a substitute for visual QA on Wayland.

Keys: 1–5 mood, ←/→ time, N local time, M music, B breathing,
R reduced motion, Esc quit; a click activates the keyboard.
For reproducible screenshots, `ISLA_BODY_TEST=1` enables the `scene` IPC on
`body-<monitor>`: mood, time, music and right-hand attention. It doesn't move the real cursor.

Phase 2: drag `captura.png`; G releases/calls the drop and D returns the file.
Inputs: `dropCommand`, `itemPos`, `itemDragging`, `dropTarget`; signal `itemReleased`.
Tests: `node bar/tests/body-drop.cjs` and `quickshell -p bar/body-drop-regression.qml`
(use the offscreen environments above). Screenshots/limits in
`docs/cuerpo-fase2-2026-10-30/REPORT.md`. Real files and the minimal layer: Phase 4.

Stored file: BodyMessenger publishes `dock` (x, y, radius) and hover/press
states; PillBody draws it as a docked drop in the same SDF (it buds
from the bottom edge and is absorbed with `exposure`). There is no separate chip.
`storedWidens` widens the core when a file is stored (demo); PillBody turns it off.
`colBase` is the glass at rest; PillBody uses Theme.cardBot with the light theme.

Integration: `bar/body-pill-regression.qml` checks material handoff,
interruptions, compact/split, scale, inactivity and accessibility. Use RHI or
Wayland; software only checks the fallback. Report: `docs/cuerpo-fase3-2026-10-30/REPORT.md`.


## Water W1 · opt-in

`appearance.waterBody` doesn't depend on personality/liquidSurfaces: those only
enable expressive idle behavior. `exposure` is 1 while running, with a supported backend,
no error and no reduceTransparency; it has no Behavior and no compensated alpha. The shader
still follows liveHeight, radius and left/right capture with no other geometric spring.
At rest it keeps bounded breathing and tilt. A presence SpringValue
(Motion.strokeSpring.lift) removes those offsets, the bulge and the drop when a
surface opens; it keeps position and velocity when reversing. It doesn't animate layout geometry.
The radius and the fusion of the file neck are removed together so no swelling is left behind.

`reading` reproduces bodyAlpha and the 0/.46/1 stops of the material's cardTop/cardBot.
The interior `d < -11*s` returns that premultiplied tint with dithering before normals,
lens and wallpaper. The edge respects edgeExposure/suppressEdge; the reception,
sweep, notification and artwork decorations
stayed in the wrapper in W1; W4 brings them into the field (contract updated below).
Software, an error or reduceTransparency fall back to the full material, with no
FBO shadow from the material while the shader is active.

Cache: during motion the ShaderEffect draws directly, with no layer.
With the cache enabled, BodyShader gathers its render parameters (shader
state, theme, geometry, origin and opacity included). Every change resets the
counter; six consecutive frames with no changes freeze a ShaderEffectSource
with live:false. Its origin and extent are aligned to the physical pixel, with smooth:true.
While things change, sourceItem is null; no FBO is resized per frame.
FrameAnimation stops requesting frames once it settles. With the cache disabled,
renderInputs is null and the array is not built. Active breathing disables
the cache continuously: it doesn't toggle with the 33 ms Timer. The `contenta` mood and other
moods in motion don't enable the layer either. When inputs change the
source is shown; once settled it is captured once. The legacy branch doesn't connect the capture.
This needs an RHI check of invalidation, alignment and cost; no GPU
saving has been measured in this environment.

The water dithering is spatial, with no fract(time). sleepWhenStill makes a still
pointer or a fixed external beat stop requesting frames once settled; synthetic music,
the `contenta` mood and explicit breathing still follow their clocks. running=false and
reduceMotion stop the clocks; reduceMotion resolves the springs to their targets.
Fullscreen/lock depend on the composition removing running; integration
with the real session has not been tested.

Water shadow: SDF offset by 7*s, alpha min(shadowA,0.14)*shadowExposure,
with shadowExposure=reading*edgeExposure (zero at rest; also zero during auth).
It is independent of outsideOpacity=0: the aura stays off. The 90*s margin
keeps room for the shadow. The alpha limit is meant to avoid the second
blur plate; there is a pixel check in the fixture, still to be run
with RHI, and Wayland screenshots are pending. Report and baseline: docs/agua-w1-2026-10-31/.
Don't enable by default before QA.

## Water W3 · drops and necks

The composition connects five `FluidCompanion` items (media, session, settings, recording
and notification) to `PillBody`. Each publishes `fieldBox` (center and half-axes in
body coordinates) and `fieldShape` (radius and fusion in logical pixels).
`body.frag` merges their rounded boxes into the existing field before computing
fill, normals, light, edge and shadow. That is five fixed inputs, with no new loop.
The domain includes all the boxes and the 90*s margin; pill, bud and stored
file are moved to the same origin. The outer edge of the field stays
exposed even when the drop is joined; there is no inner edge to hide.

The neck keeps FluidCompanion's hysteresis thresholds. Its fusion follows
`Motion.strokeSpring.lift`, integrated from the drop's existing FrameAnimation;
retargeting keeps value and velocity. Its position, capture, size and phase
springs don't change. `manualStep` lets you check interruptions without a clock.
Once settled, both integrators stop; the ten inputs also invalidate the W1
cache, which waits for six still frames and captures a single live:false texture.
The drop's clipping layer is not enabled on this path.

With a renderer available, the drop's `PillMaterial` and `FluidNeck` are not loaded.
Software, a shader error, waterBody=false, reduceTransparency, reduceMotion or
Messenger bring back both Loaders with their previous bindings. The content and
its controls stay in the drop; ambient art and reception, previously hosted in
its PillMaterial, move into the field in W4. The FluidNeck fallback is not modified.

`bar/water-drop-regression.qml` checks Loader, hysteresis, continuity when
reversing, left/right/centered coordinates, bud, stillness and fallback.
Its RHI branch captures a row that crosses the neck and requires adjacent
luminance variation <=32/255 (dithering included), plus cache and invalidation.
In this environment that branch doesn't create an OpenGL context: continuous pixels, shadow/light
and GPU cost remain **unverified**. Reversing adds no instant jump;
normal travel at 60 Hz can exceed 1 px/frame. This is not equivalent to a test
of jumps <=1 px between rendered images. Evidence and commands:
`docs/agua-w3-2026-10-31/REPORT.md`. Wayland QA is still pending.


## Water W4 · decorations in the field

`PillMaterial.shaderActive` unloads the whole decorations Loader. No instances of
MediaAmbient, ReceptionPulse, halo, stripe, veil or tint remain under the
shader. The composition sends artwork, shared transition, accent, awake state,
notification breathing and epoch to `PillBody`; Fluid reception is routed to the
body with the drop's box. Media takes slot 0; its ambient follows the
outgoing content during close and reversal. The cover and the controls remain content.

`body.frag` blends two images of up to 256 px, following the slot/blend of the existing
ArtworkImage clock. Five fixed samples per image produce an ambient with a veil
and a soft mask; there is no decorative FastBlur/FBO and no perpetual ambient motion.
Images are not sampled outside the body or the mask. The accent, reception
and sweep modify the tint before the light; the single edge uses the normal and
the distance of the joined SDF, with no inner rectangular outline. Each image's
aspect ratio is sent as a uniform compatible with ESSL 100. URLs, load states,
aspect ratios and blend invalidate the capture, even if the second image loads late.

Reception and sweep use `Motion.strokeSpring.wave` and `.tide`, manualStep=true,
keeping position/velocity when another impulse or target arrives. They are integrated by the
existing settling FrameAnimation in BodyShader; no clock or frame
loop is added. The sweep ends on an integer (zero intensity at the wrap).
After settling that clock stops; the layer stays off and the W1 live:false
capture is updated once. The artwork doesn't keep frames running at rest.

Software, a shader error, waterBody=false, reduceTransparency and reduceMotion
bring back the previous material's Loaders. When water is turned off the springs
resolve to their targets. Geometry, layout springs and their timings are unchanged.
`bar/water-decor-regression.qml` checks instances, wiring, close/reversal,
springs, rest and fallback. Its RHI branch checks the pixel change per cover and
a real shader failure; neck continuity stays in water-drop.
In this environment RHI doesn't create a context: pixels and GPU cost are **unverified**.
Report: `docs/agua-w4-2026-10-31/REPORT.md`. Wayland QA pending.

## Living material · the water responds to content

Pure rules in `WaterReactive.js`; `PillBody` feeds them and `body.frag` draws them (uniforms at the
end of the block: `tintFrom/tintTo/tintCross/tintPresence`, `rippleT/rippleAmp/rippleOrigin`, `bassGain`).
- Tint: color from `MediaPalette.extracted`, mix <= 12 % with a guard (text contrast >= min(current, 7)
  over cardTop/cardBot). Track change: `SpringValue tintCross` (token `level`), no timer.
  Pause: `tintPresence` returns to 0 in 1.2 s.
- Ripple: `PillBody.adjust(kind, value, muted)` from the volume/brightness OSDs; amplitude = min(1, 10·|delta|),
  450 ms, a single ring (restarts from the visible amplitude).
- Bass: `Cava.bass` (band 0..6) -> 40/220 ms envelope integrated in `advanceDecor` -> `bassGain` (1..1.08)
  on the specular highlight only. Setting `appearance.waterReactsToMusic`.
- Everything hangs off `waterActive`: waterBody off, shader in error, software or reduceMotion = no ripple,
  bass or animated tint. Frames are only requested while there is data (`bassMoving`), a spring or a ring.
