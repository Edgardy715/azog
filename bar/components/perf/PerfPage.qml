pragma ComponentBehavior: Bound
import QtQuick
import "../../Singletons"

// Base of a Performance Center page. `shown` drives a crossfade plus a short settle in the
// direction of travel (`direction`: -1 page is before the current one, 1 after). Hidden pages are
// invisible, so their graphs and bindings do no per-frame work.
Item {
    id: page
    property var sampler: null
    property bool shown: false
    property int direction: 1
    readonly property real travel: Flags.reduceMotion ? 0 : 18

    opacity: shown ? 1 : 0
    visible: opacity > 0
    enabled: shown
    Behavior on opacity { NumberAnimation { duration: Flags.reduceMotion ? Motion.fast : Motion.standard; easing.type: Easing.OutCubic } }
    transform: Translate {
        x: page.shown ? 0 : page.direction * page.travel
        Behavior on x { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
    }
}
