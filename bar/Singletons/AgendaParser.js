.pragma library

var dayMs = 86400000
var weekdays = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]

function civil(year, month, day, hour, minute, second) {
    const date = new Date(0)
    date.setUTCFullYear(year, month, day)
    date.setUTCHours(hour || 0, minute || 0, second || 0, 0)
    return date.getTime()
}

function offsetAt(transitions, time, column) {
    let lo = 1, hi = transitions.length
    while (lo < hi) {
        const mid = Math.floor((lo + hi) / 2)
        if (transitions[mid][column] <= time) lo = mid + 1
        else hi = mid
    }
    return transitions[lo - 1][2]
}

function instant(wall, zone, zones) {
    if (zone === "UTC") return wall
    if (zone) {
        const transitions = zones[zone]
        return Array.isArray(transitions) ? wall - offsetAt(transitions, wall, 1) : NaN
    }
    const date = new Date(wall)
    const local = new Date(0)
    local.setFullYear(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate())
    local.setHours(date.getUTCHours(), date.getUTCMinutes(), date.getUTCSeconds(), date.getUTCMilliseconds())
    return local.getTime()
}

function wallTime(time, zone, zones) {
    if (zone === "UTC") return time
    const transitions = zones[zone]
    if (Array.isArray(transitions)) return time + offsetAt(transitions, time, 0)
    const local = new Date(time)
    return civil(local.getFullYear(), local.getMonth(), local.getDate(),
        local.getHours(), local.getMinutes(), local.getSeconds()) + local.getMilliseconds()
}

function dateValue(value, zone) {
    const m = /^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$/i.exec(value)
    if (!m || (m[4] && (+m[4] > 23 || +m[5] > 59 || +m[6] > 59))) return null
    const wall = civil(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6])
    const date = new Date(wall)
    if (date.getUTCMonth() !== +m[2] - 1 || date.getUTCDate() !== +m[3]) return null
    const allDay = !m[4]
    return {wall: wall, allDay: allDay, zone: allDay || m[7] ? "UTC" : zone || ""}
}

function unescapeText(value) {
    return value.replace(/\\([nN,;\\])/g, (_, char) => char.toLowerCase() === "n" ? "\n" : char)
}

function recurrence(value) {
    const rule = Object.create(null)
    for (const token of value.split(";")) {
        const pair = token.toUpperCase().split("=")
        rule[pair[0]] = pair[1]
    }
    if (!["DAILY", "WEEKLY", "MONTHLY"].includes(rule.FREQ)) return null
    const step = Number(rule.INTERVAL || 1)
    if (!Number.isSafeInteger(step) || step < 1) return null
    const days = (rule.BYDAY || "").split(",").map(day => weekdays.indexOf(day)).filter(day => day >= 0)
    const weekStart = weekdays.indexOf(rule.WKST || "MO")
    return {frequency: rule.FREQ, step: step, count: Number(rule.COUNT) || Infinity,
        until: rule.UNTIL || "", days: days, weekStart: weekStart < 0 ? 1 : weekStart}
}

function parse(text, zones = {}) {
    const events = []
    let event = null, depth = 0
    for (const line of text.replace(/\r\n?/g, "\n").replace(/\n[ \t]/g, "").split("\n")) {
        const upper = line.toUpperCase()
        if (upper === "BEGIN:VEVENT" && !event) {
            event = {uid: "", title: "", location: "", exdates: []}
            depth = 0
            continue
        }
        if (!event) continue
        if (upper === "END:VEVENT" && depth === 0) {
            const start = event.start
            if (start && !event.cancelled && Number.isFinite(instant(start.wall, start.zone, zones))) {
                const end = event.end
                const duration = end && end.allDay === start.allDay
                    ? instant(end.wall, end.zone, zones) - instant(start.wall, start.zone, zones) : NaN
                event.duration = duration > 0 ? duration : start.allDay ? dayMs : 0
                event.excluded = new Set(event.exdates.map(date => instant(date.wall, date.zone, zones)))
                const until = event.rule && dateValue(event.rule.until, start.zone)
                event.until = until ? instant(until.wall, until.zone, zones) : Infinity
                event.identity = event.uid || JSON.stringify([start.wall, start.zone, event.title, event.location])
                events.push(event)
            }
            event = null
            continue
        }
        if (upper.startsWith("BEGIN:")) { depth++; continue }
        if (upper.startsWith("END:")) { depth = Math.max(0, depth - 1); continue }
        if (depth > 0) continue
        const field = /^((?:[^:"\n]|"[^"]*")+):(.*)$/.exec(line)
        if (!field) continue
        const name = field[1].split(";", 1)[0].toUpperCase()
        const value = field[2]
        const tz = /;TZID=(?:"([^"]+)"|([^;]+))/i.exec(field[1])
        const zone = tz ? tz[1] || tz[2] : ""
        switch (name) {
        case "DTSTART": event.start = dateValue(value, zone); break
        case "DTEND": event.end = dateValue(value, zone); break
        case "SUMMARY": event.title = unescapeText(value); break
        case "LOCATION": event.location = unescapeText(value); break
        case "UID": event.uid = value; break
        case "STATUS": event.cancelled = value.toUpperCase() === "CANCELLED"; break
        case "RRULE": event.rule = recurrence(value); break
        case "EXDATE":
            for (const entry of value.split(",")) {
                const date = dateValue(entry, zone)
                if (date) event.exdates.push(date)
            }
            break
        }
    }
    return events
}

function eachStart(event, from, to, zones, add) {
    const start = event.start
    const first = instant(start.wall, start.zone, zones)
    add(first)
    const rule = event.rule
    if (!rule || rule.count <= 1 || first >= to) return

    const date = new Date(start.wall)
    const weekday = date.getUTCDay()
    const weekly = rule.frequency === "WEEKLY"
    const monthly = rule.frequency === "MONTHLY"
    const weekDay = (weekday - rule.weekStart + 7) % 7
    const week = start.wall - weekDay * dayMs
    const days = weekly && rule.days.length
        ? Array.from(new Set(rule.days.map(day => (day - rule.weekStart + 7) % 7))).sort((a, b) => a - b)
        : [weekly ? weekDay : 0]
    const step = (weekly ? 7 : 1) * rule.step * dayMs
    // Leave a margin for offset changes at the interval boundaries.
    const earliest = new Date(wallTime(from - event.duration, start.zone, zones) - 2 * dayMs)
    const months = (earliest.getUTCFullYear() - date.getUTCFullYear()) * 12 + earliest.getUTCMonth() - date.getUTCMonth()
    const skip = Math.max(0, Math.floor(monthly ? months / rule.step : (earliest - (weekly ? week : start.wall)) / step))
    let period = monthly && Number.isFinite(rule.count) ? 0 : skip
    let count = period && weekly
        ? days.filter(day => day > weekDay).length + (period - 1) * days.length + 1
        : Math.max(1, period)
    const lastWall = wallTime(to, start.zone, zones) + 2 * dayMs
    for (; count < rule.count; period++) {
        const base = monthly ? civil(date.getUTCFullYear(), date.getUTCMonth() + period * rule.step, 1)
            : (weekly ? week : start.wall) + period * step
        if (!Number.isFinite(base) || base > lastWall) break
        for (const day of days) {
            const wall = monthly ? base + (date.getUTCDate() - 1) * dayMs + (start.wall - Math.floor(start.wall / dayMs) * dayMs)
                : base + day * dayMs
            if (wall <= start.wall || (monthly && new Date(wall).getUTCMonth() !== new Date(base).getUTCMonth())) continue
            const time = instant(wall, start.zone, zones)
            if (time >= to || time > event.until) return
            if (count >= rule.count) return
            count++
            add(time)
        }
    }
}

function occurrences(events, from, to, fromDay, toDay, zones) {
    const seen = new Set()
    const result = []
    for (const event of events) {
        const allDay = event.start.allDay
        const lower = allDay ? fromDay : from
        const upper = allDay ? toDay : to
        eachStart(event, lower, upper, zones, time => {
            const end = time + event.duration
            const id = JSON.stringify([event.identity, time, allDay])
            if (time >= upper || (time < lower && end <= lower) || event.excluded.has(time) || seen.has(id)) return
            seen.add(id)
            result.push({id: id, start: time, end: end, allDay: allDay, title: event.title, location: event.location})
        })
    }
    return result.sort((a, b) => a.start - b.start)
}
