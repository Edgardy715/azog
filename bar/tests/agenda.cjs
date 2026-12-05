const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const path = require('node:path')

const parser = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, '../Singletons/AgendaParser.js'), 'utf8')
    .replace('.pragma library', ''), parser)

const ms = Date.parse
const hour = 3600000
const zones = {
    'America/New_York': [
        [0, 0, -5 * hour],
        [ms('2026-03-08T07:00Z'), ms('2026-03-08T03:00Z'), -4 * hour],
        [ms('2026-11-01T06:00Z'), ms('2026-11-01T02:00Z'), -5 * hour]
    ]
}
const fixture = fs.readFileSync(path.join(__dirname, 'fixtures/agenda.ics'), 'utf8').replace(/\n/g, '\r\n')
const events = parser.parse(fixture, zones)
assert.equal(events.length, 7)

function occurrences(from, to, sources = events) {
    return Array.from(parser.occurrences(sources, ms(from), ms(to), ms(from), ms(to), zones))
}

const spring = occurrences('2026-03-01', '2026-06-01')
const allDay = spring.find(event => event.allDay)
assert.equal(allDay.start, ms('2026-03-07'))
assert.equal(allDay.end, ms('2026-03-09'))
assert.equal(allDay.title, 'Exposición, Sala A; papel')
assert.equal(allDay.location, 'Edificio norte\nSegundo piso')
assert.equal(occurrences('2026-03-08', '2026-03-09').filter(event => event.allDay).length, 1)
assert.equal(occurrences('2026-03-09', '2026-03-10').filter(event => event.allDay).length, 0)
assert.ok(!occurrences('2026-03-11', '2026-03-12').some(event => event.title === 'Hasta medianoche'))

const daily = spring.filter(event => event.title === 'Planificación de la semana')
assert.deepEqual(daily.map(event => event.start), ['2026-03-06T14:30Z', '2026-03-08T13:30Z'].map(ms))
assert.ok(daily.every(event => event.end - event.start === hour))
assert.notEqual(daily[0].id, daily[1].id)
assert.deepEqual(occurrences('2026-03-01', '2026-06-01', [...events, ...events]), spring)
assert.equal(spring.find(event => event.title === 'Hora flotante').start, new Date(2026, 2, 10, 14).getTime())
assert.equal(spring.filter(event => event.title === 'Solo la fecha inicial').length, 1)

assert.deepEqual(spring.filter(event => event.title === 'Taller').map(event => event.start),
    ['2026-03-04', '2026-03-06', '2026-03-18', '2026-03-20', '2026-04-01'].map(day => ms(day + 'T18:00Z')))
assert.deepEqual(occurrences('2026-01-01', '2027-01-01').filter(event => event.title === 'Inventario').map(event => event.start),
    ['2026-01-31', '2026-03-31', '2026-05-31'].map(ms))

const bounded = parser.parse('BEGIN:VEVENT\nDTSTART:20260101T090000Z\nRRULE:FREQ=DAILY;COUNT=31\nEND:VEVENT')
assert.deepEqual(occurrences('2026-01-30', '2026-02-02', bounded).map(event => event.start),
    ['2026-01-30T09:00Z', '2026-01-31T09:00Z'].map(ms))
assert.deepEqual(occurrences('2026-02-02', '2026-02-03', bounded), [])
const weekly = parser.parse('BEGIN:VEVENT\nDTSTART:20260102T090000Z\nRRULE:FREQ=WEEKLY;BYDAY=MO,FR;COUNT=10\nEND:VEVENT')
assert.deepEqual(occurrences('2026-01-29', '2026-02-06', weekly).map(event => event.start),
    ['2026-01-30T09:00Z', '2026-02-02T09:00Z'].map(ms))
assert.equal(parser.instant(ms('2026-03-08T02:30Z'), 'America/New_York', zones), ms('2026-03-08T07:30Z'))
assert.equal(parser.instant(ms('2026-11-01T01:30Z'), 'America/New_York', zones), ms('2026-11-01T05:30Z'))
assert.equal(parser.wallTime(ms('2026-11-01T06:30Z'), 'America/New_York', zones), ms('2026-11-01T01:30Z'))
assert.equal(parser.parse('BEGIN:VEVENT\nDTSTART:20260101\n', zones).length, 0)
console.log('PASS: agenda ICS, TZID/DST, UTC, floating and all-day dates, text, recurrence and exclusions')
