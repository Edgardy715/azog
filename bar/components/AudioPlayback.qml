import QtQuick

Item {
    id: root
    property var streams: []
    property var players: []

    function key(value) { return String(value || "").toLowerCase().replace(/\.desktop$/, "").trim() }
    function playerFor(stream) {
        const names = [key(stream.appName), key(stream.icon)].filter(name => name.length > 0)
        const matches = players.filter(player => [key(player.identity), key(player.desktopEntry),
            key(player.dbusName.replace(/^org\.mpris\.MediaPlayer2\./, "").split(".")[0])]
            .some(name => name.length > 0 && names.includes(name)))
        if (matches.length === 1) return matches[0]
        // Multiple browser sessions must not control an unrelated tab.
        const titled = matches.filter(player => player.trackTitle && player.trackTitle === stream.mediaName)
        return titled.length === 1 ? titled[0] : null
    }

    readonly property var rows: {
        const rows = streams.map(stream => Object.assign({}, stream, {player: playerFor(stream)}))
        for (const player of players) {
            if (rows.some(row => row.player === player)) continue
            // Some apps remove their Pulse stream while paused; keep their resume control.
            rows.push({id: "mpris:" + player.dbusName, appName: player.identity,
                mediaName: player.trackTitle, icon: player.desktopEntry,
                player: player, mediaOnly: true, hasVolume: false, channels: []})
        }
        return rows
    }

    function toggle(id) {
        const player = rows.find(row => row.id === id)?.player
        if (!player || !players.includes(player) || !player.canControl || !player.canTogglePlaying) return false
        player.togglePlaying()
        return true
    }
}
