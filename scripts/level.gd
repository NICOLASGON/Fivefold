extends Node3D
## An arena inside a ring of tall buildings, on two levels, built from the two
## ASCII plans of the map picked in `map` (see MAPS), with a navigation mesh
## baked over both levels at startup. On every map the defenders start at the
## north end, between bomb sites A (west) and B (east), and the attackers at
## the south end.
## - "small": about 63 x 66 m, for faster rounds. Both start rooms open
##   sideways only. Three short ways lead north: an alley on the west, the
##   middle around a central block, and a hall on the east (covered at its
##   south end); a catwalk crosses all three over the block, with a ramp at
##   each end.
## - "depot": about 81 x 84 m. A long open alley on the west leads to A, a
##   covered tunnel on the east to B, and the middle to both; a bridge over it
##   comes down on A, and the defenders have a perch over B.
## - "train": about 81 x 84 m. A train held up in a station, right across the
##   map: bomb site A is on its flat wagon (west), B in its last covered wagon
##   (east), with quays on both sides. The attackers come through a goods yard:
##   along the west, through the gap in the middle, through a covered shed on
##   the east, or over the roofs of the wagons, by a footbridge.
## - "sirocco": about 87 x 87 m. A desert town. The other way round: A is on the
##   east, at the end of a long street behind a doorway, B on the west, at the
##   end of a tunnel; both on a platform. In the middle, a street leads to a
##   doorway in front of the defenders, with a ramp up to a catwalk that comes
##   down on A, and a side tunnel to the one of B.
##
## On every map, no line of fire joins the two start areas, and two players who
## run at each other can't see each other in the first 3 seconds: small
## buildings stand in the way. Check it again after changing a plan.
##
## Ground plan, one character = one CELL x CELL square:
##   X  building (OUTER_HEIGHT: nobody sees or climbs over it)     .  floor
##   #  wall (4 m: its top is flush with the upper floor)
##   m  low block to hide behind     o  pillar     c  pile of crates (on the floor)
##   n / s  start area of the north / south team (floor)
##   F / f  flag base of the red (north) / blue (south) team     A / B  bomb sites
##   D  doorway in a wall     W  window in a wall (desert.gd)
##   1 / 2  bomb sites A / B on a quay
## Railway (built by train.gd), on the ground or QUAY_HEIGHT above it:
##   =  tracks     p  quay     M / C / O  low block, crates, pillar on a quay
##   ^ v < >  ramp from the ground up to a quay or a wagon
##   w  covered wagon     d  its doors, open on both sides     b  doors with bomb site B
##   l  flat wagon     k  its load, to hide behind     a  flat wagon with bomb site A
##   g  plate between two wagons     h  tank wagon     L  engine (nobody gets on these two)
## Upper plan (walking height UPPER_HEIGHT):
##   (space)  nothing above the ground     .  upper floor     #  wall on the upper floor
##   r  roof (covers the ground below, nobody walks on it)
##   t  roof of a wagon that people walk on, without railings
##   ^ v < >  ramp going up towards the top / bottom / left / right of the plan;
##            each run of arrows is one ramp, from the ground to the upper floor it leads to.
## The edges of the upper floor get railings, high enough that nobody jumps over them.

const Surfaces := preload("res://scripts/surfaces.gd")
const Train := preload("res://scripts/train.gd")
const Desert := preload("res://scripts/desert.gd")

const CELL := 3.0
const WALL_HEIGHT := 4.0
const OUTER_HEIGHT := 8.0
const UPPER_HEIGHT := 4.0
const SLAB := 0.3
const QUAY_HEIGHT := 1.0
const UPPER_WALL := 3.0
const RAIL_HEIGHT := 1.3
const RAIL_THICKNESS := 0.12
const BLOCK := Vector3(2.2, 1.2, 2.2)
const PILLAR := 0.9

const SMALL_GROUND := [
	"XXXXXXXXXXXXXXXXXXXXX",
	"X......XnnnnnX......X",
	"X..A....nnFnn....B..X",
	"X.......nnnnn..o....X",
	"X#X.m..XXXXXXX.....cX",
	"X.....m......m#.XX..X",
	"Xc..............Xm..X",
	"XX..XXX.......XX..XXX",
	"XX..XXX.m...c.XX...XX",
	"X....XX..###..XX....X",
	"X........###........X",
	"X....XX..###..XX....X",
	"XX..XXX.......XX...XX",
	"XX..XXX....m..XX..mXX",
	"XX.....X......XX...XX",
	"X...m....c......X...X",
	"X..#...XXXXXXX....#.X",
	"XXXX..XsssssssX..XXXX",
	"XXXX...ssmssss...XXXX",
	"XXXXc..sssfsss..mXXXX",
	"XXXX...sssssss...XXXX",
	"XXXXXXXXXXXXXXXXXXXXX",
]
const SMALL_UPPER := [
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"         #..         ",
	"  >>>...........<<<  ",
	"         ..#         ",
	"                rrr  ",
	"                rrr  ",
	"                rrr  ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
	"                     ",
]
const DEPOT_GROUND := [
	"XXXXXXXXXXXXXXXXXXXXXXXXXXX",
	"X........XnnnnnnnXc.......X",
	"X..m......nnnnnnn......o..X",
	"X....A....nnnFnnn....B....X",
	"X......m.XnnnnnnnX.m......X",
	"X.c......XXX...XXX.....o..X",
	"X........XXX...XXX..m.....X",
	"X..XXX.............XX...XXX",
	"X...XX.m...###...m.XX...XXX",
	"X...XXXX.........XXXX...XXX",
	"X..mXXXX.........XXXX.m.XXX",
	"X...XXXX..c...o..XXXX...XXX",
	"X...XXXX.........XXXX...XXX",
	"X...........m....XXXXXX.XXX",
	"Xm..........o....XXXX...XXX",
	"X...XXXX....XXX..XXXX..mXXX",
	"X...XXXX.XXX............XXX",
	"X.m.XXXX..m...XX......XXXXX",
	"X...XXXX.........XXXX...XXX",
	"X...XXXXX.......XXXXX...XXX",
	"X...c................m..XXX",
	"X.......................XXX",
	"XXXX...XXXXXXXXXXX....XXXXX",
	"XXXX..sssssssssssss...XXXXX",
	"XXXXm.sssssssssssss..cXXXXX",
	"XXXX..ssssssfssssss...XXXXX",
	"XXXX..sssmsssssmsss...XXXXX",
	"XXXXXXXXXXXXXXXXXXXXXXXXXXX",
]
const DEPOT_UPPER := [
	"                           ",
	"                       ... ",
	"                       ... ",
	"                         ^ ",
	"      v                  ^ ",
	"      v                  ^ ",
	"      v                    ",
	"      ...                  ",
	"        .            rrr   ",
	"        .            rrr   ",
	"        .........    rrr   ",
	"        .........    rrr   ",
	"                ^    rrr   ",
	"                ^          ",
	"                ^          ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
]
const TRAIN_GROUND := [
	"XXXXXXXXXXXXXXXXXXXXXXXXXXX",
	"X.......XnnnnnnnnnX.......X",
	"X..m.....nnnnnnnnn.....m..X",
	"X.....c.XnnnnFnnnnX.......X",
	"X.......X..XXXXX..X..o....X",
	"X..vv..v...........v..vv..X",
	"XpCppOppMp.......pMppOppCpX",
	"Xppppppppp<.....>pppppppppX",
	"Xpklalkgwdww===LLLLgwwbwwpX",
	"Xppppppppp<......>ppppppppX",
	"X.XX...^.m........c.^.....X",
	"X=========================X",
	"X..........v.Xc.....X.....X",
	"X==hhhh==wwdw===hhhh======X",
	"X.......m..^..............X",
	"X....XX..........m..#.....X",
	"X.m..XX...o.........#...m.X",
	"X................o........X",
	"X....XX..c..........#..o..X",
	"X...mXX.............#.....X",
	"X....XXXX...m...XXXX#.....X",
	"X.....c...........m..XX...X",
	"XXXX...XXXXXXXXXXX....XXXXX",
	"XXXX..sssssssssssss...XXXXX",
	"XXXXm.sssssssssssss..cXXXXX",
	"XXXX..ssssssfssssss...XXXXX",
	"XXXX..sssmsssssmsss...XXXXX",
	"XXXXXXXXXXXXXXXXXXXXXXXXXXX",
]
const TRAIN_UPPER := [
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"   rrrrr   .<<<    rrrrr   ",
	"           .               ",
	"        tttt        rrrrr  ",
	"         .                 ",
	"         .                 ",
	"         .                 ",
	"         .                 ",
	"         tttt       rrrrrr ",
	"            .       rrrrrr ",
	"            ^       rrrrrr ",
	"            ^       rrrrrr ",
	"            ^       rrrrrr ",
	"                    rrrrrr ",
	"                    rrrrrr ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
	"                           ",
]
const SIROCCO_GROUND := [
	"XXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
	"XXXXXXXXXXXnnnnnnnXXXXXXXXXXX",
	"X.ppMpC.XXXnnnnnnnXX...m....X",
	"X.ppp2p.W..nnnFnnn...ppCpp..X",
	"X.Mpppp.X..nnnnnnn..>pp1pM..X",
	"X..^.^..D............pMppp..X",
	"X.......X.m............^...cX",
	"Xc..XX.mX....m..XXXX........X",
	"X..m....X.......XXXX...m....X",
	"X.......X..c....#####XXX....X",
	"XXX..XXXXXXXXDXX##XXXXXX....X",
	"XX...XXXXXX.....##XXXXXX.m..X",
	"XX...XXXXXX..XX.##XXXXXX....X",
	"XX.m.XXXXXXm....##XXXXXX....X",
	"XX...XXXXXX.....##XXXXXX...cX",
	"XX..........X..o##XXXXXX....X",
	"XX...XXXXXX.....##XXXXXX....X",
	"XX...XXXXXX......XXXXXXXm...X",
	"XX..mXXXXXX.m....XXXXXXX....X",
	"XX...XXXXXX......XXX...X....X",
	"XX...XXXXXX......XXX...D....X",
	"X.....XXXXXX...XXXXX.m.X..m.X",
	"X.....XXXXXX...XXXXX...X....X",
	"Xc....XXXXXX...XXXXX...XXXXXX",
	"X......................XXXXXX",
	"X..m...sssssssssssss..cXXXXXX",
	"XXXX...ssssssfssssss...XXXXXX",
	"XXXXXXXsssssssssssssXXXXXXXXX",
	"XXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
]
const SIROCCO_UPPER := [
	"                             ",
	"                             ",
	"                             ",
	"                             ",
	"                             ",
	"                             ",
	"                    v        ",
	"                    v        ",
	"                    v        ",
	"                .....        ",
	"   rr           ..           ",
	"  rrr           ..           ",
	"  rrr           ..           ",
	"  rrr           ..           ",
	"  rrr           ..           ",
	"  rrrrrrrrr     ..           ",
	"  rrr           ..           ",
	"  rrr           ^            ",
	"  rrr           ^            ",
	"  rrr           ^   rrr      ",
	"                    rrr      ",
	"                    rrr      ",
	"                             ",
	"                             ",
	"                             ",
	"                             ",
	"                             ",
	"                             ",
	"                             ",
]
## The maps, by id: name shown on the start screen, the two plans, and the
## theme of its surfaces and sky, if it has its own.
const MAPS := {
	"small": {"name": "Petite arène", "ground": SMALL_GROUND, "upper": SMALL_UPPER},
	"depot": {"name": "Dépôt", "ground": DEPOT_GROUND, "upper": DEPOT_UPPER},
	"train": {"name": "Train", "ground": TRAIN_GROUND, "upper": TRAIN_UPPER},
	"sirocco": {"name": "Sirocco", "ground": SIROCCO_GROUND, "upper": SIROCCO_UPPER, "theme": "desert"},
}
const PILE := 1.05  # half the width of a pile of crates
const DEFAULT_MAP := "train"
const FLOOR_CHARS := ".nsFfAB=D"
const QUAY_CHARS := "pMCO12"
const RAISED_CHARS := "pMCO12gwdblak"
## Of those, the ones with nothing standing on them.
const RAISED_FLOOR_CHARS := "p12gwdbla"
const RAMP_STEP := {"^": Vector2i(0, -1), "v": Vector2i(0, 1), "<": Vector2i(-1, 0), ">": Vector2i(1, 0)}

## Which of the MAPS to build: set it before the level enters the tree.
var map := DEFAULT_MAP
## Both plans, north to south.
var ground: Array[String] = []
var upper: Array[String] = []
## Where each end's team starts a round (and comes back in capture the flag).
var south_spawns: Array[Vector3] = []
var north_spawns: Array[Vector3] = []
## Centres of the free cells people can stand on, on both levels (y = 0, QUAY_HEIGHT or UPPER_HEIGHT).
var floor_points: Array[Vector3] = []
## Flag bases: blue (south), red (north).
var flag_bases: Array[Vector3] = []
## Bomb sites A and B, at the north end (the defenders' end).
var bomb_sites: Array[Vector3] = []
## Where piles of physics crates stand (4 crates each).
var crate_piles: Array[Vector3] = []
## Ramps, for the minimap: {rect: top-down Rect2 in metres, step: Vector2i uphill}.
var ramps: Array[Dictionary] = []
var player_start := Vector3.ZERO

var _nav_region: NavigationRegion3D
var _under_ramps := {}


func _ready() -> void:
	Surfaces.theme = theme_of(map)
	_read_plans()
	_nav_region = NavigationRegion3D.new()
	add_child(_nav_region)
	_build_ground()
	Train.new(self).build()
	if Surfaces.theme == "desert":
		Desert.new(self).build()
	_build_upper()
	_build_ramps()
	_build_railings()
	_build_lamps()
	_collect_points()
	_bake_navigation()


# ------------------------------------------------------------------- plans --

func _read_plans() -> void:
	var plans: Dictionary = MAPS.get(map, MAPS[DEFAULT_MAP])
	ground.assign(plans.ground)
	upper.assign(plans.upper)
	var sites := {}
	flag_bases = [Vector3.ZERO, Vector3.ZERO]
	for row in rows():
		for col in columns():
			var at := cell_center(col, row) + Vector3(0, floor_height(col, row), 0)
			match ground[row][col]:
				"f": flag_bases[0] = at
				"F": flag_bases[1] = at
				"1": sites["A"] = at
				"2": sites["B"] = at
				"A", "B", "a", "b": sites[ground[row][col].to_upper()] = at
				"c", "C": crate_piles.append(at)
				"s": south_spawns.append(at)
				"n": north_spawns.append(at)
	bomb_sites = [sites["A"], sites["B"]]
	player_start = flag_bases[0]


## "" for the maps with the ordinary look.
static func theme_of(map_id: String) -> String:
	return MAPS.get(map_id, {}).get("theme", "")


## Size on the ground of one of the MAPS, in metres (x = width, y = depth).
static func map_size(map_id: String) -> Vector2:
	var plan: Array = MAPS[map_id].ground
	return Vector2(plan[0].length(), plan.size()) * CELL


func columns() -> int:
	return ground[0].length()


func rows() -> int:
	return ground.size()


## Size of the whole map on the ground (x = width, y = depth along z).
func world_size() -> Vector2:
	return Vector2(columns() * CELL, rows() * CELL)


func is_wall_cell(col: int, row: int) -> bool:
	return ground[row][col] == "#" or ground[row][col] == "X"


## True on the quays and the wagons with a floor.
func is_raised(col: int, row: int) -> bool:
	return RAISED_CHARS.contains(ground[row][col])


## True when a railway runs along that row.
func has_tracks(row: int) -> bool:
	return ground[row].contains("=")


## Height of the ground level there: people walk on it, or something stands on it.
func floor_height(col: int, row: int) -> float:
	return QUAY_HEIGHT if is_raised(col, row) else 0.0


## True where people can stand at ground level.
func is_floor_cell(col: int, row: int) -> bool:
	return FLOOR_CHARS.contains(ground[row][col]) or RAISED_FLOOR_CHARS.contains(ground[row][col])


## What the upper plan has at that cell (" " outside the map).
func upper_at(col: int, row: int) -> String:
	if row < 0 or row >= rows() or col < 0 or col >= columns():
		return " "
	return upper[row][col]


## True where the upper level has a floor (walkable, carrying a wall, or a roof).
func has_upper_floor(col: int, row: int) -> bool:
	var ch := upper_at(col, row)
	return ch == "." or ch == "#" or ch == "r" or ch == "t"


func cell_center(col: int, row: int) -> Vector3:
	return Vector3((col - (columns() - 1) / 2.0) * CELL, 0.0, (row - (rows() - 1) / 2.0) * CELL)


## A random free floor point (either level) between min_distance and
## max_distance from `near`, measured on the map.
func random_floor_point(near: Vector3, min_distance: float, max_distance: float) -> Vector3:
	var candidates := floor_points.filter(func(p: Vector3) -> bool:
		var d := Vector2(p.x - near.x, p.z - near.z).length()
		return d >= min_distance and d <= max_distance)
	if candidates.is_empty():
		candidates = floor_points
	return candidates.pick_random()


# ------------------------------------------------------------------ ground --

func _build_ground() -> void:
	var size := world_size()
	static_box(Vector3(size.x, 1.0, size.y), Vector3(0, -0.5, 0), Surfaces.get_material(Surfaces.FLOOR))
	# Walls and buildings, merged into one box per horizontal run. Under the
	# upper floor, walls stop at its underside so the floor covers them.
	for row in rows():
		var col := 0
		while col < columns():
			var ch := ground[row][col]
			if ch != "#" and ch != "X":
				col += 1
				continue
			var covered := has_upper_floor(col, row)
			var end := col
			while end + 1 < columns() and ground[row][end + 1] == ch and has_upper_floor(end + 1, row) == covered:
				end += 1
			var height := OUTER_HEIGHT if ch == "X" else (UPPER_HEIGHT - SLAB if covered else WALL_HEIGHT)
			var center := (cell_center(col, row) + cell_center(end, row)) / 2.0
			center.y = height / 2.0
			static_box(Vector3((end - col + 1) * CELL, height, CELL), center, Surfaces.get_material(Surfaces.WALL))
			col = end + 1
	for row in rows():
		for col in columns():
			var base := floor_height(col, row)
			var at := cell_center(col, row) + Vector3(0, base, 0)
			match ground[row][col]:
				"m", "M":
					static_box(BLOCK, at + Vector3(0, BLOCK.y / 2.0, 0), Surfaces.get_material(Surfaces.METAL))
				"o", "O":
					var height := UPPER_HEIGHT - SLAB - base
					static_box(Vector3(PILLAR, height, PILLAR), at + Vector3(0, height / 2.0, 0), Surfaces.get_material(Surfaces.WALL))


# ------------------------------------------------------------------- upper --

## The upper floor (one slab per horizontal run of cells) and its walls.
func _build_upper() -> void:
	for row in rows():
		var col := 0
		while col < columns():
			if not has_upper_floor(col, row):
				col += 1
				continue
			var end := col
			var on_wagon := Train.kind_of(ground[row][col]) != ""
			while end + 1 < columns() and has_upper_floor(end + 1, row) and (Train.kind_of(ground[row][end + 1]) != "") == on_wagon:
				end += 1
			var center := (cell_center(col, row) + cell_center(end, row)) / 2.0
			center.y = UPPER_HEIGHT - SLAB / 2.0
			static_box(Vector3((end - col + 1) * CELL, SLAB, CELL), center,
				Surfaces.painted(Color(0.3, 0.31, 0.32)) if on_wagon else Surfaces.get_material(Surfaces.UPPER))
			col = end + 1
		col = 0
		while col < columns():
			if upper_at(col, row) != "#":
				col += 1
				continue
			var end := col
			while end + 1 < columns() and upper_at(end + 1, row) == "#":
				end += 1
			var center := (cell_center(col, row) + cell_center(end, row)) / 2.0
			center.y = UPPER_HEIGHT + UPPER_WALL / 2.0
			static_box(Vector3((end - col + 1) * CELL, UPPER_WALL, CELL), center, Surfaces.get_material(Surfaces.WALL))
			col = end + 1


## Each run of arrow cells makes a ramp: on the upper plan, from the floor to
## the upper floor, with a railing along each side; on the ground plan, from
## the floor to a quay or a wagon.
func _build_ramps() -> void:
	_build_ramps_of(upper, UPPER_HEIGHT)
	_build_ramps_of(ground, QUAY_HEIGHT)


func _build_ramps_of(plan: Array[String], height: float) -> void:
	var done := {}
	for row in rows():
		for col in columns():
			var ch := plan[row][col]
			if not RAMP_STEP.has(ch) or done.has(Vector2i(col, row)):
				continue
			var step: Vector2i = RAMP_STEP[ch]
			var foot := Vector2i(col, row)
			while _plan_at(plan, foot - step) == ch:
				foot -= step
			var cells: Array[Vector2i] = []
			var cell := foot
			while _plan_at(plan, cell) == ch:
				cells.append(cell)
				done[cell] = true
				_under_ramps[cell] = true
				cell += step
			_build_ramp(cells, step, height)


func _plan_at(plan: Array[String], cell: Vector2i) -> String:
	if cell.x < 0 or cell.y < 0 or cell.x >= columns() or cell.y >= rows():
		return " "
	return plan[cell.y][cell.x]


func _build_ramp(cells: Array[Vector2i], step: Vector2i, height: float) -> void:
	var run := cells.size() * CELL
	var slope := atan2(height, run)
	var length := sqrt(run * run + height * height)
	var thickness := 0.3
	var center := (cell_center(cells[0].x, cells[0].y) + cell_center(cells[-1].x, cells[-1].y)) / 2.0
	var along_x := step.x != 0
	var uphill := Vector3(step.x, 0, step.y)
	# Tilted so that the top face rises from the floor to the upper floor.
	var tilt := Basis(Vector3.BACK, slope * step.x) if along_x else Basis(Vector3.RIGHT, -slope * step.y)
	var ramp := static_box(Vector3(length, thickness, CELL) if along_x else Vector3(CELL, thickness, length),
		center + Vector3(0, height / 2.0 - thickness / 2.0 / cos(slope), 0), Surfaces.get_material(Surfaces.RAMP))
	ramp.basis = tilt
	# Railings on both sides, stopping short of the foot so their tilted
	# ends don't stick out at floor level.
	var side := Vector3(-step.y, 0, step.x)
	var rail_length := length - 1.2
	var slope_dir := uphill * cos(slope) + Vector3.UP * sin(slope)
	for edge: float in ([-1.0, 1.0] if height == UPPER_HEIGHT else []):
		var rail := static_box(Vector3(rail_length, RAIL_HEIGHT, RAIL_THICKNESS) if along_x else Vector3(RAIL_THICKNESS, RAIL_HEIGHT, rail_length),
			center + side * edge * (CELL / 2.0 - RAIL_THICKNESS / 2.0) + Vector3(0, height / 2.0 + RAIL_HEIGHT / 2.0, 0) + slope_dir * 0.6,
			Surfaces.get_material(Surfaces.METAL))
		rail.basis = tilt
		rail.set_meta("thin", true)  # shots can go through
	var rect_center := Vector2(center.x, center.z)
	var rect_size := Vector2(run, CELL) if along_x else Vector2(CELL, run)
	ramps.append({"rect": Rect2(rect_center - rect_size / 2.0, rect_size), "step": step})


## Along every edge of the upper floor that looks onto the void (or onto the
## side of a ramp), a solid railing. Runs of edges are merged.
func _build_railings() -> void:
	var material := Surfaces.get_material(Surfaces.METAL)
	for dir: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var lines := rows() if dir.x == 0 else columns()
		var length := columns() if dir.x == 0 else rows()
		for line in lines:
			var start := -1
			for i in length + 1:
				var col := i if dir.x == 0 else line
				var row := line if dir.x == 0 else i
				var needs := i < length and _needs_rail(col, row, dir)
				if needs and start < 0:
					start = i
				elif not needs and start >= 0:
					var a := Vector2i(start, line) if dir.x == 0 else Vector2i(line, start)
					var b := Vector2i(i - 1, line) if dir.x == 0 else Vector2i(line, i - 1)
					var mid := (cell_center(a.x, a.y) + cell_center(b.x, b.y)) / 2.0
					mid += Vector3(dir.x, 0, dir.y) * (CELL / 2.0 - RAIL_THICKNESS / 2.0)
					mid.y = UPPER_HEIGHT + RAIL_HEIGHT / 2.0
					var span := (i - start) * CELL
					var rail := static_box(Vector3(span, RAIL_HEIGHT, RAIL_THICKNESS) if dir.x == 0 else Vector3(RAIL_THICKNESS, RAIL_HEIGHT, span),
						mid, material)
					rail.set_meta("thin", true)
					start = -1


func _needs_rail(col: int, row: int, dir: Vector2i) -> bool:
	if upper_at(col, row) != ".":
		return false
	var next := Vector2i(col, row) + dir
	if next.x < 0 or next.y < 0 or next.x >= columns() or next.y >= rows():
		return false
	var ch := upper_at(next.x, next.y)
	if ch == " ":
		return ground[next.y][next.x] != "X"  # a building is higher than any railing
	# The top of a ramp leads onto this cell: no railing across it.
	return RAMP_STEP.has(ch) and RAMP_STEP[ch] != -dir


# ------------------------------------------------------------------ points --

func _collect_points() -> void:
	for row in rows():
		for col in columns():
			var at := cell_center(col, row)
			if is_floor_cell(col, row) and not _under_ramps.has(Vector2i(col, row)):
				floor_points.append(at + Vector3(0, floor_height(col, row), 0))
			if upper[row][col] == "." or upper[row][col] == "t":
				floor_points.append(at + Vector3(0, UPPER_HEIGHT, 0))


# ------------------------------------------------------------------ lights --

## Warm lamps on some of the wall faces that look onto a floor (both levels),
## and lights in the ceiling under the upper floor, which the sun doesn't reach.
func _build_lamps() -> void:
	var housing_material := StandardMaterial3D.new()
	housing_material.albedo_color = Color(0.1, 0.11, 0.13)
	housing_material.metallic = 0.6
	housing_material.roughness = 0.4
	var glow_material := StandardMaterial3D.new()
	glow_material.albedo_color = Color(1.0, 0.85, 0.6)
	glow_material.emission_enabled = true
	glow_material.emission = Color(1.0, 0.78, 0.5)
	glow_material.emission_energy_multiplier = 6.0
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(0.6, 0.14, 0.16)
	var glow_mesh := BoxMesh.new()
	glow_mesh.size = Vector3(0.5, 0.05, 0.05)
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(1.2, 0.04, 0.3)

	var directions := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	var count := 0
	for row in range(1, rows() - 1):
		for col in range(1, columns() - 1):
			# Ground level: lamps on the walls around floor cells.
			if is_floor_cell(col, row):
				for dir: Vector2i in directions:
					if not is_wall_cell(col + dir.x, row + dir.y) or (dir.x != 0 and has_tracks(row)):
						continue
					count += 1
					if count % 7 == 0:
						_wall_lamp(col, row, dir, 2.9 + 0.5 * floor_height(col, row), housing_mesh, housing_material, glow_mesh, glow_material)
			# Upper level: lamps on its walls.
			if upper_at(col, row) == ".":
				for dir: Vector2i in directions:
					if upper_at(col + dir.x, row + dir.y) == "#":
						_wall_lamp(col, row, dir, UPPER_HEIGHT + 2.3, housing_mesh, housing_material, glow_mesh, glow_material)
			# Under the upper floor: a ceiling light every few cells.
			if has_upper_floor(col, row) and is_floor_cell(col, row) and (col + 2 * row) % 4 == 0:
				var at := cell_center(col, row)
				var panel := MeshInstance3D.new()
				panel.mesh = panel_mesh
				panel.material_override = glow_material
				panel.position = at + Vector3(0, UPPER_HEIGHT - SLAB - 0.02, 0)
				panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(panel)
				var light := OmniLight3D.new()
				light.position = at + Vector3(0, UPPER_HEIGHT - SLAB - 0.4, 0)
				light.light_color = Color(1.0, 0.82, 0.6)
				light.light_energy = 1.3
				light.omni_range = 7.5
				light.omni_attenuation = 1.3
				add_child(light)


func _wall_lamp(col: int, row: int, dir: Vector2i, height: float, housing_mesh: Mesh, housing_material: Material,
		glow_mesh: Mesh, glow_material: Material) -> void:
	var normal := Vector3(-dir.x, 0, -dir.y)  # out of the wall, into the room
	var at := cell_center(col, row) - normal * (CELL / 2.0 - 0.09)
	at.y = height
	var lamp := Node3D.new()
	lamp.position = at
	lamp.rotation.y = atan2(normal.x, normal.z)
	add_child(lamp)
	var housing := MeshInstance3D.new()
	housing.mesh = housing_mesh
	housing.material_override = housing_material
	lamp.add_child(housing)
	var glow := MeshInstance3D.new()
	glow.mesh = glow_mesh
	glow.material_override = glow_material
	glow.position = Vector3(0, -0.06, 0.04)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.add_child(glow)
	var light := OmniLight3D.new()
	light.position = Vector3(0, -0.2, 0.35)
	light.light_color = Color(1.0, 0.78, 0.52)
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.omni_attenuation = 1.4
	lamp.add_child(light)


# ------------------------------------------------------------------ helpers --

func static_box(size: Vector3, pos: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()

	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = box_mesh
	mesh.material_override = material
	body.add_child(mesh)

	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

	body.position = pos
	if Surfaces.theme == "desert":
		pass  # wood and stone
	elif material == Surfaces.get_material(Surfaces.METAL) or material == Surfaces.get_material(Surfaces.RAMP):
		body.set_meta("metal", true)  # shots strike sparks from it
	add_solid(body)
	return body


## Children of the navigation region are what the navigation mesh is baked from.
func add_solid(body: StaticBody3D) -> void:
	_nav_region.add_child(body)


func _bake_navigation() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25
	nav_mesh.agent_radius = 0.75
	nav_mesh.agent_height = 2.0
	# Characters cannot step up ledges, only walk up slopes: keep this low.
	nav_mesh.agent_max_climb = 0.25
	nav_mesh.agent_max_slope = 35.0
	# The crates can move, so they are no static colliders: without this, the
	# paths would run straight through the piles.
	for pile in crate_piles:
		var around := NavigationObstacle3D.new()
		around.affect_navigation_mesh = true
		around.avoidance_enabled = false
		around.height = 2.0
		around.vertices = PackedVector3Array([Vector3(-PILE, 0, -PILE), Vector3(PILE, 0, -PILE),
			Vector3(PILE, 0, PILE), Vector3(-PILE, 0, PILE)])
		around.position = pile
		_nav_region.add_child(around)
	_nav_region.navigation_mesh = nav_mesh
	_nav_region.bake_navigation_mesh(false)
