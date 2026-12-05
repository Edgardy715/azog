.pragma library

function rank(client) {
    const id = client.focusHistoryID
    return Number.isInteger(id) && id >= 0 ? id : Infinity
}

function ordered(clients) {
    if (!Array.isArray(clients)) return []
    return clients.filter(client => client && client.mapped && !client.hidden
        && typeof client.address === "string" && /^0x[0-9a-f]+$/i.test(client.address))
        .sort((a, b) => rank(a) === rank(b) ? 0 : rank(a) - rank(b))
        .map(client => ({
            address: client.address,
            app: client.class || client.initialClass || "",
            title: typeof client.title === "string" ? client.title.trim() : ""
        }))
}

function index(length, offset) {
    return length > 0 ? ((offset % length) + length) % length : -1
}
