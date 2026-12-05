.pragma library
// Units for the Performance Center. Capacities and rates use IEC binary prefixes (KiB, MiB, GiB),
// labelled as such. A null/undefined/NaN value is "unavailable" and renders as an em dash, never as 0.

function missing(v) { return v === null || v === undefined || (typeof v === "number" && !isFinite(v)) }

function bytes(v, digits) {
    if (missing(v)) return "—"
    const units = ["B", "KiB", "MiB", "GiB", "TiB"]
    let i = 0, x = Math.abs(v)
    while (x >= 1024 && i < units.length - 1) { x /= 1024; i++ }
    const d = digits !== undefined ? digits : (i === 0 ? 0 : x < 10 ? 1 : 0)
    return (v < 0 ? "-" : "") + x.toFixed(d) + " " + units[i]
}

function rate(v) { return missing(v) ? "—" : bytes(v) + "/s" }

function percent(v, digits) {
    if (missing(v)) return "—"
    const d = digits !== undefined ? digits : (v < 10 ? 1 : 0)
    return v.toFixed(d) + " %"
}

function number(v, digits) { return missing(v) ? "—" : v.toFixed(digits || 0) }

function temp(v) { return missing(v) ? "—" : Math.round(v) + " °C" }

function mhz(v) {
    if (missing(v)) return "—"
    return v >= 1000 ? (v / 1000).toFixed(2) + " GHz" : Math.round(v) + " MHz"
}

// Seconds -> "3 d 4 h", "2 h 05 min", "4 min 12 s".
function duration(s) {
    if (missing(s) || s < 0) return "—"
    s = Math.floor(s)
    const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
    if (d > 0) return d + " d " + h + " h"
    if (h > 0) return h + " h " + (m < 10 ? "0" : "") + m + " min"
    if (m > 0) return m + " min " + (s % 60) + " s"
    return (s % 60) + " s"
}

function stateName(s, tr) {
    const names = { R: "En ejecución", S: "En espera", D: "Esperando E/S", Z: "Zombi", T: "Detenido",  // i18n: key
                    t: "Detenido (traza)", I: "Inactivo", X: "Terminado" }
    return tr(names[s] || s)
}

// Upper bound for a rate graph: the next "nice" value above the history maximum, with a floor so
// a quiet link does not magnify noise into a full-height graph.
function niceMax(values, floor) {
    let m = floor
    for (let i = 0; i < values.length; i++) if (!missing(values[i]) && values[i] > m) m = values[i]
    const p = Math.pow(2, Math.ceil(Math.log(m) / Math.LN2))
    return p * 0.75 >= m ? p * 0.75 : p
}

// "Intel(R) Core(TM) i7-10750H CPU @ 2.60GHz" -> "Core i7-10750H"; "AMD Ryzen 7 5700X 8-Core Processor" -> "Ryzen 7 5700X".
function cpuName(model) {
    if (!model) return ""
    return model.replace(/\((R|TM|tm|r)\)/g, "").replace(/\s+CPU\b.*$/, "").replace(/\s+@.*$/, "")
                .replace(/\s+\d+-Core( Processor)?$/i, "").replace(/\s+Processor$/i, "")
                .replace(/^(Intel|AMD)\s+/, "").replace(/\s+/g, " ").trim()
}

// Icon lookups are memoised per process name for the lifetime of the shell: the theme lookup is
// not free and rows re-bind every sample. `resolve(name)` returns a path or "".
var _icons = {}
function iconFor(name, resolve) {
    if (!name) return ""
    if (_icons[name] === undefined) _icons[name] = resolve(name) || ""
    return _icons[name]
}
