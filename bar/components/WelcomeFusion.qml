import QtQuick
import QtQuick.Shapes
import "../Singletons"

// The logo being formed: the drop travels down the 45° axis and merges into
// the bead through a metaball neck. Units follow the lockup mark (bead R = 80);
// at travel = 1 the silhouette sits where AzogLogo's lockup mark is drawn.
Item {
    id: root
    property real unit: 1          // px per mark unit
    property real travel: 1        // 0 = drop far out on the axis, 1 = fused
    property real beadScale: 1
    property color color: Theme.accent
    property real dropAlpha: 1

    readonly property real beadR: 80 * beadScale
    readonly property real dropR: 33.6
    readonly property real reach: 300
    // Lockup mark: drop centre at (80.15, -80.2) from the bead centre.
    readonly property real dropX: 80.15 + reach * (1 - travel) * Math.SQRT1_2
    readonly property real dropY: -80.2 - reach * (1 - travel) * Math.SQRT1_2

    // A real box (centred on the bead) so the item can be layered while it fades.
    width: 2 * (80 + reach) * unit
    height: width

    function pt(x, y) { return (x * unit).toFixed(2) + " " + (y * unit).toFixed(2) }
    function circle(cx, cy, r) {
        return "M" + pt(cx - r, cy) + " A" + pt(r, r) + " 0 1 0 " + pt(cx + r, cy)
            + " A" + pt(r, r) + " 0 1 0 " + pt(cx - r, cy) + " Z"
    }
    // Metaball bridge between two circles (after varun.ca/metaballs).
    function neck(r1, r2, x2, y2) {
        const d = Math.hypot(x2, y2)
        const v = 0.5, handle = 2.4
        if (r1 <= 0 || r2 <= 0 || d > r1 + r2 * 2.5 || d <= Math.abs(r1 - r2)) return ""
        const u1 = d < r1 + r2 ? Math.acos((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d)) : 0
        const u2 = d < r1 + r2 ? Math.acos((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d)) : 0
        const between = Math.atan2(y2, x2)
        const spread = Math.acos((r1 - r2) / d)
        const a1 = between + u1 + (spread - u1) * v
        const a2 = between - u1 - (spread - u1) * v
        const a3 = between + Math.PI - u2 - (Math.PI - u2 - spread) * v
        const a4 = between - Math.PI + u2 + (Math.PI - u2 - spread) * v
        const at = (cx, cy, a, r) => [cx + r * Math.cos(a), cy + r * Math.sin(a)]
        const p1 = at(0, 0, a1, r1), p2 = at(0, 0, a2, r1)
        const p3 = at(x2, y2, a3, r2), p4 = at(x2, y2, a4, r2)
        const k = Math.min(v * handle, Math.hypot(p1[0] - p3[0], p1[1] - p3[1]) / (r1 + r2))
            * Math.min(1, d * 2 / (r1 + r2))
        const h1 = at(p1[0], p1[1], a1 - Math.PI / 2, r1 * k)
        const h2 = at(p2[0], p2[1], a2 + Math.PI / 2, r1 * k)
        const h3 = at(p3[0], p3[1], a3 + Math.PI / 2, r2 * k)
        const h4 = at(p4[0], p4[1], a4 - Math.PI / 2, r2 * k)
        return "M" + pt(p1[0], p1[1]) + " C" + pt(h1[0], h1[1]) + " " + pt(h3[0], h3[1]) + " " + pt(p3[0], p3[1])
            + " A" + pt(r2, r2) + " 0 " + (d > r1 ? 1 : 0) + " 0 " + pt(p4[0], p4[1])
            + " C" + pt(h4[0], h4[1]) + " " + pt(h2[0], h2[1]) + " " + pt(p2[0], p2[1]) + " Z"
    }

    Shape {
        x: root.width / 2; y: root.height / 2
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: root.color
            PathSvg { path: root.circle(0, 0, root.beadR) }
        }
        ShapePath {
            strokeWidth: -1
            fillColor: Qt.alpha(root.color, root.dropAlpha)
            PathSvg { path: root.circle(root.dropX, root.dropY, root.dropR) }
        }
        ShapePath {
            strokeWidth: -1
            fillColor: Qt.alpha(root.color, root.dropAlpha)
            PathSvg { path: root.neck(root.beadR, root.dropR, root.dropX, root.dropY) || "M0 0" }
        }
    }
}
