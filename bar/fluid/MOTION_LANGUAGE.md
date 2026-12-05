# Motion language — Fluid

This document is the visual contract for the Fluid surfaces. It should
guide any new surface, state or integration with the main island.

## Azog docking and side fold (2026-11-18)

At rest, a shared spring moves the glass and the modules between the two
compositions. The clock stays legible along the way. The modules draw
an arc of up to 5·s and the side glass hands over to the capsule material. The
workspace selector follows the same path. A reversal keeps the
position and velocity. The input zones are re-enabled once it settles.

In split, each side folds over its inner edge when a panel opens.
The turn reaches 48°, with 62·s toward the center and 16·s of lift. The silhouette
starts moving before the fade. The exit uses `Motion.standardSmall` and
the return `Motion.emphasized`, with continuous reversal. Settings keeps the
side pieces visible. Reduced motion and `animateChanges=false` resolve
composition changes and module presentation directly.

## Guiding principle

A transition represents **one surface changing state**. Don't animate
independent objects that appear, shrink or fade
to fake that relationship.

## Choreography rules

1. **The origin reacts first.** A drop is born as a bulge inside the
   island's edge; it never appears placed on top of it.
2. **One gesture, one trajectory.** A visible action has one continuous impulse.
   Don't chain approaches, pauses or corrections if a single spring can
   carry the state to its target.
3. **Tension depends on geometry.** The neck connects when the bodies
   touch, stretches and breaks with hysteresis; it is not scheduled on a fixed time.
4. **The exit leaves a residue.** When a neck breaks, a brief
   micro-drop is allowed at the pinch. Don't use decorative particles.
5. **Arrival is capture, not shrinking.** The drop keeps its volume until
   the island's cap covers it. After that the body returns to rest; a circle
   is never visibly animated down to zero size.
6. **No inner seams.** While two bodies are joined, the edges
   and highlights that would reveal overlapping shapes are removed.
7. **Content is not the mass.** Text, controls and artwork keep their own
   legibility; their transition follows the container without deforming.
8. **Always interruptible.** A new target keeps the current position and velocity.
   The reduced motion option must resolve the state directly,
   with no tension effects or residues.

## Current prototype values

- Join: `stretch < 1.02`; break: `stretch >= 1.30`.
- Ejection: slower spring, to show the tension.
- Return: a single return spring. The island starts to wrap around the drop once it gets
  close, `stretch < 1.10`; there is no second approach.

## Media drop tuning (2026-09-26)

- The origin flexes `6 * s` and leaves 32 ms to present the birth before
  separating the drop. That tension isn't added with reduced motion.
- The cover art and the ring are revealed according to the center's position and the neck's
  separation, not through a timer. They are hidden before invading the clock
  on the way back.
- The capture cap reaches `20 * s`; shadow and halo follow its extent.
  The satellite's edges are suppressed while it is joined, to avoid double rings.
- When a return is interrupted, the cap's target is reset to zero,
  keeping the motion's velocities. A residual cap used to
  leave the drop visually stuck to the pill.
- With reduced motion, the exit ends in `companion` and the entry in
  `idle`, with no residual cap.

## Reference points

- [Apple Motion HIG](https://developer.apple.com/design/human-interface-guidelines/motion)
- [Meet Liquid Glass](https://developer.apple.com/videos/play/wwdc2025/219/)
- [Animate with springs](https://developer.apple.com/videos/play/wwdc2023/10158/)
- Fluid visual reference provided for this project.

These sources are criteria for behavior and visual hierarchy. No Apple
code, material or proprietary resources are used.

## Pill and surface changes (2026-09-26)

- Radius and vertical offset use `SmoothedAnimation` with smooth reversal and
  duration `Motion.morph`. Since 2026-10-25, the width and height of surfaces use
  the physical spring from "Materialization" (below); `SmoothedAnimation` remains
  for notifications (existing semantic duration), the workspace notice and
  rest. When retargeted, both keep velocity; neither restarts a Bézier
  curve from rest. Reference: [Qt SmoothedAnimation](https://doc.qt.io/qt-6/qml-qtquick-smoothedanimation.html).
- Workspace notice (2026-11-05): the number is a `ClockReel` (it only rolls from the
  previous value to the new one, upward when it goes up and downward when it goes down; the
  first one appears without rolling). No badge: just the number in `Theme.accent`,
  15·s DemiBold, in a 24·s gap. It enters with opacity and a 0.8→1 scale by
  smoothstep of the width between 55 % and 100 %; it leaves before the gap closes so
  the clock never slides over a digit.
- Refinement 2026-11-15: the number takes a fixed 24·s of content and supports
  two digits. On exit it fades in `Motion.fast` before the gap contracts
  with `Motion.morph`; reopening keeps the current width and opacity. The roll
  uses `Motion.standard` and numeric direction from the displayed value, also
  in bursts. It stops when withdrawn; reduced motion completes the exit.
- Rest continuity 2026-11-15: the body engine and the drop are initialized
  once; the animated width doesn't restart their states. Changing geometry moves
  the base of the expressive springs while keeping offset and velocity, without adding
  any more delay to the layout. The pill's centering accepts fractional positions.
- Content needs room on both axes to be revealed. Between surfaces,
  the outgoing content withdraws in `Motion.fast`, is replaced and reappears;
  the geometry continues its path. A new request replaces the pending
  target and closing cancels that swap.
- Reduced motion resolves the launcher's geometry and close directly;
  it doesn't start light sweeps or notification breathing.
- The blurred background decodes the cover art at a constant 256 px. Never change
  `sourceSize` according to the animated size: it causes reloads during the morph.

## Controls and microinteractions (2026-09-28)

The hit target stays fixed. Only background/content/icon compress; the short
return uses SpringAnimation with its own tokens, independent of the drop engine.
Hover doesn't expand controls universally. Arrows and chevrons indicate direction;
ligature changes overlap exit/entry. ReduceMotion removes travel and
compression. See `docs/INTERACTION_SYSTEM.md` for coverage, tokens and tests.

### Stroke icons (Animate UI reference)

MaterialIcon resolves the existing names to local Lucide geometry and hands the
pieces to AnimatedSymbol. Animating the arc/stem, waves, shackle, bell/clapper
and inner arrow keeps the 24×24 box. A finite sequence on hover/focus/tap,
returning from the current progress on exit; no ornamental loops. A new state
reveals its strokes; reduceMotion and hiding complete immediately. Theme
still owns the color and the control still owns the hit target.

## Content changes (2026-10-04)

Clearing removes content before showing the empty state: ContentMotion shares
opacity/discrete scale/short translation, with no extra shadow and no frames at rest.
Clipboard starts the exit only after the process succeeds; a failure keeps the rows.
AnimatedLabel fades discrete labels and metadata to the latest value,
keeping slider/time numbers as immediate Text. MotionList uses native
add/remove/displaced transitions and ScriptModel keeps identity.
MotionArea confirms activation with a brief wash, without transforming the hit target.
ReduceMotion removes translations/scale and resolves text/geometry; color stays
a soft signal. Hiding stops feedback and pending swaps.

## Revised shared choreography (2026-10-05)

Async loading reveals the content in Motion.standardSmall with a 4·s
translation; the morph keeps control of the available space. PillSurface applies
smoothstep to its exposure, with no extra timer. Successive panel changes
keep the withdrawal in progress and take the last target; going back to the
current one cancels the swap. Reduced motion completes both transitions.

StaggerItem shares a single progress for opacity, scale and 6·s translation, with
smooth reversal, entry Motion.standard and exit Motion.fast. The total delay
is capped at Motion.standardSmall; calendar, workspaces and settings wait for
contentReady. Discrete scales avoid deforming the labels during entry.

The IslaTextField cursor uses native immediate behavior; focus and placeholder
keep accessible transitions. The lockscreen wings depend on the central
expansion, and their bottom media is withdrawn when the login view is shown.

## Shared typing (2026-10-05)

InputCaret leaves position, height, scroll and composition to TextInput.
While typing/navigating it stays solid and moves smoothly from 1.5 to 2 px; at
rest it alternates opacity 1↔0.25 with Motion.hover and the system's
cursorFlashTime cadence. Selection, readOnly, hiding, losing focus or closing stop
the cycle; reduceMotion keeps a solid cursor. There is no horizontal delay,
character animation or copies of the text to paint the cursor.

InputPlaceholder shares the hint between search, Appearance, WiFi, Auth and
lockscreen. It is withdrawn immediately on typing/composing and returns in Motion.fast
when emptied. The floating label keeps font.pixelSize and transforms scale/position
to avoid typographic reflow. Lockscreen uses dots with a 140 ms base entry,
no spin or bounce; deletion ranges are bounded to the model and only numeric
identity is kept.

API reference: https://doc.qt.io/qt-6.10/qml-qtquick-textinput.html#cursorDelegate-prop
Qt positions the delegate according to cursorRectangle; don't assign x/y from another engine.


## Compact composition (2026-10-09)

A central 56 px body brings together workspaces/music/clock/status/profile. The width
adds up the real groups, padding and separations; the clock sits between music
and status, and the whole body stays centered. The drops keep 38 px. The
modules share the outer material and are withdrawn when the morph's real width
leaves no room for the clock. The width available for status reserves the avatar
by lifetime, regardless of its visual exposure. Panels can shrink
the body: exposure uses signed progress for both width and height.
A notification's return restores the full rest width. Dense composition adjusted to the user's reference; tests and limits in TASK_STATE.md.


### Two compositions and integrated music (2026-10-09)

barLayout compact keeps music inside the body (cover, bounded summary,
visualizer, no transport buttons); split keeps the side pieces and the drop. Both use the same
services and MediaSurface. Changing the layout keeps the open route; the vertical
reserve follows the composition. The host defers unloading after evaluating the morph
progress, so destroying a surface doesn't change its height inside the binding.
Reopening cancels that unload by checking the current state.


### Compact finish proposal (2026-10-09)
Natural metadata width, 36 cover without ring, and 13/11 title/artist. Integrated
workspace selection, dimmer, 28 px with no shadow; split keeps its design.
When the width is insufficient, the cover stays accessible with no title fragment. A proposal
pending the user's assessment, not an approved design.


### Transitions with active surfaces and Settings origin (2026-10-09)
At rest, the compact/split docking takes the launcher's progressive
acceleration: it limits the impulse, leaves braking free and keeps velocity
when reversing. The side modules draw a low arc and the pill's outline
carries its own progress, derived from the same spring. When joining, the outline
widens as the modules approach; when separating, it pulls in while
they leave. The side input zones are enabled once it settles.
The docking starts when its exit condition is met and ends when the
spring and the pill settle. The glass is drawn directly during docking
and resumes its cache once the geometry is still again.

If an active surface prevents docking, the content withdrawal, the mode
change and the reveal are kept for when
the geometry settles. Wait for media absorption even if Escape changes
the route during the withdrawal; the navigation state is kept. The launcher/auth
clock is also withdrawn before the commit. A reversal retargets from
the current state and reduceMotion resolves without waiting.
Settings is born at the center of the pill and travels to the screen center;
the bridge and absorption share that axis. It doesn't inherit capture from the right edge.

### Settings and music context (2026-10-11)
Settings keeps the music drop in split and the rest summary in compact.
It doesn't need to absorb media before opening. When leaving for another card, it finishes
its absorption with the pill at rest before unfolding the destination; reopening retargets
the same companion. Reduced motion resolves directly. Auth has immediate
priority and is drawn above the return. Calendar integrates a fixed music
summary under the weather and absorbs the external drop when it unfolds, avoiding
duplicating the context. Its summary opens the media surface.

### Icons and alternative navigation (2026-10-11)
The icon gesture combines the control's hover and engagement: focus via Tab and
semantic selection via arrows get the same finite response. MotionButton
includes highlighted in InteractionMotion.focused; Session binds its selection
to highlighted. Local hover bindings don't exclude the control's focus.
Reduced motion and disabled controls keep their existing limits.


## Ejection and capture continuity (2026-10-12)

FluidCompanion integrates the damped spring with its exact solution and the real
frame time, keeping the existing parameters and velocities. Rest
requires settled position and velocity; reopening during absorption retargets
without restarting the birth. Turning on reduceMotion during the trip resolves the target.

The neck is pinched by smoothstep between stretch 1.02 and 1.30 down to zero thickness;
on return it is born at 1.30 and grows toward 1.02. The edge/highlight of both bodies follow
that same progress. The neck is GPU (`FluidNeck`, `shaders/fluid_neck.frag`):
smin union of the two rounded-box SDFs (k=neckBlend, 32→10·s depending on
the waist), painted only outside both bodies and clipped to the exact convex
hull of both rounded boxes (ternary search over the interpolation); smin doesn't
inflate convex sides, doesn't square off the end with the drop inside, and a wide
centered card gets a meniscus across the full width of the pill, not a column. Each
end of the neck carries its body's glass (alpha by readingExposure,
gradient and accent band) and blends by d1/(d1+d2). While the drop overlaps
the receiving body (joined, or in birth/separation/return/absorption, not
settled), `fluid_cut.frag` clips that part with the same SDF. Adjacent AA
edges compensate the neighbor's alpha, x=(1-c)/(1-c·a): no double glass and no
background line. The drop's halo, edge and highlight turn off in the 7·s before
contact (edgeClearance), so the clip layer never cuts them. No
CurveRenderer or CPU tessellation; FluidMetaballBridge remains only for FluidDemo.
Hiding requires containment in the whole capsule with a tolerance of 0.08·s.
Water path (PillBody/`body.frag`, no convex hull): the smin radius of the
drop-body union is multiplied by `sinkFade` = smoothstep(0.15→0.65, stretch), so
as the drop sinks it loses the k/4 bulge and hiding doesn't change pixels
(before: a ~8 px lemon shape, 90 ms still, and a jump when hiding). The notification
card (`expandedContentDelay` 0.6) turns the text off at ~44 % of its size, not
at a tiny scale inside the drop.

Regression: companion-continuity, absorption, centered/session/settings-companion.
Native screenshots and measurement limits: shell-smooth report from 2026-10-12.

### Settings: loading and contraction without reflow (2026-10-12)
The retained editor is prepared asynchronously at rest; only a Ready
instance is exposed. It keeps its card size and a uniform scale inside the
clip during the morph: the controls don't rearrange rows per frame.
Card radius is limited to 24·s and to half a dimension, without inflating corners
mid-absorption. The spring and the retarget keep their timings/velocities.
The scaled content follows the size down to fraction 0.06 (full exposure
at 0.70), avoiding an empty rectangle during most of the contraction.
Surfaces that do dynamic layout keep their previous 0.45–0.80 window.


## Centered panel capture (2026-10-12)

(Superseded 2026-10-22, see "Budding and gathering".) The editor used to return as a capsule
inscribed in the receiving pill. Follow the derived width and height
when the layout changes, without restarting velocities. On contact, clip from the module
the region received by the pill; stacking translucent glass doesn't hide that content.
The clip is active only during a joined return and is removed when retargeting.

## Lock screen: readability and composition cost (2026-10-13)

The status pill becomes a centered login card with no wings.
The content waits for enough space; error, success, withdrawal and reversal
keep the existing engine. Idle music accompanies the clock; when typing
it is withdrawn and only reappears below the login when it fits whole.
The background uses the image and a static veil: don't animate full-screen blur
or resample the wallpaper under each card. LockGlass keeps
PillMaterial as the single material; typography from Theme and date in Spanish.
Reduced motion resolves geometry and removes the rejection recoil.
Tests: bar/lockscreen-entrance-regression.qml and bar/lockscreen-motion-regression.qml; they don't replace real PAM or physical tests.

## Material and media swap (2026-10-17)

The material depth adds a fixed directional light and faint interior absorption;
it doesn't follow the pointer. materialDepth controls intensity and zero removes both. The
layers follow edgeExposure so no seams are drawn when joining or absorbing bodies.

ArtworkImage keeps the outgoing cover until the new one decodes. The panel and
its ambient share a load and progress barrier, with fixed decodes of 416·s and 256 px.
The owner lives in each layout's composition and keeps the URLs during the
panel's withdrawal. Fast requests finish the fade in progress and take the
last pending one. An error or empty source removes the stale art. Hiding,
mediaTransitions disabled and reduced motion resolve without animation.

Discrete metadata fades two glyph layers, without blur or stretching.
The expanded title reserves two full lines, rounded up so as not to
clip the second one by fractions of the font metrics. Don't animate width
or use this component for the clock, sliders or continuous times.

## Ambient and music lyrics (2026-10-17)

The media ambient blurs a 192×128 field before enlarging, with a fixed
256 px decode and the same fade clock as the cover. Its slow drift keeps phase when
paused; it only advances with playback and a settled/visible panel. Reduced motion and
mediaTransitions disabled freeze it; the composition hands the state to the sheet.

The lyrics center the logical viewport and compensate the per-row offset:
delay by distance capped at 80 ms and settling with Motion.standardLarge. Retarget
starts from the current offset; manual navigation, hiding and reduced motion clear offsets.
Jumps larger than 85 % of the viewport resolve directly. Fixed metrics, emphasis
by color/discrete scale, and seek only with synced time/real capability.
The main button changes from a circle to 17·s corners on play, without spinning the icon;
cover paused 0.94→playing 1. Boxes and hit targets stay stable.

### Redesigned player (2026-10-17, replaces the previous finish)

The user prefers filled Material Rounded icons and Swiftify shapes over Lucide
for this player. MediaTransportButton/MediaSymbol limit that choice to
media: local glyphs with native rasterization, a stable native hit target, and a
sinusoidal main shape from 5→9 lobes (500 ms via Motion). A 16°/s spin keeps phase and only
advances during visible/enabled playback with mediaMotionAllowed; reduced/hidden
stop it. The symbol doesn't rotate. Circular cover with real radial CAVA while music plays;
16:9 preview for general sources. Background alpha 0.32; it adds no material engine.
Natural-height metadata lives in a stable outer space: transport/timeline
don't shift between one and two lines. Lyrics coexist next to the cover, without duplicating
the surface. Details/tests: docs/swiftify-2026-10-17/redesign/REPORT.md.

### Response and tracking tuning (2026-10-17)

The approved design stays. Expanded spectrum with 48 radii 3.5·s with a 3→31·s travel
and local perceptual signal compression; silence stays still and compact CAVA
keeps its treatment. Active lyrics emit from glyphs with accent and interruptible
emphasis; on reopening they resume the current position and manual navigation yields to
tracking after 3.2 s at rest. Don't introduce time offsets without evidence.

SwiftMediaTimeline replaces only the panel's bar: stroke 4→6·s on interaction,
34·s wave and amplitude 1.6→2.4·s; phase travels one wave/1.6 s. A 4×18·s handle appears on
hover/focus/drag, with a dimmed, separate tail. Time comes from MediaSession; the visual
clock only moves phase. Hidden/reduced/drag stop the phase; pause flattens the wave.
Validation and limits: docs/swiftify-2026-10-17/refinement/REPORT.md.

### Accuracy and inner emission (2026-10-18)

The bar doesn't interpolate MediaSession's progress a second time: it paints its current
value immediately, including seek/track change. The wave and hover keep
their animations and the phase follows real time; don't use a cosmetic reset that
competes with MPRIS. Drags are canceled when duration/visibility/activity is lost.

The main button keeps the approved shape/spin and shares musicAccent; the symbol is
white/black depending on the luminance of the effective fill. The surface emits radial
inner light from the disc, dimmer when paused, with no outer edge or extra loop.
The palette cancels stale jobs and retries failures a finite number of times.

### Small CAVA and compact ring (2026-10-18)

CompactMediaStatus receives MediaSession's progress from the composition and hands it
to the cover ring. The shared small CAVA emits neon with the music accent
and real energy over a single layer of the five bars; no extra clock
or change of heights/axis. Pause, missing signal, hiding and reduced motion
turn off the layer. The existing clip keeps the separation from the cover.

### Track change at rest (2026-10-18)

At the user's request, the compact/split rest covers accompany title/artist
changes with a discrete compression (max 7 %; Motion.press impulse and
Motion.standardSmall response from the current value). It doesn't transform the ring or hit
target; the same album cover also receives the signal. A new cover keeps the existing
decoding/fade and enters 4·s from below, over the retained image.
Metadata fades with a 4·s exit/entry translation in Motion.standardSmall.
ArtworkImage/CrossfadeLabel have a default offset of 0; the rest opt-in
doesn't change the panel, calendar, overview or backgrounds. Expanded, hidden, reduced and
mediaTransitions disabled cancel the compression; reopening doesn't repeat old
changes. MPRIS progress isn't animated and no continuous clock is added.

## Semantic response and companion (2026-10-21)

Reception is expressed through a finite radial wash inside PillMaterial,
with Theme/Matugen color, without moving or stretching text. The pulse follows real
service confirmations; clicks don't equal success. Consecutive events during
a wave are grouped without resetting the radius. Hidden/reduced end the effect.

The original companion next to the clock looks inside the pill and changes expression
by activity/result. It blinks only on interaction with a cooldown, with no idle loop
or global cursor reading. Reduced motion removes gaze, blink and travel;
the activity keeps its text. appearance.personality turns it off. Loading is a compact
notice without opening/focus; ordinary info doesn't interrupt active surfaces.

The Shelf request was withdrawn: this grammar is applied to existing surfaces.
Evidence: docs/personality-2026-10-21/REPORT.md; personality/focus and
notification fixtures, plus compact/motion. It doesn't replace earlier Fluid contracts.

### Tuning after user assessment (2026-10-21)

The previous pulse was too intense. Reception becomes a faint light
bounded to the bottom edge, with no expanding ring and no invasion of the whole panel. Sinusoidal
entry and exit. The eyes' hover shows no tooltip: local light and
expression accompany the control's press, with visible focus and a fixed target.

### The companion (Iris) — removed (2026-11-09)

Iris, its memory, the perch and the visits were removed from the shell; the island's face is the Amalgam body. The history is in `docs/iris-*` and in git.

### Recording and activities (2026-10-21)

Focus and recording share a surface through a finite tab change. The recording
button turns the disc into stop; the confirmed state drives the pill.
REC is a stable mark, with no continuous blinking. Pause and disconnection are distinguished
without relying only on color. Cancelable countdown when leaving the panel; a real
recording continues. Reduced motion completes the transformations without travel.
The initial OBS implementation was replaced by direct GPU capture. Don't
fake progress or claim saved/stopped before the recorder finishes.
No helper process with the controls closed and no capture; no continuous
decorative animation. The microphone is enabled explicitly and the encoder doesn't fall back to CPU.

Recording tuning after assessment (2026-10-21): the lead button becomes an
action bar; radius and symbol keep a finite morph. Time/status together and
grouped audio persist during capture, without reordering the panel at start.
It doesn't alter the service or the pill. Visual proposal pending the user's approval.

### Left recording drop (2026-10-21)

Recording.engaged is presented in the left drop with the shared engine; music
stays on the right. Data through properties, same service clock. Never duplicate
REC in the drop and the header: recordingDetached lasts until full
absorption. If there is no room or session/settings occupy that side, go back to the
header. Session waits before leaving. In compact, the vertical center matches the bar; compactY keeps
bodyY by default for other drops. Text is revealed when it fits and withdrawn
when contracting. Input follows the real visualX/yPos, with no focus/modality at rest.

## Budding and gathering of cards (2026-10-22)

An expanded card (settings, session) is born as a round bud separate from the
pill and only blooms after pinching the neck; when closing it gathers back into that bud,
already without content, and becomes round again: never a card or a capsule the width
of the pill joined by the neck (it reads as a block or a trapezoid). Corners above
24 only on an empty blob; with content >0.25, 24. docs/drop-gather-2026-10-22/.

## Coherent microinteractions (2026-10-23)

- Selection: a single shared indicator that slides (launcher, calendar,
  overview) instead of per-cell rings that appear and disappear. Retarget with
  SmoothedAnimation; it jumps without traveling when the context changes (month, group).
- Side pagination (month, desktop group): a short shift in the
  direction of the change (18–28 px) plus a slight fade; nothing under reduceMotion.
  Repeaters with fixed slots so delegates and captures aren't rebuilt.
- Text: AnimatedLabel/CrossfadeLabel only for discrete changes (counters,
  titles, states); never for text that changes with every key. Constant font
  weight: emphasis is animated with color, not with a jump in thickness.
- Rejection: ErrorShake (damped oscillation, Motion.standardLarge) on lock
  and authentication. No shaking under reduceMotion.
- Gestures: the notification history cards follow the finger with no
  smoothing, close at 35 % of the width or a fast flick, and return with a
  soft OutBack; the close button appears on hover/focus.
- Keyboard lists: MotionList.revealIndex slides contentY to the row instead
  of jumping with positionViewAtIndex.
- Sheets: don't repeat with a Behavior a value its source already smooths
  (ContentMotion, shownValue) nor fade in Component.onCompleted what already arrives
  with its surface.

## Liquid surfaces (2026-10-23)

- An active state doesn't switch on: it spills. `LiquidFill` is born with the shape of the
  control's icon and extends (width before height) to the container; the
  text changes ink only once the liquid already covers it (`covered`).
- A selection doesn't slide rigidly: `LiquidSelection` advances the destination
  edge (~180 ms) and lets the trailing one catch up (~380 ms), so it stretches
  while traveling and gathers on arrival. Interrupting retargets each edge from where it is.
- Switches and sliders share the rule: the button elongates toward its
  destination; the slider's fill is a drop at 0 % and forms a meniscus when dragged.
- The liquid has volume (lighter on top, thin meniscus); cards are separated
  by tone, with no outline.
- Everything depends on `appearance.liquidSurfaces` (classic untouched when false) and the
  amount of accent on `appearance.stateIntensity`; reduceMotion places it without animating.
- The active ink `Theme.stateContent` considers normal/lit fill over
  both faces of the card. It prefers semantic ink with 4.5 contrast and, if that
  isn't reached, maximizes the worst contrast among semantic candidates, black and white.
  It doesn't guarantee 4.5 for every intensity or background; measurements and limits in
  `docs/design-accessibility-2026-10-26/REPORT.md`.
- `appearance.reduceTransparency` forces `Flags.glassAlpha=1` for the shared
  materials, without overwriting the saved opacity or changing motion.
  When turned off it returns to `Config.appearance.glassAlpha`.

## Materialization of surfaces (2026-10-25)

The user's current request (opening and closing didn't feel premium) takes precedence over
September's removal of the "simulated overshoot curve": that was a
Bézier curve with a fixed bounce; this is a retargetable physical spring that keeps
velocity. The bounces are not extended to other elements.

**Geometry** (`PillMorphMotion`, tokens in `Motion.surfaceSpring`). Width and height
integrate `a = -w²e - 2·z·w·v` in 1/240 s substeps with `FrameAnimation` (it only
runs while not settled; `step(dt)` is deterministic for tests).
Late frames recover the elapsed time in those substeps, without
slowing the animation by discarding time. A suspension is limited to 2 s
normalized by `motionScale` (maximum 480 substeps); it is published once per frame.
Beyond the target the spring stiffens (`omegaFar`, `zetaFar`, soft blend in
`band` x travel): it overshoots ~3 % and settles in ~600 ms, which a constant zeta
can't achieve (it needs ~1 s). Velocity is continuous; only the acceleration changes.
- `open` (rest or another surface -> surface): width w 9.0 / z 0.60; height w 7.8 / z 0.60
  (90 % ~40 ms after the width). Overshoot 2.7-3.0 %, 90 % at 258/300 ms,
  settled (< 0.5 px) at 604/638 ms.
- `resize` (same surface with `contentHeld`, e.g. launcher results):
  w 15 / z 1, no oscillation.
- `close` (target = rest): width w 17 / z 1 (no undershoot); height w 17 / z 0.85
  (recoil < 0.5 %). `closeness` is one-sided: overshooting counts as arrived, so
  the rest content doesn't dim because of the recoil.
- The type is decided on the first step after the retarget, when targets and surface
  state have already been evaluated (handler order isn't reliable). An A->B uses
  `open`; a mid-flight retarget keeps position and velocity.
- Notifications, the workspace notice and reduced motion do NOT use the spring (same
  route and durations as before). `springOn` depends on the height, not the width, so
  the workspace notice (width only) doesn't hijack the spring.
- The radius doesn't overshoot. The spring ignores `Motion.morph`; it scales with `Flags.motionScale`.

**Content** (`PillSurfaceHost`). p = `morphCloseness` x `loadReveal` x `returnFade`.
Entry: scale 0.94 -> 1 (top origin), `MultiEffect` blur (0.6 x
`blurMax` -> 0) and 6·s px downward -> 0. The layer only exists while p < 1 or
there is a swap; at rest there is no layer (scale exactly 1). A->B: the outgoing one
withdraws at scale 0.97 with blur and fade (`Motion.fast`); the incoming one
materializes. Close: the content leaves between 90 % and 60 % of the growth
(before: 80 %-45 % when opening), without lengthening the close; the launcher's phase 2 withdraws
with `returnFade` (`Motion.fast`) instead of being cut. Rest content: comes back
with scale 0.96 -> 1 tied to the same fade. Large surfaces (> 480000 px² at
scale 1: wallpaper, settings) cap `blurMax` at 14. Reduced motion: no
scale, layer or blur.

The launcher requests focus when the search field loads, without waiting for settling or
`Motion.morph`. Retries only act while it is open and not closing;
closing or unloading it releases focus. Useful input and the visual tail are validated
separately (`launcher-focus-regression.qml`).
# Input and desktop integration · 2026-10-26

Fullscreen immediately invalidates the route, the pending docking and the keyboard
capture of that monitor; the pill and drops keep their shared visual withdrawal.
The launcher's animated close releases the keyboard from the first stretch.
Application/workspace actions are scheduled outside the panel's unloadable context;
Escape respects search and local popups first. Don't add a second morph
wait to run or focus the application.

## Swallowing drops (2026-11-05)
- A drop never slows down next to the pill: it reaches the edge with speed. No pause or final smoothing is added.
- The side ones (session, song) join like water, never like a disc sliding inside the pill:
  1. The pill's end stretches toward the drop before contact (`captureExtra` 12·s).
  2. On touching, a neck opens with speed (`neckSpring.kick`); the drop aims at the pill's cap, not its interior.
  3. Once covered (`draining`), the end remains as a small bulb that relaxes: the edge withdraws, the drop shrinks to 60 % and the neck drops to 0.
  4. It is only hidden when the smin union is less than 0.35·s, so no pixel jumps.
  - The side union radius is capped at 14·s (`drainBlend`). With the pill's radius the end swells too much.
- A card that falls onto the pill (notification, settings) narrows first (width and x faster than height and y), so it arrives as a drop and not as a wide slab that forms a mushroom when joining.
- An already sunken drop is hidden even if it is still contracting; waiting for the full contraction leaves a visible lump.
- Tall body (notifications, mixer…): the side drop doesn't "return" to a disc as tall as the body (it never covered it and stayed in `retornando`, blocking the layout change). It is swallowed through the top corner of the end: `returnH` bounded and `returnY` on the cap line.
- Surfaces that cover the top row (launcher, wallpaper, overview, calendar): the media drop melts into the pill first (`mediaDockPendingSurface`) and buds out again on close; the body doesn't cover it abruptly.

### Quicksilver: controls and player (2026-11-06, replaces Swiftify/Material)

User request: Bead's controls and media looked like Material You;
they want their own identity (refs Squish Switch, Rubber Segment, Wake Slider).
Language: a sunken channel (`kit/MercuryChannel`) where the mercury runs and a chrome
bead (`kit/MercuryBead`) that is what you touch; the accent enters saturated as a
cinnabar thread or tint of the bead, never as a tonal fill.
- Switch: a 20 bead that stretches toward the destination and squashes on press; accent
  thread behind. Slider: a thread with a trail (spring only while dragging) and a bead
  that squashes on press. Segmented: an elevated glass pill with a dot-bead.
- Main play: a mercury bead tinted with the cover color (a circle when
  paused; when playing it breathes with two waves cos(2t)/cos(3t) at 40°/s, without spinning).
  `primaryInk` is computed over the silver body. Secondary active
  (shuffle/repeat): a dot-bead under the glyph, with no tonal container.
- Timeline: sunken channel + tinted mercury thread + head bead 9→14·s when
  pointed at. The phase (wavelength/1.6 s) moves reflections along the thread; pause,
  hidden and reduced turn them off. No wave, no gaps, no bar handle.

### Playback bar: Silueta and Oleaje (2026-11-27, replaces the Quicksilver thread)

User request: the previous bar felt flat. After two rounds of
prototypes they chose two styles, selectable in Settings → Personalización
(`appearance.mediaTimelineStyle`, default `silhouette`):
- **Silueta** (silhouette): a single line draws the shape of the song (shader
  `silhouette-timeline.frag`, real distance to the sampled curve). What has
  played flows toward the head (1.2 cycles/s) and pulses with the bass next to
  it; what remains stays still and dim. Pause pulls the amplitude back to 0.45
  with a slightly lively spring. The head is a 3×30·s capsule.
- **Oleaje** (swell): what remains is dots that turn into bars as the
  head passes; a crest leads. Each bass hit sends a wave backward;
  releasing a drag, one to each side. Bars with an underdamped spring.
- Both: a magnifier under the pointer (or the head while dragging) that pushes aside and enlarges
  what is around it without taking it off the track, and a bubble with the time.
- The shape comes from `TimelinePrint.js`: what has already played is drawn with the
  real energy from CAVA; what hasn't, with a stable fingerprint of the title. It is forgotten after
  24 songs.
- Logical progress stays exact; only the visual head flows on jumps.
  Hidden, reduced or without `mediaTransitions`, it resolves without magnifier, waves or springs.
  The focus ring only appears when arriving with the keyboard.
