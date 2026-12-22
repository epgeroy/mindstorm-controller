.pragma library

const blue = "#48beff"
const coral = "#ff7966"

function robot(index) {
    return index === 0 ? coral : blue
}

// The controller keeps its shell color even when assigned to the other robot.
function joy(kind) {
    return kind === "right" ? blue : coral
}
