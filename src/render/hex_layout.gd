class_name HexLayout
extends RefCounted

## Pointy-top hex geometry helpers for converting between axial coordinates
## and 2D screen/world coordinates.

const SQRT3: float = 1.7320508075688772

var hex_radius: float = 48.0
var origin: Vector2 = Vector2(215.0, 145.0)


func _init(p_hex_radius: float = 48.0, p_origin: Vector2 = Vector2(215.0, 145.0)) -> void:
	hex_radius = p_hex_radius
	origin = p_origin


func axial_to_pixel(axial: Vector2i) -> Vector2:
	var q: float = float(axial.x)
	var r: float = float(axial.y)
	var x: float = origin.x + hex_radius * SQRT3 * (q + r * 0.5)
	var y: float = origin.y + hex_radius * 1.5 * r
	return Vector2(x, y)


func pixel_to_axial(point: Vector2) -> Vector2i:
	var local: Vector2 = point - origin
	var qf: float = (SQRT3 / 3.0 * local.x - 1.0 / 3.0 * local.y) / hex_radius
	var rf: float = (2.0 / 3.0 * local.y) / hex_radius
	return _axial_round(qf, rf)


func hex_polygon(center: Vector2, radius_scale: float = 1.0) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var r: float = hex_radius * radius_scale
	for i: int in range(6):
		var angle_rad: float = deg_to_rad(60.0 * float(i) - 30.0)
		pts.append(center + Vector2(cos(angle_rad) * r, sin(angle_rad) * r))
	return pts


func get_board_bounds(tile_coords: Array[Vector2i]) -> Rect2:
	if tile_coords.is_empty():
		return Rect2(origin, Vector2.ZERO)
	var first: Vector2 = axial_to_pixel(tile_coords[0])
	var min_x: float = first.x
	var max_x: float = first.x
	var min_y: float = first.y
	var max_y: float = first.y
	for coord: Vector2i in tile_coords:
		var p: Vector2 = axial_to_pixel(coord)
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var pad: float = hex_radius * 1.4
	return Rect2(
		Vector2(min_x - pad, min_y - pad),
		Vector2((max_x - min_x) + pad * 2.0, (max_y - min_y) + pad * 2.0)
	)


func _axial_round(qf: float, rf: float) -> Vector2i:
	var sf: float = -qf - rf
	var rq: float = roundf(qf)
	var rr: float = roundf(rf)
	var rs: float = roundf(sf)

	var q_diff: float = absf(rq - qf)
	var r_diff: float = absf(rr - rf)
	var s_diff: float = absf(rs - sf)

	if q_diff > r_diff and q_diff > s_diff:
		rq = -rr - rs
	elif r_diff > s_diff:
		rr = -rq - rs

	return Vector2i(int(rq), int(rr))
