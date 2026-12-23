extends RefCounted
## How good the AI soldiers are, picked before a match. It goes for those who
## play against someone; the others (your teammates, when only you play) stay
## at DEFAULT.
##   error     how far off the target its shots go
##   trail     how late its aim is on someone who moves (see TRAIL in soldier.gd)
##   reaction  time to react to an opponent coming in sight
##   pause     wait between two shots or bursts
##   head      share of its shots aimed at the head
##   grenades  how readily it throws one

const DEFAULT := "normal"
const LEVELS := {
	"easy": {"name": "Facile", "error": 1.7, "trail": 1.5, "reaction": 2.0, "pause": 1.6, "head": 0.04, "grenades": 0.4},
	"normal": {"name": "Normal", "error": 1.0, "trail": 1.0, "reaction": 1.0, "pause": 1.0, "head": 0.12, "grenades": 1.0},
	"hard": {"name": "Difficile", "error": 0.75, "trail": 0.65, "reaction": 0.7, "pause": 0.8, "head": 0.18, "grenades": 1.4},
	"expert": {"name": "Expert", "error": 0.55, "trail": 0.35, "reaction": 0.45, "pause": 0.65, "head": 0.26, "grenades": 1.8},
}


## The level of that name, or the default one if there is none (old settings).
static func known(id: String) -> String:
	return id if LEVELS.has(id) else DEFAULT
