pragma Singleton
import QtQuick
import Quickshell

/** Semantic Material You roles from Matugen, composed with Isla glass/motion. */
Singleton {
    // DECLARATION ORDER MATTERS: the properties below that reference
    // tokens (Theme.alpha.X, Theme.spacing.X) must be declared AFTER the
    // tokens. In QML properties are initialized top-down; reading an
    // uninitialized property returns `undefined` and breaks the chain.

    // ---- ALPHA tokens (declared FIRST to avoid forward-references) ----
    // Perceptual scale: 0.0 (fully transparent) → 0.92 (icon almost opaque over accent)
    readonly property real alphaTransparent: 0.00   // sentinel for animations (from/to 0)
    readonly property real alphaGhost:      0.04   // very subtle wash, almost invisible
    readonly property real alphaFaint:      0.06   // sheen, soft dividers
    readonly property real alphaHair:       0.08   // standard card border
    readonly property real alphaHairline:  0.13   // medium hairline (internal definition of Theme.hair, identical to waybar)
    readonly property real alphaSoft:       0.10   // bg of non-hover controls
    readonly property real alphaWash:       0.12   // light hover wash
    readonly property real alphaGlow:       0.16   // very soft critical glow
    readonly property real alphaSubtle:     0.18   // slider track
    readonly property real alphaWashStrong: 0.20   // strong hover wash
    readonly property real alphaChip:       0.22   // accent chip fill
    readonly property real alphaEmphasis:   0.25   // emphasis state
    readonly property real alphaMid:        0.30   // mid emphasis
    readonly property real alphaSelected:   0.35   // bg selected / active
    readonly property real alphaStrong:     0.40   // border emphasis
    readonly property real alphaDisabled:   0.45   // disabled text/icon
    readonly property real alphaCritical:   0.55   // critical border
    readonly property real alphaIconSec:    0.70   // icon secondary (legible)
    readonly property real alphaIconOnAcc:  0.85   // icon on accent

    // Neutral tonal elevation keeps the glass coherent across wallpaper changes.
    readonly property color cardTop: IslaPalette.colors.surface_container_high
    readonly property color cardBot: IslaPalette.colors.surface_container_low
    readonly property color border: Qt.alpha(IslaPalette.colors.outline_variant, 0.55)
    readonly property color sheen: Qt.alpha(IslaPalette.foreground, alphaFaint)
    readonly property color hair: Qt.alpha(IslaPalette.colors.outline, 0.3)
    readonly property color glassShadow: Qt.rgba(0, 0, 0, alphaCritical)

    // Adaptive glass: a saturated background (accent derived from the wallpaper) lets
    // color through behind digits and text; the tint rises up to 0.10 with chroma.
    readonly property real glassChromaLift: Math.min(1, IslaPalette.accent.hsvSaturation) * 0.10

    readonly property bool dark: IslaPalette.mode === "dark"
    readonly property color accent: IslaPalette.accent
    readonly property color accentStrong: IslaPalette.accentStrong
    readonly property color accentSoft: IslaPalette.accentSoft
    readonly property color accentAlt: IslaPalette.accentAlt
    readonly property color onGlow: accent
    readonly property color dim: IslaPalette.dim
    readonly property color foreground: IslaPalette.foreground
    readonly property color background: IslaPalette.background
    readonly property color error: IslaPalette.colors.error
    readonly property color errorContent: IslaPalette.colors.on_error
    readonly property color errorContainer: IslaPalette.colors.error_container
    readonly property color errorContainerContent: IslaPalette.colors.on_error_container
    readonly property color primaryContent: IslaPalette.colors.on_primary
    readonly property color accentContainer: IslaPalette.colors.primary_container
    readonly property color accentContainerContent: IslaPalette.colors.on_primary_container
    readonly property color secondaryContainer: IslaPalette.colors.secondary_container
    readonly property color secondaryContainerContent: IslaPalette.colors.on_secondary_container
    readonly property color tertiaryContainer: IslaPalette.colors.tertiary_container
    readonly property color tertiaryContainerContent: IslaPalette.colors.on_tertiary_container
    readonly property color surface: IslaPalette.colors.surface
    readonly property color surfaceContainer: IslaPalette.colors.surface_container
    readonly property color surfaceContainerHighest: IslaPalette.colors.surface_container_highest
    readonly property color outline: IslaPalette.colors.outline
    readonly property color iconPrimary: foreground
    readonly property color iconSecondary: IslaPalette.colors.on_surface_variant
    readonly property color iconMuted: Qt.alpha(iconSecondary, alphaDisabled)
    readonly property color iconOnAccent: primaryContent

    // ---- Tidemark: resolution color and stroke width ----
    // Green/red only on resolve; the rest of the time the stroke uses the accent.
    readonly property color signalSuccess: "#32d975"
    readonly property color signalError: "#ff4d61"
    readonly property real strokeRing: 0.045      // ring: fraction of the diameter (0.055 in the symbol)
    readonly property real strokeSymbol: 0.055

    // ---- Liquid language (Appearance → Liquid surfaces) ----
    // An active state is an accent droplet that is born from the icon and fills its
    // container; the ink considers both faces of the fill and of the card.
    readonly property bool liquid: Flags.liquidSurfaces
    readonly property color stateFill: Qt.alpha(accent, Flags.stateIntensity)
    // Lit face of the liquid: the state fill gains volume upward.
    readonly property color stateFillLight: Qt.lighter(stateFill, 1.14)
    function luminance(color) {
        const linear = channel => channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4)
        return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b)
    }
    function contrast(a, b) {
        const first = luminance(a), second = luminance(b)
        return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05)
    }
    function stateInk(bottom, top, fill, light, primary, normal) {
        // shortcut: evaluates opaque theme surfaces; arbitrary backdrops need reduced transparency.
        const faces = [Qt.tint(bottom, fill), Qt.tint(top, fill),
            Qt.tint(bottom, light), Qt.tint(top, light)]
        const inks = [primary, normal, Qt.rgba(0, 0, 0, 1), Qt.rgba(1, 1, 1, 1)]
        let best = primary, bestScore = 0
        for (let i = 0; i < inks.length; ++i) {
            const score = Math.min(...faces.map(face => contrast(inks[i], face)))
            if (i < 2 && score >= 4.5) return inks[i]
            if (score > bestScore) { best = inks[i]; bestScore = score }
        }
        return best
    }
    readonly property color stateContent: stateInk(cardBot, cardTop, stateFill, stateFillLight, primaryContent, foreground)
    readonly property color stateContentSecondary: Qt.alpha(stateContent, alphaIconSec)

    readonly property real shadowOpacity: 0.55
    readonly property real rSmall: Motion.rSmall * Flags.radiusScale
    readonly property real rTile:  Motion.rTile * Flags.radiusScale

    // ──────────────────────────────────────────────────────────────────────
    // Numeric token system (BASE values — multiply by `s` at the call site)
    // ──────────────────────────────────────────────────────────────────────
    //
    // The numbers below are the source of truth for the whole UI.
    // Before there were `10*s`, `12*s`, `8*s` and `Qt.alpha(fg, 0.06)` scattered
    // everywhere; now callers do `spacing: Theme.spacing.md * s`
    // or `color: Qt.alpha(Theme.foreground, Theme.alpha.medium)`.
    //
    // If you need a value that isn't there, add it here (don't put a literal
    // in the surface — consistency breaks as soon as there are 2 places with
    // the same magic number).

    // ---- Spacing (gaps between elements / internal card padding) ----
    // Classic t-shirt scale (1, 2, 3, 4, 6, 8, 10, 12, 16) — matches
    // Material 3 spacing tokens. Call sites always use `Theme.spacing.X * s`.
    readonly property real spacingNone:  0
    readonly property real spacingXxs:   1 * Flags.spacingScale // hairline (chip↔icon)
    readonly property real spacingXs:    2 * Flags.spacingScale // micro (between very close elements)
    readonly property real spacingSm:    4 * Flags.spacingScale // short gaps in dense RowLayouts
    readonly property real spacingMd:    8 * Flags.spacingScale // standard gaps (the most common)
    readonly property real spacingLg:   10 * Flags.spacingScale // wide gaps inside cards
    readonly property real spacingXl:   12 * Flags.spacingScale // separation between sections
    readonly property real spacingXxl:  16 * Flags.spacingScale // separation between cards

    // ---- Radius (rounded corners) ----
    // Concentrated in a short scale. rSmall/rTile come from Motion.qml
    // and are used in critical places — we don't duplicate them.
    readonly property real radiusXs:    4 * Flags.radiusScale // inner pills, very compact chips
    readonly property real radiusSm:    8 * Flags.radiusScale // buttons, small tiles
    readonly property real radiusMd:    8 * Flags.radiusScale // sliders, medium buttons
    readonly property real radiusLg:   12 * Flags.radiusScale // standard cards
    readonly property real radiusXl:   12 * Flags.radiusScale // large cards (session, mixer)
    readonly property real radiusXxl:  16 * Flags.radiusScale // modals, dialogs
    readonly property real radiusFull: 20 * Flags.radiusScale // almost-full corners for wide panels

    // ---- FontSize (typographic hierarchy, base at s=1.0) ----
    // Redesign 2026-11-05: six visible steps (11 · 13 · 15 · 20 · 28 · 40) plus
    // 34 figures and a 52 cover. The old names are kept as aliases
    // of those steps: two sizes 1 px apart don't create hierarchy, just noise, and
    // below 11 px secondary text stops being readable (macOS HIG).
    // The pill keeps its 17 clock (fontSizeHeadline), which fixes its geometry.
    // Consolidates the 10 levels that appear in surfaces. hCaption/hSmall/
    // hBody/hTitle/hHead already existed — we keep them and add the missing ones
    // to reach 100% coverage.
    // IMPORTANT: all `real` (not `int`) — callers do `Theme.fontSizeX * s`
    // and multiplying an int by a real gives a double, which Qt can't assign
    // to an `int` property (Warning: Unable to assign double to int).
    readonly property real fontSizeCaption:   11 * Flags.fontScale // small mono (URGENT, timestamps)
    readonly property real fontSizeLabel:     11 * Flags.fontScale // chips, counters (countTxt)
    readonly property real fontSizeSmall:      11 * Flags.fontScale // body small, secondary
    readonly property real fontSizeBody:      13 * Flags.fontScale // standard body, NotifCard body
    readonly property real fontSizeBodyLg:    13 * Flags.fontScale // highlighted body (original hSmall)
    readonly property real fontSizeTitle:     15 * Flags.fontScale // surface titles (original hTitle)
    readonly property real fontSizeTitleLg:   15 * Flags.fontScale // large titles, numeric values
    readonly property real fontSizeHeadline:  17 * Flags.fontScale // clock, headlines
    readonly property real fontSizeHead:      20 * Flags.fontScale // original hHead, large icons
    readonly property real fontSizeDisplay:   20 * Flags.fontScale // cover art label, media chrome
    readonly property real fontSizeDisplayLg: 20 * Flags.fontScale // large figures (counter, score)
    readonly property real fontSizeIcon:      28 * Flags.fontScale // large icons (notif genericBadge)
    readonly property real fontSizeHero:      28 * Flags.fontScale // hero title (WallpaperSurface)
    readonly property real fontSizeCalendar:  28 * Flags.fontScale // calendar day number (MediaSurface)
    readonly property real fontSizeHeroLg:    34 * Flags.fontScale // calendar huge number
    readonly property real fontSizePreview:   40 * Flags.fontScale // OverviewScreen preview label
    readonly property real fontSizeCover:     52 * Flags.fontScale // cover art text overlay
    // legacy aliases — keep the previous names so callers don't break
    readonly property real hCaption: fontSizeCaption
    readonly property real hSmall:   fontSizeSmall
    readonly property real hBody:    fontSizeBodyLg
    readonly property real hTitle:   fontSizeTitle
    readonly property real hHead:    fontSizeHead

    // Single surface title: all views opened from the pill speak the same way.
    readonly property real fontSizeSurfaceTitle: fontSizeHead

    // ---- Border width ----
    readonly property real borderHairline: 1     // standard border (67 occurrences)
    readonly property real borderEmphasis: 2     // emphasized border (10 occurrences)
    readonly property real borderHairlineSoft: 1.5  // subtle border (critical glows, notif rings)
    readonly property real borderEmphasisSoft: 2.5  // soft emphasized border (notif glow)

    // ---- SurfaceMargin (internal padding of PillSurface.mTop/Left/Right/Bottom) ----
    // Before, values ranged from 10 to 22 with no system; now a short scale.
    // 0/10 are valid (no margin / compact margin) and stay as tokens.
    readonly property real marginNone:  0
    readonly property real marginXs:   10 * Flags.spacingScale // wallpapersurface (wide panel)
    readonly property real marginSm:   14 * Flags.spacingScale // small surfaces (session, utils)
    readonly property real marginMd:   16 * Flags.spacingScale // the most common (calendar, mixer, notifs)
    readonly property real marginLg:   18 * Flags.spacingScale // large surfaces (calendar with events)
    readonly property real marginXl:   20 * Flags.spacingScale // wide mixer, surfaces with keyboard

    // ---- Hover/Pulse scale (micro-interactions) ----
    readonly property real scaleHover:   1.03   // subtle wash + lift
    readonly property real scaleActive:  1.05   // pressed, click feedback
    readonly property real scaleNudge:   1.10   // emphasis (keepAwake toggled)

    // ---- typography ----
    // Google Sans Flex (installed in ~/.local/share/fonts, full variable
    // GRAD,ROND,opsz,slnt,wdth,wght) = caelestia's headline. Rubik for the
    // clock/display monospace. Adwaita Sans as the actual installed fallback.
    readonly property string font: Flags.fontFamily
    readonly property string fontFallback: "Adwaita Sans"
    readonly property string fontMono: Flags.fontMonoFamily
    // display/tabular — clock, percentages, counters (Rubik, caelestia's "clock"
    // font). Falls back to Inter if not installed.
    readonly property string fontDisplay: Flags.fontDisplayFamily
    readonly property string fontMedia: Flags.fontMediaFamily
    // Tabular figures in the interface font: values and counters don't
    // dance when they change and don't need the monospace one (which breaks the tone).
    readonly property var fontNumeric: ({ "tnum": 1 })

    // Concentric corners (Liquid Glass): whatever sits at `inset` from the edge of a
    // container of radius `outer` uses outer - inset, never less than `floor`.
    function concentric(outer, inset, floor) {
        return Math.max(floor === undefined ? radiusSm : floor, outer - inset)
    }

    // Depth by tone: what's grouped inside a glass is separated by a faint
    // fill, with no border or shadow of its own. Hover/pressed raise the same tone.
    readonly property color tonalFill: Qt.alpha(foreground, dark ? 0.055 : 0.07)
    readonly property color tonalFillHover: Qt.alpha(foreground, dark ? 0.09 : 0.10)
    readonly property color tonalFillPressed: Qt.alpha(foreground, dark ? 0.12 : 0.13)

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
    }
}
