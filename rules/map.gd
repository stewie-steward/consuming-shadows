extends RefCounted
## A level from a seed: rooms along one path, two side branches, the lantern at the far end.
## One cell is one metre. Plain rules: no nodes, no engine randomness.
const Rng := preload("res://rules/rng.gd")
const W := 96
const H := 64
const WALL := 0
const FLOOR := 1

var cells := PackedByteArray()
var rooms: Array = []                    ## [cx, cy, rx, ry, kind]  kind: 0 start, 1 fight, 2 side, 3 lantern
var start_x := 0.0
var start_y := 0.0
var end_x := 0.0
var end_y := 0.0


func build(rng: Rng) -> void:
	cells.resize(W * H)
	cells.fill(WALL)
	rooms.clear()
	var x := 10
	var y := 14 + rng.below(H - 28)
	_room(x, y, 6, 5, 0)
	var n := 0
	while x < W - 24:
		var nx := x + 14 + rng.below(5)
		var ny := clampi(y - 16 + rng.below(33), 10, H - 11)
		_corridor(x, y, nx, ny, rng.below(2) == 0)
		x = nx
		y = ny
		_room(x, y, 5 + rng.below(4), 4 + rng.below(4), 1)
		n += 1
	var lx := W - 10
	var ly := 14 + rng.below(H - 28)
	_corridor(x, y, lx, ly, true)
	_room(lx, ly, 7, 7, 3)
	# two side branches off rooms in the middle
	var main_count := rooms.size()
	for b in 2:
		var from: Array = rooms[1 + rng.below(maxi(1, main_count - 2))]
		var sx := clampi(int(from[0]) - 4 + rng.below(9), 8, W - 9)
		var up: bool = int(from[1]) > H / 2
		if b == 1:
			up = not up
		var sy := clampi(int(from[1]) + (-18 if up else 18), 7, H - 8)
		_corridor(int(from[0]), int(from[1]), sx, sy, false)
		_room(sx, sy, 5, 4, 2)
	var s: Array = rooms[0]
	start_x = int(s[0]) + 0.5
	start_y = int(s[1]) + 0.5
	end_x = lx + 0.5
	end_y = ly + 0.5


func _room(cx: int, cy: int, rx: int, ry: int, kind: int) -> void:
	rooms.append([cx, cy, rx, ry, kind])
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var dx := float(x - cx) / float(rx)
			var dy := float(y - cy) / float(ry)
			if dx * dx * dx * dx + dy * dy * dy * dy <= 1.15:      # rounded corners
				_dig(x, y)


func _corridor(ax: int, ay: int, bx: int, by: int, x_first: bool) -> void:
	if x_first:
		_line(ax, ay, bx, ay)
		_line(bx, ay, bx, by)
	else:
		_line(ax, ay, ax, by)
		_line(ax, by, bx, by)


func _line(ax: int, ay: int, bx: int, by: int) -> void:
	for y in range(mini(ay, by) - 1, maxi(ay, by) + 3):
		for x in range(mini(ax, bx) - 1, maxi(ax, bx) + 3):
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
