.pragma library

// Song fingerprint for the playback bar.
// MPRIS doesn't give the real waveform, so the song is drawn as it plays:
// each played stretch stores the energy CAVA measured. What hasn't
// played yet uses a stable fingerprint derived from the title (same song, same shape).
// State lives in this shared library and survives reopening the panel.

var BUCKETS = 128
var LIMIT = 24
var cache = ({})
var order = []

function hash(text) {
    var h = 2166136261
    for (var i = 0; i < text.length; i++) {
        h ^= text.charCodeAt(i)
        h = Math.imul(h, 16777619) >>> 0
    }
    return h >>> 0
}

function seeded(key) {
    var s = hash(key || "azog") || 1
    var next = function () { s = (Math.imul(s, 1664525) + 1013904223) >>> 0; return s / 4294967296 }
    var v = []
    for (var i = 0; i < BUCKETS; i++) v.push(next())
    for (var pass = 0; pass < 3; pass++) {
        var w = []
        for (var j = 0; j < BUCKETS; j++)
            w.push((v[Math.max(0, j - 1)] + 2 * v[j] + v[Math.min(BUCKETS - 1, j + 1)]) / 4)
        v = w
    }
    var lo = Math.min.apply(null, v), hi = Math.max.apply(null, v)
    var out = []
    for (var k = 0; k < BUCKETS; k++) {
        var env = 0.5 + 0.5 * Math.sin(Math.PI * (0.06 + 0.88 * k / BUCKETS))
        out.push(0.14 + 0.86 * Math.pow((v[k] - lo) / Math.max(1e-6, hi - lo), 1.2) * env)
    }
    return out
}

function entry(key) {
    var e = cache[key]
    if (!e) {
        e = { seed: seeded(key), sum: [], count: [], revision: 0 }
        for (var i = 0; i < BUCKETS; i++) { e.sum.push(0); e.count.push(0) }
        cache[key] = e
        order.push(key)
        while (order.length > LIMIT) delete cache[order.shift()]
    }
    return e
}

// Adds an energy sample (0..1) at position `fraction` of the song.
function record(key, fraction, energy) {
    if (!key || !(fraction >= 0 && fraction <= 1)) return
    var e = entry(key)
    var i = Math.min(BUCKETS - 1, Math.floor(fraction * BUCKETS))
    e.sum[i] += Math.max(0, Math.min(1, energy))
    e.count[i] += 1
    if (e.count[i] === 1 || e.count[i] % 30 === 0) e.revision++
}

function revision(key) { return key && cache[key] ? cache[key].revision : 0 }

// `n` values 0.14..1: measured where there are enough samples, fingerprint elsewhere.
function values(key, n) {
    var e = entry(key || "")
    var out = []
    for (var i = 0; i < n; i++) {
        var a = Math.floor(i * BUCKETS / n), b = Math.max(a + 1, Math.floor((i + 1) * BUCKETS / n))
        var seed = 0, sum = 0, count = 0
        for (var j = a; j < b; j++) { seed += e.seed[j]; sum += e.sum[j]; count += e.count[j] }
        seed /= (b - a)
        // One sample per CAVA frame: ~20 are enough to trust a stretch.
        var trust = Math.min(1, count / 20)
        var heard = count > 0 ? 0.14 + 0.86 * Math.pow(Math.min(1, sum / count * 1.6), 0.8) : seed
        out.push(seed + (heard - seed) * trust)
    }
    return out
}
