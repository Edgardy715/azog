.pragma library

function inSchedule(now, start, end) {
    const time = ("0" + now.getHours()).slice(-2) + ":" + ("0" + now.getMinutes()).slice(-2)
    return start <= end ? start <= time && time < end : time >= start || time < end
}
