.pragma library

// Column layout of the list view, shared by the header and every row so both always line up.
// As the view narrows, Tipo drops first, then Tamaño, then Modificado (the date is kept longest,
// as in Finder): a half-screen window with the inspector still shows name, size and date.
const PAD = 12, GAP = 12
const SIZE = 72, TYPE = 112, MODIFIED = 136

function layout(width) {
    const out = { size: null, type: null, modified: null, nameRight: width - PAD }
    let right = width - PAD
    if (width >= 340) { out.modified = { x: right - MODIFIED, width: MODIFIED }; right -= MODIFIED + GAP }
    if (width >= 520) { out.type = { x: right - TYPE, width: TYPE }; right -= TYPE + GAP }
    if (width >= 440) { out.size = { x: right - SIZE, width: SIZE }; right -= SIZE + GAP }
    out.nameRight = right
    return out
}
