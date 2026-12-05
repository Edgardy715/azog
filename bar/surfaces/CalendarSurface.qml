import QtQuick
import "../components"
import "../Singletons"

CalendarView {
    id: root
    signal requestPage(string name)
    onMediaRequested: requestPage("media")
    CalendarData {
        id: calendarData
        viewYear: root.viewYear
        viewMonth: root.viewMonth
    }
    agendaDays: calendarData.agendaDays
    hasMedia: Players.has
    mediaTitle: Players.title
    mediaArtist: Players.artist
    mediaArtUrl: Players.artUrl
    today: calendarData.today
    weatherTemp: calendarData.weatherTemp
    weatherDesc: calendarData.weatherDesc
    weatherIcon: calendarData.weatherIcon
    weatherLoading: calendarData.weatherLoading
    weatherFeels: calendarData.weatherFeels
    weatherHumidity: calendarData.weatherHumidity
    weatherWind: calendarData.weatherWind
    weatherError: calendarData.weatherError
    weatherLocation: calendarData.weatherLocation
    weatherUpdated: calendarData.weatherUpdated
    onRefreshWeatherRequested: calendarData.refresh()
    forecast: calendarData.forecast
}
