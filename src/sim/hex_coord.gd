class_name HexCoord
extends RefCounted

## Pure axial hex coordinate helpers (pointy-top, odd-r offset layout).
## Axial coordinates are stored in Vector2i(q, r).

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(1, -1),
	Vector2i(0, -1),
	Vector2i(-1, 0),
	Vector2i(-1, 1),
	Vector2i(0, 1),
]


static func offset_to_axial(col: int, row: int) -> Vector2i:
	# Pointy-top odd-r: odd rows are shifted right by half a hex.
	var q: int = col - ((row - (row & 1)) >> 1)
	return Vector2i(q, row)


static func axial_to_offset(axial: Vector2i) -> Vector2i:
	var col: int = axial.x + ((axial.y - (axial.y & 1)) >> 1)
	return Vector2i(col, axial.y)


static func neighbors(axial: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dir: Vector2i in DIRECTIONS:
		result.append(axial + dir)
	return result


static func distance(a: Vector2i, b: Vector2i) -> int:
	var dq: int = a.x - b.x
	var dr: int = a.y - b.y
	var ds: int = -dq - dr
	return maxi(absi(dq), maxi(absi(dr), absi(ds)))


static func is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return distance(a, b) == 1


static func format_offset(axial: Vector2i) -> String:
	var off: Vector2i = axial_to_offset(axial)
	return "(%d, %d)" % [off.x, off.y]
