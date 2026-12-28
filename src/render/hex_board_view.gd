class_name HexBoardView
extends Node2D

## Pure presentation projection of MatchState onto a 2D greybox hex board.
## Reads simulation state only — never mutates game rules.

const COLOR_BG: Color = Color(0.106, 0.133, 0.173)
const COLOR_PLAINS: Color = Color(0.35, 0.44, 0.32)
const COLOR_FOREST: Color = Color(0.20, 0.34, 0.22)
const COLOR_HILLS: Color = Color(0.47, 0.42, 0.28)
const COLOR_MOUNTAIN: Color = Color(0.24, 0.27, 0.31)
const COLOR_LANDMARK: Color = Color(0.68, 0.52, 0.18)

const COLOR_OWNER_TINT_PLAYER: Color = Color(0.22, 0.45, 0.72)
const COLOR_OWNER_TINT_RIVAL: Color = Color(0.68, 0.24, 0.24)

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

var has_hover_attack: bool = false
var hover_attack_coord: Vector2i = Vector2i.ZERO
var hover_combat_preview: Dictionary = {}

# Presentation-only transient visual effects (never affect simulation).
var _floating_texts: Array[Dictionary] = []
var _action_trails: Array[Dictionary] = []


func configure(p_layout: HexLayout) -> void:
	layout = p_layout
	queue_redraw()


func refresh(
	p_state: MatchState,
	p_has_selection: bool,
	p_selected_coord: Vector2i,
	p_legal_moves: Array[Vector2i],
	p_legal_attacks: Array[Vector2i],
	p_has_hover_attack: bool = false,
	p_hover_attack_coord: Vector2i = Vector2i.ZERO,
	p_hover_combat_preview: Dictionary = {}
) -> void:
	state = p_state
	has_selection = p_has_selection
	selected_coord = p_selected_coord
	legal_moves = p_legal_moves
	legal_attacks = p_legal_attacks
	has_hover_attack = p_has_hover_attack
	hover_attack_coord = p_hover_attack_coord
	hover_combat_preview = p_hover_combat_preview
	queue_redraw()


func add_floating_text(coord: Vector2i, text: String, color: Color, y_offset: float = -18.0) -> void:
	if layout == null:
		return
	var base_pos: Vector2 = layout.axial_to_pixel(coord) + Vector2(0.0, y_offset)
	_floating_texts.append({
		"pos": base_pos,
		"text": text,
		"color": color,
		"elapsed": 0.0,
		"duration": 0.75,
	})
	queue_redraw()


func add_action_trail(from_coord: Vector2i, to_coord: Vector2i, color: Color, is_ranged: bool = false) -> void:
	if layout == null:
		return
	_action_trails.append({
		"from": layout.axial_to_pixel(from_coord),
		"to": layout.axial_to_pixel(to_coord),
		"color": color,
		"is_ranged": is_ranged,
		"elapsed": 0.0,
		"duration": 0.36 if is_ranged else 0.30,
	})
	queue_redraw()


func clear_effects() -> void:
	_floating_texts.clear()
	_action_trails.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if _floating_texts.is_empty() and _action_trails.is_empty():
		return

	for i: int in range(_floating_texts.size() - 1, -1, -1):
		var item: Dictionary = _floating_texts[i]
		item["elapsed"] = (item["elapsed"] as float) + delta
		if (item["elapsed"] as float) >= (item["duration"] as float):
			_floating_texts.remove_at(i)

	for i: int in range(_action_trails.size() - 1, -1, -1):
		var trail: Dictionary = _action_trails[i]
		trail["elapsed"] = (trail["elapsed"] as float) + delta
		if (trail["elapsed"] as float) >= (trail["duration"] as float):
			_action_trails.remove_at(i)

	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2(-2400.0, -2400.0), Vector2(6400.0, 6400.0)), COLOR_BG, true)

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

	# Pass 4: Brief move/attack action trails.
	for trail: Dictionary in _action_trails:
		var t_elapsed: float = trail["elapsed"] as float
		var t_dur: float = trail["duration"] as float
		var alpha: float = clampf(1.0 - (t_elapsed / t_dur), 0.0, 1.0)
		var col: Color = trail["color"] as Color
		col.a *= alpha
		var p_from: Vector2 = trail["from"] as Vector2
		var p_to: Vector2 = trail["to"] as Vector2
		var ranged_trail: bool = trail.get("is_ranged", false) as bool
		if ranged_trail:
			draw_line(p_from, p_to, col, 3.0, true)
			var dir: Vector2 = (p_to - p_from).normalized()
			var perp: Vector2 = Vector2(-dir.y, dir.x)
			var arrow_head: PackedVector2Array = PackedVector2Array([
				p_to,
				p_to - dir * 11.0 + perp * 5.0,
				p_to - dir * 11.0 - perp * 5.0,
			])
			draw_colored_polygon(arrow_head, col)
		else:
			draw_line(p_from, p_to, col, 4.0, true)
			draw_circle(p_to, 6.0, col)

	# Pass 5: Units on top of tiles and highlights.
	for coord: Vector2i in state.tile_coords:
		var unit: UnitState = state.get_unit_at(coord)
		if unit != null:
			var center: Vector2 = layout.axial_to_pixel(coord)
			_draw_unit(unit, center, font)

	# Pass 6: Selected hex outline on top of units.
	if has_selection and state.tiles.has(selected_coord):
		var sel_center: Vector2 = layout.axial_to_pixel(selected_coord)
		var sel_poly: PackedVector2Array = _closed_poly(layout.hex_polygon(sel_center, 0.97))
		draw_polyline(sel_poly, COLOR_SELECT, 4.0, true)

	# Pass 7: Hovered combat preview callout on target hex.
	if has_hover_attack and hover_combat_preview.get("valid", false) as bool:
		_draw_combat_preview_badge(hover_attack_coord, hover_combat_preview, font)

	# Pass 8: Floating damage/action text popups.
	for item: Dictionary in _floating_texts:
		var elapsed: float = item["elapsed"] as float
		var dur: float = item["duration"] as float
		var ratio: float = clampf(elapsed / dur, 0.0, 1.0)
		var pos: Vector2 = (item["pos"] as Vector2) + Vector2(0.0, -26.0 * ratio)
		var col: Color = item["color"] as Color
		col.a = clampf(1.0 - ratio * ratio, 0.0, 1.0)
		var text: String = item["text"] as String
		_draw_centered_text(font, pos + Vector2(1.0, 1.0), text, 13, Color(0.0, 0.0, 0.0, col.a))
		_draw_centered_text(font, pos, text, 13, col)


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

	# Terrain emblems
	if tile.terrain == TileState.Terrain.MOUNTAIN:
		_draw_mountain_icon(center)
	elif tile.terrain == TileState.Terrain.FOREST:
		_draw_forest_icon(center)
	elif tile.terrain == TileState.Terrain.HILLS:
		_draw_hills_icon(center)

	# Feature emblems
	if tile.feature == TileState.Feature.LANDMARK:
		_draw_landmark_icon(center, font)
	elif tile.feature == TileState.Feature.CAPITAL:
		_draw_capital_icon(center, tile.owner_id, font)

	# Building & resource visuals
	match tile.building:
		TileState.Building.FARM:
			_draw_farm_visual(tile, center, font)
		TileState.Building.MINE:
			_draw_mine_visual(tile, center, font)
		TileState.Building.WATCHTOWER:
			_draw_watchtower_visual(tile, center, font)
		_:
			pass


func _tile_fill_color(tile: TileState) -> Color:
	if tile.terrain == TileState.Terrain.MOUNTAIN:
		return COLOR_MOUNTAIN
	if tile.feature == TileState.Feature.LANDMARK:
		return COLOR_LANDMARK

	var base: Color = COLOR_PLAINS
	match tile.terrain:
		TileState.Terrain.FOREST:
			base = COLOR_FOREST
		TileState.Terrain.HILLS:
			base = COLOR_HILLS
		_:
			base = COLOR_PLAINS

	if tile.owner_id == MatchState.NATION_PLAYER:
		return base.lerp(COLOR_OWNER_TINT_PLAYER, 0.38)
	if tile.owner_id == MatchState.NATION_RIVAL:
		return base.lerp(COLOR_OWNER_TINT_RIVAL, 0.38)
	return base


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


func _draw_forest_icon(center: Vector2) -> void:
	var tree_color: Color = Color(0.14, 0.48, 0.24, 0.85)
	var offsets: Array[Vector2] = [Vector2(-11.0, 2.0), Vector2(11.0, 2.0), Vector2(0.0, -9.0)]
	for off: Vector2 in offsets:
		var base: Vector2 = center + off
		var tri: PackedVector2Array = PackedVector2Array([
			base + Vector2(0.0, -9.0),
			base + Vector2(7.0, 5.0),
			base + Vector2(-7.0, 5.0),
		])
		draw_colored_polygon(tri, tree_color)


func _draw_hills_icon(center: Vector2) -> void:
	var ridge_color: Color = Color(0.68, 0.60, 0.40, 0.82)
	draw_arc(center + Vector2(-8.0, 6.0), 11.0, PI, TAU, 12, ridge_color, 2.5, true)
	draw_arc(center + Vector2(9.0, 8.0), 9.0, PI, TAU, 12, ridge_color, 2.5, true)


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
	var nation: NationState = state.get_nation(owner_id)
	var tier: int = nation.capital_tier if nation != null else 1

	# Tier 3 Citadel golden aura ring
	if tier >= 3:
		var citadel_ring: PackedVector2Array = _closed_poly(layout.hex_polygon(center, 0.78))
		draw_polyline(citadel_ring, Color(1.0, 0.86, 0.36, 0.85), 2.5, true)
	elif tier == 2:
		var keep_ring: PackedVector2Array = _closed_poly(layout.hex_polygon(center, 0.76))
		draw_polyline(keep_ring, accent.lightened(0.35), 2.0, true)

	if tier == 1:
		# Tier 1 Settlement: modest hall + banner
		var hall: PackedVector2Array = PackedVector2Array([
			center + Vector2(-11.0, 8.0),
			center + Vector2(-11.0, -2.0),
			center + Vector2(0.0, -10.0),
			center + Vector2(11.0, -2.0),
			center + Vector2(11.0, 8.0),
		])
		draw_colored_polygon(hall, accent.lightened(0.22))
	elif tier == 2:
		# Tier 2 Keep: fortified stone battlements
		draw_rect(Rect2(center + Vector2(-13.0, -4.0), Vector2(26.0, 12.0)), accent.lightened(0.22), true)
		draw_rect(Rect2(center + Vector2(-13.0, -10.0), Vector2(6.0, 6.0)), accent.lightened(0.32), true)
		draw_rect(Rect2(center + Vector2(-3.0, -12.0), Vector2(6.0, 8.0)), accent.lightened(0.38), true)
		draw_rect(Rect2(center + Vector2(7.0, -10.0), Vector2(6.0, 6.0)), accent.lightened(0.32), true)
	else:
		# Tier 3 Citadel: grand crowned fortress with golden trim
		var citadel: PackedVector2Array = PackedVector2Array([
			center + Vector2(-16.0, 9.0),
			center + Vector2(-16.0, -6.0),
			center + Vector2(-8.0, 0.0),
			center + Vector2(0.0, -14.0),
			center + Vector2(8.0, 0.0),
			center + Vector2(16.0, -6.0),
			center + Vector2(16.0, 9.0),
		])
		draw_colored_polygon(citadel, accent.lightened(0.28))
		draw_polyline(_closed_poly(citadel), Color(1.0, 0.88, 0.42), 1.8, true)

	var tier_tag: String = "T%d %s" % [tier, state.get_capital_tier_name(tier).to_upper()]
	_draw_centered_text(font, center + Vector2(0.0, 24.0), tier_tag, 8, Color(0.96, 0.98, 1.0))

	if nation != null and nation.is_capital_upgrading():
		var upg_ring: PackedVector2Array = _closed_poly(layout.hex_polygon(center, 0.82))
		draw_polyline(upg_ring, Color(1.0, 0.78, 0.25, 0.90), 2.2, true)
		var upg_rect: Rect2 = Rect2(center + Vector2(-24.0, -31.0), Vector2(48.0, 14.0))
		draw_rect(upg_rect, Color(0.14, 0.12, 0.08, 0.94), true)
		draw_rect(upg_rect, Color(1.0, 0.78, 0.25), false, 1.4)
		_draw_centered_text(
			font,
			center + Vector2(0.0, -21.0),
			"UPG %dT" % nation.capital_upgrade_turns_remaining,
			9,
			Color(1.0, 0.90, 0.45)
		)


func _draw_farm_visual(tile: TileState, center: Vector2, font: Font) -> void:
	var building_alpha: float = 0.42 if tile.is_under_construction() else 0.94
	var base: Vector2 = center + Vector2(0.0, -2.0)
	var red: Color = Color(0.90, 0.24, 0.24, building_alpha)
	var shine: Color = Color(1.0, 0.70, 0.66, building_alpha * 0.85)
	var stem: Color = Color(0.56, 0.36, 0.20, building_alpha)
	var leaf_col: Color = Color(0.38, 0.88, 0.42, building_alpha)
	draw_circle(base + Vector2(-3.5, 1.5), 6.8, red)
	draw_circle(base + Vector2(3.5, 1.5), 6.8, red)
	draw_circle(base + Vector2(0.0, 4.2), 5.6, red)
	draw_circle(base + Vector2(-4.8, -1.0), 2.0, shine)
	draw_line(base + Vector2(0.0, -4.2), base + Vector2(1.2, -10.5), stem, 2.4, true)
	var leaf: PackedVector2Array = PackedVector2Array([
		base + Vector2(1.2, -8.5),
		base + Vector2(8.0, -10.8),
		base + Vector2(9.2, -6.4),
		base + Vector2(3.4, -5.2),
	])
	draw_colored_polygon(leaf, leaf_col)

	if tile.is_under_construction():
		_draw_construction_pill(center, font, tile.construction_turns_remaining)
	else:
		var yield_val: int = state.get_farm_yield_for_terrain(tile.terrain)
		_draw_resource_pill(
			center,
			font,
			"+%d" % yield_val,
			Color(0.38, 0.84, 0.44),
			Color(0.68, 0.98, 0.68),
			"food"
		)


func _draw_mine_visual(tile: TileState, center: Vector2, font: Font) -> void:
	var building_alpha: float = 0.42 if tile.is_under_construction() else 0.94
	var base: Vector2 = center + Vector2(0.0, 2.0)
	var crystal_main: PackedVector2Array = PackedVector2Array([
		base + Vector2(0.0, -14.0),
		base + Vector2(7.0, -4.0),
		base + Vector2(4.0, 4.0),
		base + Vector2(-4.0, 4.0),
		base + Vector2(-7.0, -4.0),
	])
	var crystal_side: PackedVector2Array = PackedVector2Array([
		base + Vector2(8.0, -9.0),
		base + Vector2(13.0, -1.0),
		base + Vector2(9.0, 4.0),
		base + Vector2(4.0, 1.0),
	])
	draw_colored_polygon(crystal_main, Color(0.95, 0.72, 0.24, building_alpha))
	draw_colored_polygon(crystal_side, Color(0.84, 0.56, 0.16, building_alpha))
	draw_line(base + Vector2(0.0, -12.0), base + Vector2(-2.0, 1.0), Color(1.0, 0.92, 0.62, building_alpha * 0.9), 1.6, true)

	if tile.is_under_construction():
		_draw_construction_pill(center, font, tile.construction_turns_remaining)
	else:
		var yield_val: int = state.get_mine_yield_for_terrain(tile.terrain)
		_draw_resource_pill(
			center,
			font,
			"+%d" % yield_val,
			Color(0.94, 0.72, 0.28),
			Color(1.0, 0.88, 0.48),
			"prod"
		)


func _draw_watchtower_visual(tile: TileState, center: Vector2, font: Font) -> void:
	var building_alpha: float = 0.42 if tile.is_under_construction() else 0.92
	var base: Vector2 = center + Vector2(0.0, 2.0)
	var body_col: Color = Color(0.72, 0.82, 0.92, building_alpha)
	var dark_col: Color = Color(0.28, 0.36, 0.46, building_alpha)
	draw_rect(Rect2(base + Vector2(-7.0, -8.0), Vector2(14.0, 12.0)), body_col, true)
	draw_rect(Rect2(base + Vector2(-9.0, -13.0), Vector2(4.0, 5.0)), body_col, true)
	draw_rect(Rect2(base + Vector2(-2.0, -13.0), Vector2(4.0, 5.0)), body_col, true)
	draw_rect(Rect2(base + Vector2(5.0, -13.0), Vector2(4.0, 5.0)), body_col, true)
	draw_rect(Rect2(base + Vector2(-2.0, -3.0), Vector2(4.0, 7.0)), dark_col, true)

	if tile.is_under_construction():
		_draw_construction_pill(center, font, tile.construction_turns_remaining)
	else:
		_draw_resource_pill(
			center,
			font,
			"+%d" % state.tuning.watchtower_defense_bonus,
			Color(0.54, 0.78, 0.98),
			Color(0.84, 0.94, 1.0),
			"def"
		)


func _draw_construction_pill(center: Vector2, font: Font, turns_left: int) -> void:
	# Amber scaffold bars behind pill
	draw_line(center + Vector2(-14.0, -10.0), center + Vector2(14.0, 6.0), Color(0.95, 0.72, 0.28, 0.55), 1.6, true)
	draw_line(center + Vector2(14.0, -10.0), center + Vector2(-14.0, 6.0), Color(0.95, 0.72, 0.28, 0.55), 1.6, true)
	var badge_rect: Rect2 = Rect2(center + Vector2(-25.0, 10.0), Vector2(50.0, 16.0))
	draw_rect(badge_rect, Color(0.16, 0.13, 0.08, 0.94), true)
	draw_rect(badge_rect, Color(0.96, 0.74, 0.26), false, 1.6)
	_draw_centered_text(font, center + Vector2(0.0, 22.0), "BLD %dT" % turns_left, 9, Color(1.0, 0.88, 0.48))


func _draw_resource_pill(
	center: Vector2,
	font: Font,
	value_text: String,
	border_color: Color,
	text_color: Color,
	icon_kind: String
) -> void:
	var badge_rect: Rect2 = Rect2(center + Vector2(-24.0, 10.0), Vector2(48.0, 16.0))
	draw_rect(badge_rect, Color(0.10, 0.12, 0.16, 0.92), true)
	draw_rect(badge_rect, border_color, false, 1.5)

	var icon_pos: Vector2 = center + Vector2(-13.0, 18.0)
	match icon_kind:
		"food":
			# Mini green leaf/grain drop
			var leaf: PackedVector2Array = PackedVector2Array([
				icon_pos + Vector2(0.0, -4.5),
				icon_pos + Vector2(4.0, 0.5),
				icon_pos + Vector2(0.0, 4.5),
				icon_pos + Vector2(-4.0, 0.5),
			])
			draw_colored_polygon(leaf, Color(0.45, 0.92, 0.48))
		"prod":
			# Mini amber ore diamond
			var ore: PackedVector2Array = PackedVector2Array([
				icon_pos + Vector2(0.0, -4.5),
				icon_pos + Vector2(4.5, -1.0),
				icon_pos + Vector2(2.5, 4.5),
				icon_pos + Vector2(-2.5, 4.5),
				icon_pos + Vector2(-4.5, -1.0),
			])
			draw_colored_polygon(ore, Color(1.0, 0.80, 0.30))
		"def":
			# Mini blue shield
			var shield: PackedVector2Array = PackedVector2Array([
				icon_pos + Vector2(-4.0, -4.0),
				icon_pos + Vector2(4.0, -4.0),
				icon_pos + Vector2(4.0, 0.5),
				icon_pos + Vector2(0.0, 4.5),
				icon_pos + Vector2(-4.0, 0.5),
			])
			draw_colored_polygon(shield, Color(0.58, 0.82, 1.0))

	_draw_centered_text(font, center + Vector2(7.0, 22.0), value_text, 10, text_color)


func _draw_unit(unit: UnitState, center: Vector2, font: Font) -> void:
	var fill: Color
	if unit.owner_id == MatchState.NATION_PLAYER:
		fill = COLOR_UNIT_PLAYER_EXHAUSTED if unit.has_acted else COLOR_UNIT_PLAYER
	else:
		fill = COLOR_UNIT_RIVAL_EXHAUSTED if unit.has_acted else COLOR_UNIT_RIVAL

	var token_center: Vector2 = center + Vector2(0.0, -6.0)
	var dark_backing: Color = Color(0.06, 0.08, 0.12, 0.95)
	var icon_col: Color = Color(0.96, 0.98, 1.0) if not unit.has_acted else Color(0.68, 0.72, 0.76)

	match unit.unit_type:
		UnitState.UnitType.SOLDIER:
			# Heavy Kite-Shield silhouette with steel/white trim + Sword-over-Shield emblem
			var trim: Color = Color(0.92, 0.95, 1.0) if not unit.has_acted else Color(0.55, 0.58, 0.64)
			var outer_s: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(-17.0, -16.0),
				token_center + Vector2(17.0, -16.0),
				token_center + Vector2(17.0, 1.0),
				token_center + Vector2(0.0, 19.0),
				token_center + Vector2(-17.0, 1.0),
			])
			var inner_s: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(-14.5, -13.5),
				token_center + Vector2(14.5, -13.5),
				token_center + Vector2(14.5, 0.0),
				token_center + Vector2(0.0, 16.0),
				token_center + Vector2(-14.5, 0.0),
			])
			draw_colored_polygon(outer_s, dark_backing)
			draw_colored_polygon(inner_s, fill)
			draw_polyline(_closed_poly(inner_s), trim, 2.4, true)

			# Bold upright broadsword emblem
			draw_line(token_center + Vector2(0.0, -10.0), token_center + Vector2(0.0, 9.0), icon_col, 3.0, true)
			draw_line(token_center + Vector2(-6.5, 2.5), token_center + Vector2(6.5, 2.5), icon_col, 2.6, true)
			draw_circle(token_center + Vector2(0.0, 10.0), 2.2, icon_col)

		UnitState.UnitType.ARCHER:
			# Tall pointed diamond silhouette with bright gold trim + Curved Bow & Arrow emblem
			var trim: Color = Color(1.0, 0.86, 0.34) if not unit.has_acted else Color(0.62, 0.54, 0.32)
			var outer_d: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(0.0, -21.0),
				token_center + Vector2(19.0, 0.0),
				token_center + Vector2(0.0, 21.0),
				token_center + Vector2(-19.0, 0.0),
			])
			var inner_d: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(0.0, -18.5),
				token_center + Vector2(16.5, 0.0),
				token_center + Vector2(0.0, 18.5),
				token_center + Vector2(-16.5, 0.0),
			])
			draw_colored_polygon(outer_d, dark_backing)
			draw_colored_polygon(inner_d, fill)
			draw_polyline(_closed_poly(inner_d), trim, 2.4, true)

			# Bold curved bow + bowstring + drawn arrow
			draw_arc(token_center + Vector2(-2.0, 0.0), 9.5, -PI * 0.42, PI * 0.42, 14, trim, 2.6, true)
			draw_line(token_center + Vector2(0.5, -9.0), token_center + Vector2(0.5, 9.0), Color(0.90, 0.94, 1.0, 0.85), 1.4, true)
			draw_line(token_center + Vector2(-8.0, 0.0), token_center + Vector2(11.0, 0.0), icon_col, 2.2, true)
			var arrowhead: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(12.5, 0.0),
				token_center + Vector2(7.0, -3.5),
				token_center + Vector2(7.0, 3.5),
			])
			draw_colored_polygon(arrowhead, icon_col)

		UnitState.UnitType.RAIDER:
			# Swift forward-swept arrowhead silhouette with bright cyan/amber trim + Double-Chevron speed emblem
			var trim: Color = Color(0.42, 0.96, 0.86) if not unit.has_acted else Color(0.35, 0.56, 0.54)
			var outer_r: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(-18.0, -14.0),
				token_center + Vector2(5.0, -17.0),
				token_center + Vector2(21.0, 0.0),
				token_center + Vector2(5.0, 17.0),
				token_center + Vector2(-18.0, 14.0),
				token_center + Vector2(-10.0, 0.0),
			])
			var inner_r: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(-15.0, -11.5),
				token_center + Vector2(4.0, -14.5),
				token_center + Vector2(18.0, 0.0),
				token_center + Vector2(4.0, 14.5),
				token_center + Vector2(-15.0, 11.5),
				token_center + Vector2(-8.0, 0.0),
			])
			draw_colored_polygon(outer_r, dark_backing)
			draw_colored_polygon(inner_r, fill)
			draw_polyline(_closed_poly(inner_r), trim, 2.4, true)

			# Bold double speed chevrons (>>), immediately signaling 2-hex movement
			var chev1: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(-6.0, -7.5),
				token_center + Vector2(1.5, 0.0),
				token_center + Vector2(-6.0, 7.5),
			])
			var chev2: PackedVector2Array = PackedVector2Array([
				token_center + Vector2(2.0, -7.5),
				token_center + Vector2(9.5, 0.0),
				token_center + Vector2(2.0, 7.5),
			])
			draw_polyline(chev1, icon_col, 2.8, true)
			draw_polyline(chev2, trim, 2.8, true)

	# Compact HP bar + numeric HP pill at bottom of unit (keeps center class emblem unobstructed)
	var hp_ratio: float = clampf(float(unit.hp) / float(maxi(unit.max_hp, 1)), 0.0, 1.0)
	var pill_rect: Rect2 = Rect2(center + Vector2(-20.0, 13.0), Vector2(40.0, 13.0))
	draw_rect(pill_rect, dark_backing, true)
	draw_rect(pill_rect, Color(0.28, 0.34, 0.42), false, 1.0)
	var bar_x: float = pill_rect.position.x + 2.0
	var bar_y: float = pill_rect.position.y + 8.0
	var bar_w: float = 22.0
	var bar_h: float = 3.5
	draw_rect(Rect2(Vector2(bar_x, bar_y), Vector2(bar_w, bar_h)), Color(0.18, 0.20, 0.24), true)
	var hp_col: Color = Color(0.32, 0.90, 0.42) if hp_ratio > 0.45 else Color(0.98, 0.42, 0.30)
	draw_rect(Rect2(Vector2(bar_x, bar_y), Vector2(bar_w * hp_ratio, bar_h)), hp_col, true)
	_draw_centered_text(font, Vector2(pill_rect.position.x + 31.5, pill_rect.position.y + 10.0), "%d" % unit.hp, 10, Color.WHITE)

	# Exhausted indicator label
	if unit.has_acted:
		_draw_centered_text(font, center + Vector2(0.0, -28.0), "DONE", 8, Color(0.75, 0.78, 0.82))


func _draw_combat_preview_badge(target_coord: Vector2i, preview: Dictionary, font: Font) -> void:
	var center: Vector2 = layout.axial_to_pixel(target_coord)
	var dmg: int = preview["damage"] as int
	var retal: int = preview["retaliation"] as int
	var kills: bool = preview["defender_defeated"] as bool
	var is_ranged: bool = preview.get("is_ranged", false) as bool

	var text: String
	if kills:
		text = "KILL (-%d)" % dmg
	elif is_ranged:
		text = "-%d (ranged)" % dmg
	else:
		text = "-%d / retal -%d" % [dmg, retal]

	var badge_w: float = 96.0
	var badge_h: float = 20.0
	var rect: Rect2 = Rect2(center + Vector2(-badge_w * 0.5, -44.0), Vector2(badge_w, badge_h))
	draw_rect(rect, Color(0.10, 0.08, 0.08, 0.94), true)
	draw_rect(rect, Color(1.0, 0.50, 0.25), false, 1.5)
	_draw_centered_text(font, center + Vector2(0.0, -30.0), text, 10, Color(1.0, 0.88, 0.72))


func _draw_centered_text(font: Font, pos: Vector2, text: String, size: int, color: Color) -> void:
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	draw_string(font, Vector2(pos.x - text_size.x * 0.5, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _closed_poly(poly: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = poly.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed
