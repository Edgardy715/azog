pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "AgendaParser.js" as Parser

Singleton {
    id: root

    readonly property var settings: Config.agenda
    readonly property string source: settings.enabled && settings.paths.length
        ? JSON.stringify([Regional.zone, ...settings.paths]) : ""
    property bool initialized: false
    property string _loadedSource: ""
    property string _loadedText: ""
    property var _data: ({events: [], zones: {}})
    property var _notified: ({})
    property bool _historyReady: false
    property double _now: Date.now()

    readonly property double _today: Math.floor(displayWall(_now) / Parser.dayMs) * Parser.dayMs
    readonly property double _lead: settings.leadMinutes * 60000
    readonly property var _scheduled: range(_today, _today + Math.max(8, Math.ceil(_lead / Parser.dayMs) + 1) * Parser.dayMs)
        .map(event => Object.assign(event, {startsAt: event.allDay ? displayInstant(event.start) : event.start}))
        .sort((a, b) => a.startsAt - b.startsAt)
    readonly property var upcoming: settings.enabled
        ? _scheduled.filter(event => event.startsAt >= _now && event.startsAt < _now + Math.max(7 * Parser.dayMs, _lead + 1)) : []

    function initialize(): void {
        initialized = true
        reload()
    }

    function displayWall(time: double): double {
        return Parser.wallTime(time, Regional.zone, _data.zones)
    }

    function displayInstant(wall: double): double {
        const time = Parser.instant(wall, Regional.zone === "system" ? "" : Regional.zone, _data.zones)
        return isFinite(time) ? time : Parser.instant(wall, "", _data.zones)
    }

    function range(from: double, to: double): var {
        return settings.enabled && _loadedSource === source
            ? Parser.occurrences(_data.events, displayInstant(from), displayInstant(to), from, to, _data.zones)
            : []
    }

    function eventsForDay(year: int, month: int, day: int): var {
        const wall = Parser.civil(year, month, day)
        return range(wall, wall + Parser.dayMs)
    }

    function eventsByDay(year: int, month: int): var {
        const first = Parser.civil(year, month, 1)
        const next = Parser.civil(year, month + 1, 1)
        const days = {}
        for (const event of range(first, next)) {
            const start = event.allDay ? event.start : displayWall(event.start)
            const end = event.allDay ? event.end - 1 : displayWall(Math.max(event.start, event.end - 1))
            const displayEvent = Object.assign(event, {displayStart: start})
            const firstDay = Math.max(first, Math.floor(start / Parser.dayMs) * Parser.dayMs)
            for (let day = firstDay; day < next && day <= Math.max(start, end); day += Parser.dayMs) {
                const number = new Date(day).getUTCDate()
                if (!days[number]) days[number] = []
                days[number].push(displayEvent)
            }
        }
        return days
    }

    function reload(): void {
        if (!initialized || !source || reader.running) return
        reader.requestedSource = source
        reader.command = ["python3", decodeURIComponent(Qt.resolvedUrl("../services/agenda_sources.py").toString().replace(/^file:\/\//, "")),
            ...JSON.parse(source)]
        reader.running = true
    }

    function remind(): void {
        if (!_historyReady || !source || !_scheduled.length || !Notifs.loaded) return
        let changed = false
        for (const event of _scheduled) {
            const remaining = event.startsAt - _now
            if (remaining < -5000 || remaining > _lead) continue
            const id = Qt.md5(event.id)
            if (_notified[id] !== undefined) continue
            _notified[id] = event.startsAt
            changed = true
            const title = event.title.trim().replace(/\s+/g, " ") || I18n.tr("Evento sin título")
            const summary = I18n.tr("en %1 min: %2").arg(Math.max(0, Math.ceil(remaining / 60000))).arg(title)
            Notifs.postLocal(summary, "", [], "agenda:" + id, "x-office-calendar")
        }
        if (!changed) return
        for (const id of Object.keys(_notified))
            if (_notified[id] < _now - 2 * Parser.dayMs) delete _notified[id]
        history.setText(JSON.stringify(_notified))
    }

    onSourceChanged: Qt.callLater(root.reload)
    on_ScheduledChanged: Qt.callLater(root.remind)
    on_LeadChanged: Qt.callLater(root.remind)

    Timer { interval: 180000; repeat: true; running: root.initialized && root.source !== ""; onTriggered: root.reload() }
    Timer {
        interval: 5000
        repeat: true
        running: root.initialized && root.source !== ""
        onTriggered: {
            root._now = Date.now()
            root.remind()
        }
    }

    FileView {
        id: history
        path: root.initialized && root.source ? Quickshell.cachePath("agenda-notified.json") : ""
        printErrors: false
        atomicWrites: true
        onPathChanged: root._historyReady = false
        onLoaded: {
            try {
                const saved = JSON.parse(text())
                if (saved && typeof saved === "object" && !Array.isArray(saved)) root._notified = saved
            } catch (_) {}
            root._historyReady = true
            root.remind()
        }
        onLoadFailed: {
            root._historyReady = true
            root.remind()
        }
    }

    Process {
        id: reader
        property string requestedSource: ""
        stdout: StdioCollector {
            id: output
        }
        onExited: function(exitCode) {
            if (requestedSource !== root.source) {
                Qt.callLater(root.reload)
                return
            }
            if (exitCode !== 0) return
            root._now = Date.now()
            if (requestedSource === root._loadedSource && output.text === root._loadedText) return
            const data = JSON.parse(output.text)
            const events = []
            for (const text of data.sources)
                for (const event of Parser.parse(text, data.zones)) events.push(event)
            root._data = {zones: data.zones, events: events}
            root._loadedSource = requestedSource
            root._loadedText = output.text
        }
    }
}
