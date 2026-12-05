import QtQuick
import QtTest
import Quickshell
import "components"
import "Singletons"

ShellRoot {
    settings.watchFiles: false

    Window {
        id: scene
        visible: true
        width: 660
        height: 470
        color: Theme.background

        CalendarData {
            id: calendarData
            observe: false
            viewYear: calendar.viewYear
            viewMonth: calendar.viewMonth
        }

        CalendarView {
            id: calendar
            open: true
            today: new Date(2026, 2, 6, 12)
            agendaDays: calendarData.agendaDays
        }

        TestCase {
            when: scene.visible && Config.loaded

            function test_agenda() {
                const agenda = findChild(calendar, "calendarAgenda")
                verify(!agenda.visible)
                const fixtures = decodeURIComponent(Qt.resolvedUrl("tests/fixtures").toString().replace(/^file:\/\//, ""))
                verify(Config.update({
                    agenda: {enabled: true, paths: [fixtures, fixtures + "/agenda*.ics"]},
                    appearance: {reduceMotion: true, time12h: false},
                    regional: {language: "es", timeZone: "UTC"}
                }).ok)
                Agenda.initialize()

                tryVerify(() => agenda.visible, 4000)
                compare(calendarData.agendaDays[6].length, 2)
                compare(findChild(calendar, "calendarEventTitle").text, "Planificación de la semana")
                compare(findChild(calendar, "calendarEventTime").text, "14:30")
                compare(Agenda.eventsForDay(2026, 2, 6).length, 2)
                verify(findChild(calendar, "calendarEventDot6").visible)
                verify(findChild(calendar, "calendarEventDot8").visible)
                compare(findChild(calendar, "calendarEventDot5"), null)

                calendar.selectedDay = 7
                tryVerify(() => findChild(calendar, "calendarEventTime")?.text === "Todo el día", 2000)
                compare(findChild(calendar, "calendarEventLocation").text, "Edificio norte\nSegundo piso")
                const capture = Quickshell.env("AZOG_AGENDA_TEST_IMAGE")
                if (capture) {
                    let saved = false
                    verify(calendar.grabToImage(result => { saved = result.saveToFile(capture) }))
                    tryVerify(() => saved)
                }
                calendar.selectedDay = 5
                tryVerify(() => !agenda.visible, 2000)
                calendar.shiftMonth(1)
                verify(findChild(calendar, "calendarEventDot1").visible)
                compare(findChild(calendar, "calendarEventDot6"), null)

                tryVerify(() => Agenda._historyReady && Notifs.loaded)
                Agenda._now = Date.UTC(2026, 2, 8, 13, 19, 59)
                Agenda.remind()
                compare(Notifs.notClosed.length, 0)
                Agenda._now += 1000
                Agenda.remind()
                Agenda.remind()
                compare(Notifs.notClosed.length, 1)
                tryVerify(() => !!Notifs.activePopup)
                compare(Notifs.activePopup.summary, "en 10 min: Planificación de la semana")
                compare(Notifs.activePopup.appIcon, "x-office-calendar")
                verify(Notifs.activePopup.plainSummary)
                compare(Agenda.upcoming[0].title, "Planificación de la semana")
                Agenda._now = Date.UTC(2026, 2, 6, 14, 20)
                Agenda.remind()
                compare(Notifs.notClosed.length, 2)

                verify(Config.update({agenda: {paths: [fixtures + "/ausente/*.ics"]}}).ok)
                tryVerify(() => Agenda._loadedSource === Agenda.source)
                compare(Agenda.eventsForDay(2026, 2, 6).length, 0)
                compare(Agenda.upcoming.length, 0)
                console.log("PASS: agenda offscreen, archivos y globs, calendario, avisos por ocurrencia y fuente ausente")
                Qt.quit()
            }
        }
    }

    Timer {
        interval: 10000
        running: true
        onTriggered: { console.error("FAIL: agenda timeout"); Qt.exit(1) }
    }
}
