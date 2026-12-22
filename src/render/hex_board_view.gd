class_name HexBoardView
extends Node2D

## Pure presentation projection of MatchState onto a 2D greybox hex board.
## Reads simulation state only — never mutates game rules.

const COLOR_BG: Color = Color(0.106, 0.133, 0.173)
const COLOR_PLAINS: Color = Color(0.35, 0.43, 0.32)
const COLOR_PLAINS_PLAYER: Color = Color(0.24, 0.37, 0.52)
const COLOR_PLAINS_RIVAL: Color = Color(0.50, 0.25, 0.24)
const COLOR_MOUNTAIN: Color = Color(0.24, 0.27, 0.31)
const COLOR_LANDMARK: Color = Color(0.68, 0.52, 0.18)

const COLOR_BORDER_NEUTRAL: Color = Color(0.15, 0.18, 0.22)
const COLOR_BORDER_PLAYER: Color = Color(0.32, 0.67, 1.0)
const COLOR_BORDER_RIVAL: Color = Color(0.96, 0.38, 0.36)
const COLOR_BORDER_LANDMARK: Color = Color(1.0, 0.85, 0.35)

const COLOR_UNIT_PLAYER: Color = Color(0.24, 0.60, 0.98)
const COLOR_UNIT_PLAYER_EXHAUSTED: Color = Color(0.18, 0.34, 0.52)
const COLOR_UNIT_RIVAL: Color = Color(0.92, 0.29, 0.29)
const COLOR_UNIT_RIVAL_EXHAUSTED: Color = Color(0.52, 0.22, 0.22)

const COLOR_SELECT: Color = Color(1.0, 0.97, 0.72)
const COLOR_MOVE_FILL: Color = Color(0.25, 0.90, 0.65, 0.28)
const COLOR_MOVE_RING: Color = Color(0.32, 0.95, 0.72, 0.90)
const COLOR_ATTACK_FILL: Color = Color(1.0, 0.32, 0.22, 0.30)
const COLOR_ATTACK_RING: Color = Color(1.0, 0.45, 0.20, 0.95)
const COLOR_RIVAL_ACTIVITY: Color = Color(0.98, 0.72, 0.32, 0.65)

var layout: HexLayout = null
var state: MatchState = null
var has_selection: bool = false
var selected_coord: Vector2i = Vector2i.ZERO
var legal_moves: Array[Vector2i] = []
var legal_attacks: Array[Vector2i] = []


func configure(p_layout: HexLayout) -> void:
	layout = p_layout
	queue_redraw()


func refresh(
	p_state: MatchState,
	p_has_selection: bool,
	p_selected_coord: Vector2i,
	p_legal_moves: Array[Vector2i],
	p_legal_attacks: Array[Vector2i]
) -> void:
	state = p_state
	has_selection = p_has_selection
	selected_coord = p_selected_coord
	legal_moves = p_legal_moves
	legal_attacks = p_legal_attacks
	queue_redraw()


func _draw() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp_size), COLOR_BG, true)

	if state == null or layout == null:
		return

	var font: Font = ThemeDB.fallback_font

	# Pass 1: Base tiles, terrain, ownership borders, features, buildings.
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		var center: Vector2 = layout.axial_to_pixel(coord)
		_draw_tile(tile, center, font)

	# Pass 2: Rival last-turn activity accents.
	for rival_coord: Vector2i in state.last_rival_coords:
		if state.tiles.has(rival_coord):
			var center: Vector2 = layout.axial_to_pixel(rival_coord)
			var poly: PackedVector2Array = _closed_poly(layout.hex_polygon(center, 0.91))
			draw_polyline(poly, COLOR_RIVAL_ACTIVITY, 2.5, true)

	# Pass 3: Legal move and attack highlights.
	for move_coord: Vector2i in legal_moves:
		var center: Vector2 = layout.axial_to_pixel(move_coord)
		var fill_poly: PackedVector2Array = layout.hex_polygon(center, 0.88)
		draw_colored_polygon(fill_poly, COLOR_MOVE_FILL)
		draw_polyline(_closed_poly(fill_poly), COLOR_MOVE_RING, 2.5, true)

	for atk_coord: Vector2i in legal_attacks:
		var center: Vector2 = layout.axial_to_pixel(atk_coord)
		var fill_poly: PackedVector2Array = layout.hex_polygon(center, 0.90)
		draw_colored_polygon(fill_poly, COLOR_ATTACK_FILL)
		draw_polyline(_closed_poly(fill_poly), COLOR_ATTACK_RING, 3.0, true)

	# Pass 4: Units on top of tiles and highlights.
	for coord: Vector2i in state.tile_coords:
		var unit: UnitState = state.get_unit_at(coord)
		if unit != null:
			var center: Vector2 = layout.axial_to_pixel(coord)
			_draw_unit(unit, center, font)

	# Pass 5: Selected hex outline on top of everything.
	if has_selection and state.tiles.has(selected_coord):
		var sel_center: Vector2 = layout.axial_to_pixel(selected_coord)
		var sel_poly: PackedVector2Array = _closed_poly(layout.hex_polygon(sel_center, 0.97))
		draw_polyline(sel_poly, COLOR_SELECT, 4.0, true)


func _draw_tile(tile: TileState, center: Vector2, font: Font) -> void:
	var outer_poly: PackedVector2Array = layout.hex_polygon(center, 0.96)
	var fill_color: Color = _tile_fill_color(tile)
	draw_colored_polygon(outer_poly, fill_color)
	draw_polyline(_closed_poly(outer_poly), COLOR_BORDER_NEUTRAL, 2.0, true)

	# Ownership inner border
	if tile.owner_id == MatchState.NATION_PLAYER:
		var inner: PackedVector2Array = _closed_poly(layout.hex_polygon(center, 0.86))
		draw_polyline(inner, COLOR_BORDER_PLAYER, 3.0, true)
	elif tile.owner_id == MatchState.NATION_RIVAL:
		var inner: PackedVector2Array = _closed_poly(layout.hex_polygon(center, 0.86))
		draw_polyline(inner, COLOR_BORDER_RIVAL, 3.0, true)

	# Terrain / Feature emblems
	if tile.terrain == TileState.Terrain.MOUNTAIN:
		_draw_mountain_icon(center)
	elif tile.feature == TileState.Feature.LANDMARK:
		_draw_landmark_icon(center, font)
	elif tile.feature == TileState.Feature.CAPITAL:
		_draw_capital_icon(center, tile.owner_id, font)

	# Building emblem (Mine)
	if tile.building == TileState.Building.MINE:
		_draw_mine_icon(center, font)


func _tile_fill_color(tile: TileState) -> Color:
	if tile.terrain == TileState.Terrain.MOUNTAIN:
		return COLOR_MOUNTAIN
	if tile.feature == TileState.Feature.LANDMARK:
		return COLOR_LANDMARK
	if tile.owner_id == MatchState.NATION_PLAYER:
		return COLOR_PLAINS_PLAYER
	if tile.owner_id == MatchState.NATION_RIVAL:
		return COLOR_PLAINS_RIVAL
	return COLOR_PLAINS


func _draw_mountain_icon(center: Vector2) -> void:
	var peak_main: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -18.0),
		center + Vector2(18.0, 14.0),
		center + Vector2(-18.0, 14.0),
	])
	draw_colored_polygon(peak_main, Color(0.45, 0.49, 0.55))
	var snow_cap: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -18.0),
		center + Vector2(6.5, -6.0),
		center + Vector2(-6.5, -6.0),
	])
	draw_colored_polygon(snow_cap, Color(0.84, 0.88, 0.92))


func _draw_landmark_icon(center: Vector2, font: Font) -> void:
	var ring_poly: PackedVector2Array = _closed_poly(layout.hex_polygon(center, 0.85))
	draw_polyline(ring_poly, COLOR_BORDER_LANDMARK, 3.0, true)

	var diamond: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -17.0),
		center + Vector2(13.0, 0.0),
		center + Vector2(0.0, 17.0),
		center + Vector2(-13.0, 0.0),
	])
	draw_colored_polygon(diamond, Color(1.0, 0.88, 0.42, 0.85))

	# Draw hold-round pips along bottom of landmark hex
	var target: int = state.tuning.landmark_hold_rounds
	var spacing: float = 9.0
	var start_x: float = center.x - float(target - 1) * spacing * 0.5
	var pip_y: float = center.y + 26.0
	var pip_color: Color = Color(0.85, 0.85, 0.85)
	if state.landmark_holder_id == MatchState.NATION_PLAYER:
		pip_color = COLOR_BORDER_PLAYER
	elif state.landmark_holder_id == MatchState.NATION_RIVAL:
		pip_color = COLOR_BORDER_RIVAL

	for i: int in range(target):
		var pos: Vector2 = Vector2(start_x + float(i) * spacing, pip_y)
		if i < state.landmark_hold_rounds:
			draw_circle(pos, 3.5, pip_color)
		else:
			draw_arc(pos, 3.5, 0.0, TAU, 12, Color(0.18, 0.16, 0.10), 1.5, true)

	_draw_centered_text(font, center + Vector2(0.0, -23.0), "LANDMARK", 9, Color(1.0, 0.96, 0.78))


func _draw_capital_icon(center: Vector2, owner_id: int, font: Font) -> void:
	var accent: Color = COLOR_BORDER_PLAYER if owner_id == MatchState.NATION_PLAYER else COLOR_BORDER_RIVAL
	var crown: PackedVector2Array = PackedVector2Array([
		center + Vector2(-14.0, 8.0),
		center + Vector2(-14.0, -6.0),
		center + Vector2(-6.0, 1.0),
		center + Vector2(0.0, -10.0),
		center + Vector2(6.0, 1.0),
		center + Vector2(14.0, -6.0),
		center + Vector2(14.0, 8.0),
	])
	draw_colored_polygon(crown, accent.lightened(0.25))
	_draw_centered_text(font, center + Vector2(0.0, 24.0), "CAPITAL", 9, Color(0.95, 0.97, 1.0))


func _draw_mine_icon(center: Vector2, font: Font) -> void:
	var badge_rect: Rect2 = Rect2(center + Vector2(-21.0, 10.0), Vector2(42.0, 16.0))
	draw_rect(badge_rect, Color(0.16, 0.14, 0.10, 0.88), true)
	draw_rect(badge_rect, Color(0.92, 0.72, 0.30), false, 1.5)
	var label: String = "M +%d" % state.tuning.mine_prod_per_turn
	_draw_centered_text(font, center + Vector2(0.0, 22.0), label, 10, Color(1.0, 0.86, 0.45))


func _draw_unit(unit: UnitState, center: Vector2, font: Font) -> void:
	var fill: Color
	if unit.owner_id == MatchState.NATION_PLAYER:
		fill = COLOR_UNIT_PLAYER_EXHAUSTED if unit.has_acted else COLOR_UNIT_PLAYER
	else:
		fill = COLOR_UNIT_RIVAL_EXHAUSTED if unit.has_acted else COLOR_UNIT_RIVAL

	var token_center: Vector2 = center + Vector2(0.0, -4.0)
	var radius: float = 17.0
	draw_circle(token_center, radius + 2.0, Color(0.08, 0.10, 0.14, 0.9))
	draw_circle(token_center, radius, fill)

	var ring_color: Color = Color(0.95, 0.98, 1.0) if not unit.has_acted else Color(0.55, 0.58, 0.62)
	draw_arc(token_center, radius, 0.0, TAU, 24, ring_color, 2.0, true)

	# HP text inside token
	var hp_text: String = "%d" % unit.hp
	_draw_centered_text(font, token_center + Vector2(0.0, 5.0), hp_text, 14, Color.WHITE)

	# Mini HP bar below token
	var bar_w: float = 34.0
	var bar_h: float = 5.0
	var bar_pos: Vector2 = Vector2(center.x - bar_w * 0.5, center.y + 15.0)
	var hp_ratio: float = clampf(float(unit.hp) / float(maxi(unit.max_hp, 1)), 0.0, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.10, 0.12, 0.15), true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), Color(0.32, 0.90, 0.42), true)

	# Exhausted indicator dot/label
	if unit.has_acted:
		_draw_centered_text(font, center + Vector2(0.0, -24.0), "DONE", 8, Color(0.75, 0.78, 0.82))


func _draw_centered_text(font: Font, pos: Vector2, text: String, size: int, color: Color) -> void:
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	draw_string(font, Vector2(pos.x - text_size.x * 0.5, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _closed_poly(poly: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = poly.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed
