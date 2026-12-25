extends RefCounted
## mulberry32, the same generator as in our other games.
var a := 0


func _init(seed_value := 1) -> void:
	a = seed_value & 0xffffffff


func _mul(x: int, y: int) -> int:
	return ((x & 0xffff) * y + (((x >> 16) * y & 0xffff) << 16)) & 0xffffffff


func next() -> float:
	a = (a + 0x6D2B79F5) & 0xffffffff
	var t := _mul(a ^ (a >> 15), 1 | a)
	t = ((t + _mul(t ^ (t >> 7), 61 | t)) & 0xffffffff) ^ t
	return float(t ^ (t >> 14)) / 4294967296.0


func below(n: int) -> int:
	return int(next() * n)


func span(lo: float, hi: float) -> float:
	return lo + (hi - lo) * next()
