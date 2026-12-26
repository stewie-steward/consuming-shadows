extends RefCounted
## A level from a seed: rooms along one path, two side branches, the lantern at the far end.
## One cell is one metre. Plain rules: no nodes, no engine randomness.
const Rng := preload("res://rules/rng.gd")
const W := 96
const H := 64
const WALL := 0
const FLOOR := 1
const FOREST := 0
const BAMBOO := 1
const SNOW := 2
const VILLAGE := 3
const MARSH := 4
const VOID := 5
const HAMLET := 6
const PADDY := 7
const SAKURA := 8
const LANDS: Array[int] = [FOREST, BAMBOO, SNOW, VILLAGE, MARSH, HAMLET, PADDY, SAKURA]
const ZONE_NAMES: Array[String] = ["Autumn forest", "Bamboo grove", "Snow pass", "Burnt village", "Black marsh", "The Void", "Lantern village", "Rice fields", "Blossom shrine"]
const SIDE_ROOMS := 5

var cells := PackedByteArray()
var rooms: Array = []                    ## [cx, cy, rx, ry, kind]  kind: 0 start, 1 fight, 2 side, 3 lantern
var start_x := 0.0
var start_y := 0.0
var end_x := 0.0
var end_y := 0.0
var zone := 0
var blocks: Array = []                   ## [x, y, w, h]: things that stand inside a room
var paths: Array = []                    ## [ax, ay, bx, by]: the middle lines of the corridors, for the picture
var _wide := 1                           ## half width of the corridors


## per zone: step between rooms (from, spread), room radius x (from, spread), y (from, spread), corridor half width, things in a room
const SHAPE := [
	[14, 5, 5, 4, 4, 4, 1, 0],
	[11, 3, 3, 3, 3, 3, 0, 0],
	[18, 3, 7, 3, 6, 3, 2, 5],
	[15, 4, 6, 3, 5, 3, 1, 3],
	[16, 4, 4, 3, 4, 3, 0, 2],
	[17, 3, 7, 2, 7, 2, 1, 4],
	[15, 4, 6, 3, 5, 3, 1, 3],
	[16, 4, 6, 3, 5, 3, 1, 3],
	[16, 4, 5, 3, 5, 3, 1, 3],
]


func build(rng: Rng, in_zone := FOREST) -> void:
	zone = in_zone
	cells.resize(W * H)
	cells.fill(WALL)
	rooms.clear()
	blocks.clear()
	paths.clear()
	var shape: Array = SHAPE[zone]
	_wide = shape[6]
	var x := 10
	var y := 14 + rng.below(H - 28)
	_room(x, y, 6, 5, 0)
	while x < W - 26:
		var nx: int = x + int(shape[0]) + rng.below(shape[1])
		var ny := clampi(y - 16 + rng.below(33), 10, H - 11)
		if zone == BAMBOO:                  # the path through the grove bends on the way
			var bx := (x + nx) / 2
			var by := clampi(y - 12 + rng.below(25), 6, H - 7)
			_corridor(x, y, bx, by, rng.below(2) == 0)
			_corridor(bx, by, nx, ny, rng.below(2) == 0)
		else:
			_corridor(x, y, nx, ny, rng.below(2) == 0)
		x = nx
		y = ny
		_room(x, y, int(shape[2]) + rng.below(shape[3]), int(shape[4]) + rng.below(shape[5]), 1)
	var lx := W - 10
	var ly := 14 + rng.below(H - 28)
	_corridor(x, y, lx, ly, true)
	_room(lx, ly, 9 if zone == VOID else 7, 9 if zone == VOID else 7, 3)
	# side chambers off rooms in the middle, each a place of its own: it may not touch another room
	var main_count := rooms.size()
	var sides := 0
	for attempt in 120:
		if sides >= SIDE_ROOMS:
			break
		var from: Array = rooms[1 + rng.below(maxi(1, main_count - 2))]
		var rx := 4 + rng.below(2)
		var ry := 3 + rng.below(2)
		var sx := clampi(int(from[0]) - 9 + rng.below(19), rx + 3, W - rx - 4)
		var sy := clampi(int(from[1]) + (-1 if rng.below(2) == 0 else 1) * (11 + rng.below(12)), ry + 3, H - ry - 4)
		var free := true
		for other: Array in rooms:
			if absi(sx - int(other[0])) <= rx + int(other[2]) + 1 and absi(sy - int(other[1])) <= ry + int(other[3]) + 1:
				free = false
		if not free:
			continue
		_corridor(int(from[0]), int(from[1]), sx, sy, false)
		_room(sx, sy, rx, ry, 2)
		sides += 1
	# rocks, ruins and pillars, never on the middle lines where the paths run
	for room: Array in rooms:
		if int(room[4]) != 1:
			continue
		for i in int(shape[7]):
			var bw := 3 if zone == VILLAGE or zone == HAMLET else 2
			var ox := 2 + rng.below(maxi(1, int(room[2]) - 3))
			var oy := 2 + rng.below(maxi(1, int(room[3]) - 3))
			var px := int(room[0]) + (ox if rng.below(2) == 0 else -ox - bw + 1)
			var py := int(room[1]) + (oy if rng.below(2) == 0 else -oy - 1)
			_block(px, py, bw, 2)
	var s: Array = rooms[0]
	start_x = int(s[0]) + 0.5
	start_y = int(s[1]) + 0.5
	end_x = lx + 0.5
	end_y = ly + 0.5


## only inside open ground with a free ring around it, so it can never close a way
func _block(x: int, y: int, w: int, h: int) -> void:
	for j in range(y - 2, y + h + 2):
		for i in range(x - 2, x + w + 2):
			if not open_cell(i, j):
				return
	for room: Array in rooms:
		if absi(x - int(room[0])) < 2 or absi(y - int(room[1])) < 2:
			if absi(x - int(room[0])) <= int(room[2]) and absi(y - int(room[1])) <= int(room[3]):
				return
	for j in range(y, y + h):
		for i in range(x, x + w):
			cells[j * W + i] = WALL
	blocks.append([x, y, w, h])


func _room(cx: int, cy: int, rx: int, ry: int, kind: int) -> void:
	rooms.append([cx, cy, rx, ry, kind])
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var dx := float(x - cx) / float(rx)
			var dy := float(y - cy) / float(ry)
			var inside := true
			if zone == MARSH or zone == VOID:                    # round islands and arenas
				inside = dx * dx + dy * dy <= 1.15
			elif zone != VILLAGE and zone != HAMLET and zone != PADDY:   # rounded corners; villages and fields are square
				inside = dx * dx * dx * dx + dy * dy * dy * dy <= 1.15
			if inside:
				_dig(x, y)


func _corridor(ax: int, ay: int, bx: int, by: int, x_first: bool) -> void:
	if x_first:
		_line(ax, ay, bx, ay)
		_line(bx, ay, bx, by)
	else:
		_line(ax, ay, ax, by)
		_line(ax, by, bx, by)


func _line(ax: int, ay: int, bx: int, by: int) -> void:
	paths.append([ax, ay, bx, by])
	for y in range(mini(ay, by) - _wide, maxi(ay, by) + _wide + 2):
		for x in range(mini(ax, bx) - _wide, maxi(ax, bx) + _wide + 2):
			_dig(x, y)


func _dig(x: int, y: int) -> void:
	if x >= 1 and y >= 1 and x < W - 1 and y < H - 1:
		cells[y * W + x] = FLOOR


func open_cell(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H and cells[y * W + x] == FLOOR


func open_at(x: float, y: float) -> bool:
	return open_cell(int(floor(x)), int(floor(y)))


## a body of radius r fits at this place
func fits(x: float, y: float, r: float) -> bool:
	return open_at(x - r, y - r) and open_at(x + r, y - r) and open_at(x - r, y + r) and open_at(x + r, y + r)


## a straight line that something this wide can walk without catching on a corner
func walkable(ax: float, ay: float, bx: float, by: float, r: float) -> bool:
	var dx := bx - ax
	var dy := by - ay
	var n := int(sqrt(dx * dx + dy * dy) * 4.0) + 1
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		if not fits(ax + dx * t, ay + dy * t, r):
			return false
	return true


## a straight line without a wall in it
func sees(ax: float, ay: float, bx: float, by: float) -> bool:
	var dx := bx - ax
	var dy := by - ay
	var n := int(sqrt(dx * dx + dy * dy) * 2.0) + 1
	for i in range(1, n):
		var t := float(i) / float(n)
		if not open_at(ax + dx * t, ay + dy * t):
			return false
	return true


## steps to (tx, ty) from every cell, -1 where there is no way; stops after `limit` steps
func flow(tx: int, ty: int, limit := 10000) -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(W * H)
	d.fill(-1)
	if not open_cell(tx, ty):
		return d
	var q := PackedInt32Array([ty * W + tx])
	d[ty * W + tx] = 0
	var head := 0
	while head < q.size():
		var c := q[head]
		head += 1
		var v := d[c]
		if v >= limit:
			continue
		for n in [c - 1, c + 1, c - W, c + W]:
			if d[n] < 0 and cells[n] == FLOOR:
				d[n] = v + 1
				q.append(n)
	return d


## the next point to walk to on the way the flow field describes: [x, y], or [] when there is no way
func step_along(d: PackedInt32Array, x: float, y: float) -> Array:
	var cx := int(floor(x))
	var cy := int(floor(y))
	if not open_cell(cx, cy):
		return []
	var best := d[cy * W + cx]
	if best < 0:
		return []
	var bx := cx
	var by := cy
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var nx := cx + ox
			var ny := cy + oy
			if not open_cell(nx, ny) or (ox != 0 and oy != 0 and not (open_cell(cx + ox, cy) and open_cell(cx, cy + oy))):
				continue
			var v := d[ny * W + nx]
			if v >= 0 and v < best:
				best = v
				bx = nx
				by = ny
	return [bx + 0.5, by + 0.5]
