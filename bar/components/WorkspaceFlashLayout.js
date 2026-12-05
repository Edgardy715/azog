.pragma library

// Sizes of the desktop notice next to the clock, per style:
// [extra width, number offset, number size, whether the art draws its own number].
// Shared by the island (BeadRestStatus) and the Settings preview.
var table = {
    reel: [0, 0, 15, false], orbit: [10, 0, 12, false], wave: [20, 9, 15, false], deck: [10, 1, 12, false],
    dragon: [8, 0, 12, true], dice: [6, 0, 12, true], drop: [10, 0, 15, false],
    portal: [30, 0, 13, true], hyperspace: [18, 0, 15, true], coin: [8, 0, 12, true]
}

function of(style) { return table[style] || table.reel }
