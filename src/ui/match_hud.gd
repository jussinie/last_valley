class_name MatchHUD
extends CanvasLayer

## Greybox HUD for The Last Valley (Iteration 2).
## Displays match stats, Food/Population/Army cap, selected tile/unit info,
## combat preview, action buttons with rule-sourced disabled reasons, rival log,
## and Victory/Defeat modal.

signal claim_pressed()
signal build_improvement_pressed(building_type: TileState.Building)
signal upgrade_capital_pressed()
signal recruit_unit_pressed(unit_type: UnitState.UnitType)
signal end_turn_pressed()
signal restart_pressed()
signal focus_capital_pressed()
signal difficulty_selected(difficulty: MatchState.AIDifficulty, restart_immediately: bool)


class ResourceIcon extends Control:
	var icon_kind: String = "prod"

	func _init(p_kind: String = "prod") -> void:
		icon_kind = p_kind
		custom_minimum_size = Vector2(16.0, 16.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		match icon_kind:
			"prod":
				var ore: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -7.0),
					c + Vector2(6.5, -1.5),
					c + Vector2(3.5, 6.5),
					c + Vector2(-3.5, 6.5),
					c + Vector2(-6.5, -1.5),
				])
				draw_colored_polygon(ore, Color(1.0, 0.78, 0.28))
				draw_line(c + Vector2(0.0, -5.5), c + Vector2(-2.0, 3.0), Color(1.0, 0.94, 0.68), 1.4, true)
			"food":
				var leaf: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -7.0),
					c + Vector2(6.0, 0.5),
					c + Vector2(0.0, 7.0),
					c + Vector2(-6.0, 0.5),
				])
				draw_colored_polygon(leaf, Color(0.45, 0.92, 0.48))
				draw_line(c + Vector2(0.0, -5.0), c + Vector2(0.0, 5.5), Color(0.88, 0.98, 0.68), 1.4, true)
			"pop":
				draw_circle(c + Vector2(0.0, -3.5), 3.4, Color(0.62, 0.85, 1.0))
				var body: PackedVector2Array = PackedVector2Array([
					c + Vector2(-6.0, 6.5),
					c + Vector2(-4.5, 1.0),
					c + Vector2(4.5, 1.0),
					c + Vector2(6.0, 6.5),
				])
				draw_colored_polygon(body, Color(0.46, 0.76, 1.0))
			"landmark":
				var dia: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -7.0),
					c + Vector2(6.0, 0.0),
					c + Vector2(0.0, 7.0),
					c + Vector2(-6.0, 0.0),
				])
				draw_colored_polygon(dia, Color(1.0, 0.86, 0.36))


class IconActionButton extends Button:
	var icon_kind: String = ""

	func _init(p_kind: String = "", p_spacer: Texture2D = null) -> void:
		icon_kind = p_kind
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		if p_spacer != null:
			icon = p_spacer

	func _draw() -> void:
		var c: Vector2 = Vector2(16.0, size.y * 0.5)
		var alpha: float = 0.42 if disabled else 0.98
		match icon_kind:
			"capital":
				var blue: Color = Color(0.42, 0.76, 1.0, alpha)
				var gold: Color = Color(1.0, 0.86, 0.36, alpha)
				draw_rect(Rect2(c + Vector2(-7.0, -1.0), Vector2(14.0, 7.0)), blue, true)
				draw_rect(Rect2(c + Vector2(-7.0, -5.0), Vector2(3.5, 4.0)), blue, true)
				draw_rect(Rect2(c + Vector2(-1.75, -6.5), Vector2(3.5, 5.5)), gold, true)
				draw_rect(Rect2(c + Vector2(3.5, -5.0), Vector2(3.5, 4.0)), blue, true)
			"claim":
				var hex_pts: PackedVector2Array = PackedVector2Array()
				var r: float = 7.5
				for i: int in range(7):
					var ang: float = deg_to_rad(float(i % 6) * 60.0)
					hex_pts.append(c + Vector2(cos(ang) * r, sin(ang) * r))
				draw_colored_polygon(hex_pts.slice(0, 6), Color(0.24, 0.52, 0.85, alpha * 0.35))
				draw_polyline(hex_pts, Color(0.45, 0.82, 1.0, alpha), 1.6, true)
				var plus_col: Color = Color(0.86, 0.96, 1.0, alpha)
				draw_line(c + Vector2(-3.2, 0.0), c + Vector2(3.2, 0.0), plus_col, 1.8, true)
				draw_line(c + Vector2(0.0, -3.2), c + Vector2(0.0, 3.2), plus_col, 1.8, true)
			"farm":
				var red: Color = Color(0.90, 0.24, 0.24, alpha)
				var shine: Color = Color(1.0, 0.70, 0.66, alpha * 0.85)
				var stem: Color = Color(0.56, 0.36, 0.20, alpha)
				var leaf_col: Color = Color(0.38, 0.88, 0.42, alpha)
				draw_circle(c + Vector2(-2.3, 1.2), 4.6, red)
				draw_circle(c + Vector2(2.3, 1.2), 4.6, red)
				draw_circle(c + Vector2(0.0, 3.0), 3.8, red)
				draw_circle(c + Vector2(-3.2, -0.5), 1.3, shine)
				draw_line(c + Vector2(0.0, -2.8), c + Vector2(0.8, -7.2), stem, 1.8, true)
				var leaf: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.8, -5.8),
					c + Vector2(5.2, -7.2),
					c + Vector2(6.0, -4.4),
					c + Vector2(2.2, -3.6),
				])
				draw_colored_polygon(leaf, leaf_col)
			"mine":
				var main_c: PackedVector2Array = PackedVector2Array([
					c + Vector2(-1.0, -7.5),
					c + Vector2(3.5, -1.5),
					c + Vector2(1.5, 6.0),
					c + Vector2(-3.5, 6.0),
					c + Vector2(-5.5, -1.5),
				])
				var side_c: PackedVector2Array = PackedVector2Array([
					c + Vector2(4.0, -4.5),
					c + Vector2(7.5, 1.0),
					c + Vector2(5.0, 6.0),
					c + Vector2(1.8, 3.5),
				])
				draw_colored_polygon(main_c, Color(0.96, 0.74, 0.25, alpha))
				draw_colored_polygon(side_c, Color(0.84, 0.56, 0.16, alpha))
				draw_line(c + Vector2(-1.0, -5.8), c + Vector2(-2.2, 3.0), Color(1.0, 0.94, 0.66, alpha * 0.9), 1.4, true)
			"watchtower":
				var stone: Color = Color(0.74, 0.84, 0.94, alpha)
				var door: Color = Color(0.24, 0.32, 0.42, alpha)
				draw_rect(Rect2(c + Vector2(-5.0, -3.5), Vector2(10.0, 9.5)), stone, true)
				draw_rect(Rect2(c + Vector2(-6.5, -7.0), Vector2(3.0, 3.5)), stone, true)
				draw_rect(Rect2(c + Vector2(-1.5, -7.0), Vector2(3.0, 3.5)), stone, true)
				draw_rect(Rect2(c + Vector2(3.5, -7.0), Vector2(3.0, 3.5)), stone, true)
				draw_rect(Rect2(c + Vector2(-1.5, 0.5), Vector2(3.0, 5.5)), door, true)
			"soldier":
				var fill: Color = Color(0.24, 0.58, 0.96, alpha)
				var trim: Color = Color(0.92, 0.95, 1.0, alpha)
				var shield: PackedVector2Array = PackedVector2Array([
					c + Vector2(-6.5, -6.5),
					c + Vector2(6.5, -6.5),
					c + Vector2(6.5, 0.5),
					c + Vector2(0.0, 7.5),
					c + Vector2(-6.5, 0.5),
				])
				draw_colored_polygon(shield, fill)
				draw_polyline(PackedVector2Array([shield[0], shield[1], shield[2], shield[3], shield[4], shield[0]]), trim, 1.4, true)
				draw_line(c + Vector2(0.0, -4.5), c + Vector2(0.0, 4.0), trim, 1.8, true)
				draw_line(c + Vector2(-3.0, 1.0), c + Vector2(3.0, 1.0), trim, 1.6, true)
			"archer":
				var fill: Color = Color(0.24, 0.58, 0.96, alpha)
				var gold: Color = Color(1.0, 0.86, 0.34, alpha)
				var white: Color = Color(0.96, 0.98, 1.0, alpha)
				var dia: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -8.0),
					c + Vector2(7.5, 0.0),
					c + Vector2(0.0, 8.0),
					c + Vector2(-7.5, 0.0),
				])
				draw_colored_polygon(dia, fill)
				draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), gold, 1.4, true)
				draw_arc(c + Vector2(-1.0, 0.0), 4.2, -PI * 0.42, PI * 0.42, 10, gold, 1.6, true)
				draw_line(c + Vector2(-3.5, 0.0), c + Vector2(4.5, 0.0), white, 1.4, true)
			"raider":
				var fill: Color = Color(0.24, 0.58, 0.96, alpha)
				var cyan: Color = Color(0.42, 0.96, 0.86, alpha)
				var white: Color = Color(0.96, 0.98, 1.0, alpha)
				var arrow_poly: PackedVector2Array = PackedVector2Array([
					c + Vector2(-7.0, -5.5),
					c + Vector2(1.5, -6.5),
					c + Vector2(8.0, 0.0),
					c + Vector2(1.5, 6.5),
					c + Vector2(-7.0, 5.5),
					c + Vector2(-3.5, 0.0),
				])
				draw_colored_polygon(arrow_poly, fill)
				draw_polyline(PackedVector2Array([arrow_poly[0], arrow_poly[1], arrow_poly[2], arrow_poly[3], arrow_poly[4], arrow_poly[5], arrow_poly[0]]), cyan, 1.4, true)
				draw_polyline(PackedVector2Array([c + Vector2(-2.2, -3.2), c + Vector2(1.2, 0.0), c + Vector2(-2.2, 3.2)]), white, 1.5, true)
				draw_polyline(PackedVector2Array([c + Vector2(1.2, -3.2), c + Vector2(4.6, 0.0), c + Vector2(1.2, 3.2)]), white, 1.5, true)


var _round_label: Label
var _prod_label: Label
var _food_label: Label
var _food_progress: ProgressBar
var _pop_label: Label
var _capital_label: Label
var _landmark_label: Label

var _tile_info_label: Label
var _unit_info_label: Label
var _combat_preview_label: Label
var _feedback_label: Label
var _rival_header_label: Label
var _rival_log_label: Label

var _claim_btn: Button
var _farm_btn: Button
var _mine_btn: Button
var _watchtower_btn: Button
var _upgrade_capital_btn: Button
var _recruit_soldier_btn: Button
var _recruit_archer_btn: Button
var _recruit_raider_btn: Button
var _end_turn_btn: Button
var _difficulty_option: OptionButton
var _focus_cap_btn: Button
var _restart_btn: Button

var _overlay: ColorRect
var _result_title: Label
var _result_body: Label
var _modal_difficulty_option: OptionButton

var _start_overlay: ColorRect
var _start_hell_btn: Button


func _ready() -> void:
	_build_ui()


func set_start_prompt_visible(is_visible: bool) -> void:
	if _start_overlay != null:
		_start_overlay.visible = is_visible


func refresh(
	state: MatchState,
	rules: MatchRules,
	has_selection: bool,
	selected_coord: Vector2i,
	feedback_message: String,
	combat_preview: Dictionary = {},
	input_locked: bool = false
) -> void:
	if state == null:
		return

	var player: NationState = state.get_nation(MatchState.NATION_PLAYER)
	var breakdown: Dictionary = rules.get_economy_breakdown(state, MatchState.NATION_PLAYER)
	var prod_total: int = breakdown["prod_total"] as int
	var food_total: int = breakdown["food_total"] as int
	var army_count: int = state.get_army_count(MatchState.NATION_PLAYER)
	var army_cap: int = state.get_army_capacity(MatchState.NATION_PLAYER)

	_round_label.text = "R%d (%s)" % [state.round_number, state.get_nation_name(state.active_nation_id)]
	_prod_label.text = "Prod: %d (+%d)" % [player.production, prod_total]
	_prod_label.tooltip_text = "Production/turn: +%d Capital (T%d), +%d Active Mines (%d)" % [
		breakdown["prod_capital"] as int,
		player.capital_tier,
		breakdown["prod_mines"] as int,
		breakdown["mine_count"] as int,
	]
	_food_label.text = "%d/%d (+%d)" % [
		player.food,
		state.tuning.food_per_pop_growth,
		food_total,
	]
	_food_progress.max_value = float(maxi(state.tuning.food_per_pop_growth, 1))
	_food_progress.value = float(clampi(player.food, 0, state.tuning.food_per_pop_growth))
	_food_label.tooltip_text = "Food/turn: +%d Capital (T%d), +%d Active Farms (%d). Grows Population at %d." % [
		breakdown["food_capital"] as int,
		player.capital_tier,
		breakdown["food_farms"] as int,
		breakdown["farm_count"] as int,
		state.tuning.food_per_pop_growth,
	]
	_pop_label.text = "Pop %d | Army %d/%d" % [player.population, army_count, army_cap]
	if player.is_capital_upgrading():
		_capital_label.text = "Cap: T%d %s (Upg %dT)" % [
			player.capital_tier,
			state.get_capital_tier_name(player.capital_tier),
			player.capital_upgrade_turns_remaining,
		]
	else:
		_capital_label.text = "Cap: T%d %s" % [player.capital_tier, state.get_capital_tier_name(player.capital_tier)]

	var occ_id: int = state.get_landmark_occupant_id()
	var holder_text: String = "Uncontested"
	if state.landmark_holder_id != MatchState.NATION_NONE:
		holder_text = "%s (%d/%d)" % [
			state.get_nation_name(state.landmark_holder_id),
			state.landmark_hold_rounds,
			state.tuning.landmark_hold_rounds,
		]
	elif occ_id != MatchState.NATION_NONE:
		holder_text = "%s (0/%d)" % [
			state.get_nation_name(occ_id),
			state.tuning.landmark_hold_rounds,
		]
	_landmark_label.text = "Landmark: %s" % holder_text

	# Selected tile & unit info
	if has_selection and state.tiles.has(selected_coord):
		var tile: TileState = state.get_tile(selected_coord)
		var terrain_def: int = state.get_terrain_defense_bonus(tile.terrain)
		var total_def: int = state.get_tile_defense_bonus(selected_coord)
		var def_text: String = "+%d Def" % total_def
		if tile.building == TileState.Building.WATCHTOWER and tile.is_building_active():
			def_text = "+%d Def (+%d terrain, +%d tower)" % [
				total_def,
				terrain_def,
				state.tuning.watchtower_defense_bonus,
			]
		var bld_text: String = tile.building_label()
		if tile.is_under_construction():
			bld_text = "%s (Building: %dT left)" % [bld_text, tile.construction_turns_remaining]
		_tile_info_label.text = (
			"Hex: %s  |  Terrain: %s (%s)\nFeature: %s  |  Owner: %s\nBuilding: %s" % [
				HexCoord.format_offset(tile.coord),
				tile.terrain_label(),
				def_text,
				tile.feature_label(),
				state.get_nation_name(tile.owner_id),
				bld_text,
			]
		)
		var unit: UnitState = state.get_unit_at(selected_coord)
		if unit != null:
			var status_str: String = "Exhausted" if unit.has_acted else "Ready"
			var atk_dmg: int = rules.get_unit_attack_damage(state, unit.unit_type)
			var mov_rng: int = rules.get_unit_move_range(state, unit.unit_type)
			var atk_rng: int = rules.get_unit_attack_range(state, unit.unit_type)
			var hint_str: String = ""
			if unit.owner_id == MatchState.NATION_PLAYER and not unit.has_acted and not state.match_over:
				hint_str = "\nClick highlighted hex to Move or hover/click to Attack."
			_unit_info_label.text = (
				"%s (%s) — HP: %d/%d — %s\nAtk: %d | Move: %d | Range: %d%s" % [
					unit.unit_type_label(),
					state.get_nation_name(unit.owner_id),
					unit.hp,
					unit.max_hp,
					status_str,
					atk_dmg,
					mov_rng,
					atk_rng,
					hint_str,
				]
			)
		else:
			_unit_info_label.text = "No unit on this hex."
	else:
		_tile_info_label.text = "Click any hex on the board to inspect it."
		_unit_info_label.text = "No hex selected."

	# Combat preview (when hovering a legal enemy target)
	if combat_preview.get("valid", false) as bool:
		var dmg: int = combat_preview["damage"] as int
		var def_bonus: int = combat_preview["defender_def"] as int
		var def_kills: bool = combat_preview["defender_defeated"] as bool
		var is_ranged: bool = combat_preview.get("is_ranged", false) as bool
		var retal: int = combat_preview["retaliation"] as int
		var atk_bonus: int = combat_preview["attacker_def"] as int
		var atk_kills: bool = combat_preview["attacker_defeated"] as bool
		var def_outcome: String = "DEFEATED" if def_kills else "%d HP left" % (combat_preview["defender_hp_after"] as int)
		var retal_line: String = "No retaliation (target defeated)."
		if not def_kills:
			if is_ranged:
				retal_line = "No retaliation (ranged attack)."
			else:
				var atk_outcome: String = "DEFEATED" if atk_kills else "%d HP left" % (combat_preview["attacker_hp_after"] as int)
				retal_line = "Retaliation: -%d HP (your Def +%d -> %s)" % [retal, atk_bonus, atk_outcome]
		_combat_preview_label.visible = true
		_combat_preview_label.text = "COMBAT PREVIEW:\nDeal %d dmg (target Def +%d -> %s)\n%s" % [
			dmg,
			def_bonus,
			def_outcome,
			retal_line,
		]
	else:
		_combat_preview_label.visible = false
		_combat_preview_label.text = ""

	# Action button labels & legality (sourced strictly from MatchRules)
	_claim_btn.text = "Claim Tile (%d Prod)" % state.tuning.claim_tile_cost_prod
	var farm_turns: int = state.get_effective_build_turns(MatchState.NATION_PLAYER, TileState.Building.FARM)
	var mine_turns: int = state.get_effective_build_turns(MatchState.NATION_PLAYER, TileState.Building.MINE)
	var tower_turns: int = state.get_effective_build_turns(MatchState.NATION_PLAYER, TileState.Building.WATCHTOWER)
	var sel_tile: TileState = state.get_tile(selected_coord) if has_selection else null
	if sel_tile != null and sel_tile.is_passable():
		var f_yield: int = state.get_farm_yield_for_terrain(sel_tile.terrain)
		var m_yield: int = state.get_mine_yield_for_terrain(sel_tile.terrain)
		var f_tag: String = " Plains!" if sel_tile.terrain == TileState.Terrain.PLAINS else ""
		var m_tag: String = " Hills!" if sel_tile.terrain == TileState.Terrain.HILLS else ""
		_farm_btn.text = "Build Farm (%dP, %dT -> +%dF%s)" % [state.tuning.build_farm_cost_prod, farm_turns, f_yield, f_tag]
		_mine_btn.text = "Build Mine (%dP, %dT -> +%dP%s)" % [state.tuning.build_mine_cost_prod, mine_turns, m_yield, m_tag]
	else:
		_farm_btn.text = "Build Farm (%dP, %dT -> +%dF Plains / +%dF)" % [
			state.tuning.build_farm_cost_prod,
			farm_turns,
			state.tuning.farm_food_plains,
			state.tuning.farm_food_hills,
		]
		_mine_btn.text = "Build Mine (%dP, %dT -> +%dP Hills / +%dP)" % [
			state.tuning.build_mine_cost_prod,
			mine_turns,
			state.tuning.mine_prod_hills,
			state.tuning.mine_prod_plains,
		]
	_watchtower_btn.text = "Build Watchtower (%dP, %dT -> +%d Def)" % [
		state.tuning.build_watchtower_cost_prod,
		tower_turns,
		state.tuning.watchtower_defense_bonus,
	]

	if player.is_capital_upgrading():
		var target_name: String = state.get_capital_tier_name(player.capital_tier + 1)
		_upgrade_capital_btn.text = "Upgrading -> %s (%dT left)" % [target_name, player.capital_upgrade_turns_remaining]
	elif player.capital_tier < state.tuning.capital_max_tier:
		var next_tier: int = player.capital_tier + 1
		var up_cost: int = rules.get_capital_upgrade_cost(state, next_tier)
		var up_pop: int = rules.get_capital_upgrade_req_pop(state, next_tier)
		var next_name: String = state.get_capital_tier_name(next_tier)
		var perk_short: String = "Archers/Raiders" if next_tier == 2 else "-1T Build"
		_upgrade_capital_btn.text = "Upgrade -> %s (%dP, Pop %d, %dT) [%s]" % [
			next_name,
			up_cost,
			up_pop,
			state.tuning.capital_upgrade_turns,
			perk_short,
		]
	else:
		_upgrade_capital_btn.text = "Capital Max Tier (T%d %s)" % [
			player.capital_tier,
			state.get_capital_tier_name(player.capital_tier),
		]

	_recruit_soldier_btn.text = "Soldier (%dP) — %dHP %dAtk" % [
		state.tuning.recruit_soldier_cost_prod,
		state.tuning.soldier_max_hp,
		state.tuning.soldier_attack_damage,
	]
	_recruit_archer_btn.text = "Archer (%dP, T%d) — %dHP %dAtk Rng%d" % [
		state.tuning.recruit_archer_cost_prod,
		state.tuning.archer_req_capital_tier,
		state.tuning.archer_max_hp,
		state.tuning.archer_attack_damage,
		state.tuning.archer_attack_range_hexes,
	]
	_recruit_raider_btn.text = "Raider (%dP, T%d) — %dHP %dAtk Mov%d" % [
		state.tuning.recruit_raider_cost_prod,
		state.tuning.raider_req_capital_tier,
		state.tuning.raider_max_hp,
		state.tuning.raider_attack_damage,
		state.tuning.raider_move_range_hexes,
	]

	var claim_check: ActionResult
	var farm_check: ActionResult
	var mine_check: ActionResult
	var tower_check: ActionResult
	if has_selection:
		claim_check = rules.validate_claim_tile(state, MatchState.NATION_PLAYER, selected_coord)
		farm_check = rules.validate_build_improvement(state, MatchState.NATION_PLAYER, selected_coord, TileState.Building.FARM)
		mine_check = rules.validate_build_improvement(state, MatchState.NATION_PLAYER, selected_coord, TileState.Building.MINE)
		tower_check = rules.validate_build_improvement(state, MatchState.NATION_PLAYER, selected_coord, TileState.Building.WATCHTOWER)
	else:
		claim_check = ActionResult.fail("Select an adjacent unowned tile first.")
		farm_check = ActionResult.fail("Select one of your owned tiles first.")
		mine_check = ActionResult.fail("Select one of your owned tiles first.")
		tower_check = ActionResult.fail("Select one of your owned tiles first.")

	var upgrade_check: ActionResult = rules.validate_upgrade_capital(state, MatchState.NATION_PLAYER)
	var soldier_check: ActionResult = rules.validate_recruit_unit(state, MatchState.NATION_PLAYER, UnitState.UnitType.SOLDIER)
	var archer_check: ActionResult = rules.validate_recruit_unit(state, MatchState.NATION_PLAYER, UnitState.UnitType.ARCHER)
	var raider_check: ActionResult = rules.validate_recruit_unit(state, MatchState.NATION_PLAYER, UnitState.UnitType.RAIDER)

	_apply_button_check(_claim_btn, claim_check, input_locked)
	_apply_button_check(_farm_btn, farm_check, input_locked)
	_apply_button_check(_mine_btn, mine_check, input_locked)
	_apply_button_check(_watchtower_btn, tower_check, input_locked)
	_apply_button_check(_upgrade_capital_btn, upgrade_check, input_locked)
	_apply_button_check(_recruit_soldier_btn, soldier_check, input_locked)
	_apply_button_check(_recruit_archer_btn, archer_check, input_locked)
	_apply_button_check(_recruit_raider_btn, raider_check, input_locked)

	_end_turn_btn.disabled = input_locked or state.match_over or state.active_nation_id != MatchState.NATION_PLAYER

	# Feedback message: prefer explicit action feedback, otherwise show concise hints.
	if not feedback_message.is_empty():
		_feedback_label.text = feedback_message
	elif state.match_over:
		_feedback_label.text = "Match finished. Click Restart to play again."
	elif has_selection:
		var hints: Array[String] = []
		if not claim_check.ok:
			hints.append("Claim: %s" % claim_check.reason)
		if not farm_check.ok and not mine_check.ok and not tower_check.ok:
			hints.append("Build: %s" % farm_check.reason)
		if not soldier_check.ok and not archer_check.ok and not raider_check.ok:
			hints.append("Recruit: %s" % soldier_check.reason)
		_feedback_label.text = "\n".join(hints) if not hints.is_empty() else "Ready."
	else:
		_feedback_label.text = "Select a hex to Claim/Build, or Recruit a unit."

	# AI Difficulty selector sync
	var diff_idx: int = _difficulty_option.get_item_index(int(state.ai_difficulty))
	if diff_idx >= 0 and _difficulty_option.selected != diff_idx:
		_difficulty_option.select(diff_idx)
	_difficulty_option.disabled = input_locked
	_difficulty_option.tooltip_text = _build_difficulty_tooltip(state)

	if _modal_difficulty_option != null and not state.match_over:
		var modal_idx: int = _modal_difficulty_option.get_item_index(int(state.ai_difficulty))
		if modal_idx >= 0 and _modal_difficulty_option.selected != modal_idx:
			_modal_difficulty_option.select(modal_idx)

	# Rival turn log
	var diff_name: String = MatchState.get_difficulty_name(state.ai_difficulty)
	_rival_header_label.text = "RIVAL LAST TURN (%s)" % diff_name.to_upper()
	if state.last_rival_events.is_empty():
		_rival_log_label.text = "No rival actions yet."
	else:
		_rival_log_label.text = "\n".join(state.last_rival_events)

	if _start_hell_btn != null:
		_start_hell_btn.text = "Hell — Threat-aware AI (+%d start Prod, +%d/turn)" % [
			state.tuning.hell_rival_starting_prod_bonus,
			state.tuning.hell_rival_prod_per_turn_bonus,
		]

	# Victory / Defeat modal
	_overlay.visible = state.match_over
	if state.match_over:
		if state.winner_id == MatchState.NATION_PLAYER:
			_result_title.text = "VICTORY!"
			_result_title.add_theme_color_override("font_color", Color(0.40, 0.80, 1.0))
			_result_body.text = (
				"You held the Central Landmark for %d consecutive rounds\n(Won on Round %d vs. %s AI)." % [
					state.tuning.landmark_hold_rounds,
					state.round_number,
					diff_name,
				]
			)
		else:
			_result_title.text = "DEFEAT"
			_result_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.40))
			_result_body.text = (
				"The %s Rival held the Central Landmark for %d consecutive rounds\n(Ended on Round %d)." % [
					diff_name,
					state.tuning.landmark_hold_rounds,
					state.round_number,
				]
			)


func _apply_button_check(btn: Button, check: ActionResult, input_locked: bool) -> void:
	btn.disabled = input_locked or (not check.ok)
	btn.tooltip_text = "" if check.ok else check.reason


func _build_ui() -> void:
	# Top HUD bar
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.anchor_left = 0.0
	top_panel.anchor_right = 1.0
	top_panel.anchor_top = 0.0
	top_panel.anchor_bottom = 0.0
	top_panel.offset_bottom = 52.0
	top_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.16, 0.21, 0.96)))
	add_child(top_panel)

	var top_hbox: HBoxContainer = HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	top_panel.add_child(top_hbox)

	_round_label = _make_label("R1 (Player)", 14, Color(0.95, 0.96, 0.98))

	var prod_box: HBoxContainer = _make_icon_group("prod")
	_prod_label = _make_label("Prod: 5 (+3)", 14, Color(1.0, 0.86, 0.45))
	_prod_label.mouse_filter = Control.MOUSE_FILTER_STOP
	prod_box.add_child(_prod_label)

	var food_box: HBoxContainer = _make_icon_group("food")
	var food_vbox: VBoxContainer = VBoxContainer.new()
	food_vbox.add_theme_constant_override("separation", 2)
	food_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_food_label = _make_label("0/6 (+2)", 13, Color(0.58, 0.94, 0.62))
	_food_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_food_progress = ProgressBar.new()
	_food_progress.custom_minimum_size = Vector2(74.0, 6.0)
	_food_progress.show_percentage = false
	_food_progress.min_value = 0.0
	_food_progress.max_value = 6.0
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = Color(0.42, 0.90, 0.48)
	fill_sb.corner_radius_top_left = 2
	fill_sb.corner_radius_top_right = 2
	fill_sb.corner_radius_bottom_left = 2
	fill_sb.corner_radius_bottom_right = 2
	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.10, 0.16, 0.12)
	bg_sb.corner_radius_top_left = 2
	bg_sb.corner_radius_top_right = 2
	bg_sb.corner_radius_bottom_left = 2
	bg_sb.corner_radius_bottom_right = 2
	_food_progress.add_theme_stylebox_override("fill", fill_sb)
	_food_progress.add_theme_stylebox_override("background", bg_sb)
	food_vbox.add_child(_food_label)
	food_vbox.add_child(_food_progress)
	food_box.add_child(food_vbox)

	var pop_box: HBoxContainer = _make_icon_group("pop")
	_pop_label = _make_label("Pop 2 | Army 0/2", 13, Color(0.68, 0.86, 1.0))
	pop_box.add_child(_pop_label)

	_capital_label = _make_label("Cap: T1 Settlement", 13, Color(1.0, 0.90, 0.62))

	var lm_box: HBoxContainer = _make_icon_group("landmark")
	lm_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_landmark_label = _make_label("Landmark: Uncontested", 13, Color(1.0, 0.82, 0.35))
	lm_box.add_child(_landmark_label)

	var diff_box: HBoxContainer = HBoxContainer.new()
	diff_box.add_theme_constant_override("separation", 5)
	diff_box.alignment = BoxContainer.ALIGNMENT_CENTER
	diff_box.add_child(_make_label("AI:", 13, Color(0.86, 0.88, 0.92)))
	_difficulty_option = _make_difficulty_option()
	_difficulty_option.custom_minimum_size = Vector2(96.0, 30.0)
	_difficulty_option.item_selected.connect(func(idx: int) -> void:
		var chosen: MatchState.AIDifficulty = _difficulty_option.get_item_id(idx) as MatchState.AIDifficulty
		difficulty_selected.emit(chosen, true)
	)
	diff_box.add_child(_difficulty_option)

	_focus_cap_btn = Button.new()
	_focus_cap_btn.text = "Capital"
	_focus_cap_btn.tooltip_text = "Center camera on your Capital (C / Home)"
	_focus_cap_btn.custom_minimum_size = Vector2(72.0, 30.0)
	_focus_cap_btn.pressed.connect(func() -> void: focus_capital_pressed.emit())

	_restart_btn = Button.new()
	_restart_btn.text = "Restart"
	_restart_btn.custom_minimum_size = Vector2(78.0, 30.0)
	_restart_btn.pressed.connect(func() -> void: restart_pressed.emit())

	top_hbox.add_child(_round_label)
	top_hbox.add_child(prod_box)
	top_hbox.add_child(food_box)
	top_hbox.add_child(pop_box)
	top_hbox.add_child(_capital_label)
	top_hbox.add_child(lm_box)
	top_hbox.add_child(diff_box)
	top_hbox.add_child(_focus_cap_btn)
	top_hbox.add_child(_restart_btn)

	# Right side panel
	var side_panel: PanelContainer = PanelContainer.new()
	side_panel.anchor_left = 1.0
	side_panel.anchor_right = 1.0
	side_panel.anchor_top = 0.0
	side_panel.anchor_bottom = 1.0
	side_panel.offset_left = -352.0
	side_panel.offset_top = 56.0
	side_panel.offset_right = -12.0
	side_panel.offset_bottom = -12.0
	side_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.16, 0.21, 0.96)))
	add_child(side_panel)

	var side_vbox: VBoxContainer = VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 5)
	side_panel.add_child(side_vbox)

	side_vbox.add_child(_make_section_header("SELECTED HEX"))
	_tile_info_label = _make_label("", 12, Color(0.88, 0.90, 0.94))
	_tile_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_vbox.add_child(_tile_info_label)

	side_vbox.add_child(HSeparator.new())
	side_vbox.add_child(_make_section_header("UNIT & COMBAT"))
	_unit_info_label = _make_label("", 12, Color(0.88, 0.90, 0.94))
	_unit_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_vbox.add_child(_unit_info_label)

	_combat_preview_label = _make_label("", 12, Color(1.0, 0.72, 0.48))
	_combat_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_combat_preview_label.visible = false
	side_vbox.add_child(_combat_preview_label)

	side_vbox.add_child(HSeparator.new())
	side_vbox.add_child(_make_section_header("CAPITAL & TERRITORY"))

	var spacer_img: Image = Image.create_empty(22, 18, false, Image.FORMAT_RGBA8)
	var icon_spacer: ImageTexture = ImageTexture.create_from_image(spacer_img)

	_upgrade_capital_btn = IconActionButton.new("capital", icon_spacer)
	_upgrade_capital_btn.custom_minimum_size = Vector2(0.0, 27.0)
	_upgrade_capital_btn.pressed.connect(func() -> void: upgrade_capital_pressed.emit())
	side_vbox.add_child(_upgrade_capital_btn)

	_claim_btn = IconActionButton.new("claim", icon_spacer)
	_claim_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_claim_btn.pressed.connect(func() -> void: claim_pressed.emit())
	side_vbox.add_child(_claim_btn)

	_farm_btn = IconActionButton.new("farm", icon_spacer)
	_farm_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_farm_btn.pressed.connect(func() -> void: build_improvement_pressed.emit(TileState.Building.FARM))
	side_vbox.add_child(_farm_btn)

	_mine_btn = IconActionButton.new("mine", icon_spacer)
	_mine_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_mine_btn.pressed.connect(func() -> void: build_improvement_pressed.emit(TileState.Building.MINE))
	side_vbox.add_child(_mine_btn)

	_watchtower_btn = IconActionButton.new("watchtower", icon_spacer)
	_watchtower_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_watchtower_btn.pressed.connect(func() -> void: build_improvement_pressed.emit(TileState.Building.WATCHTOWER))
	side_vbox.add_child(_watchtower_btn)

	side_vbox.add_child(_make_section_header("RECRUIT AT CAPITAL"))

	_recruit_soldier_btn = IconActionButton.new("soldier", icon_spacer)
	_recruit_soldier_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_recruit_soldier_btn.pressed.connect(func() -> void: recruit_unit_pressed.emit(UnitState.UnitType.SOLDIER))
	side_vbox.add_child(_recruit_soldier_btn)

	_recruit_archer_btn = IconActionButton.new("archer", icon_spacer)
	_recruit_archer_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_recruit_archer_btn.pressed.connect(func() -> void: recruit_unit_pressed.emit(UnitState.UnitType.ARCHER))
	side_vbox.add_child(_recruit_archer_btn)

	_recruit_raider_btn = IconActionButton.new("raider", icon_spacer)
	_recruit_raider_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_recruit_raider_btn.pressed.connect(func() -> void: recruit_unit_pressed.emit(UnitState.UnitType.RAIDER))
	side_vbox.add_child(_recruit_raider_btn)

	_feedback_label = _make_label("", 11, Color(0.95, 0.80, 0.55))
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.custom_minimum_size = Vector2(0.0, 36.0)
	side_vbox.add_child(_feedback_label)

	_end_turn_btn = Button.new()
	_end_turn_btn.text = "End Turn"
	_end_turn_btn.custom_minimum_size = Vector2(0.0, 34.0)
	_end_turn_btn.pressed.connect(func() -> void: end_turn_pressed.emit())
	side_vbox.add_child(_end_turn_btn)

	side_vbox.add_child(HSeparator.new())
	_rival_header_label = _make_section_header("RIVAL LAST TURN (NORMAL)")
	side_vbox.add_child(_rival_header_label)
	_rival_log_label = _make_label("No rival actions yet.", 11, Color(0.86, 0.76, 0.76))
	_rival_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rival_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vbox.add_child(_rival_log_label)

	var legend: Label = _make_label(
		"WASD/Drag: Pan | Scroll: Zoom | C/L: Capital/Landmark | Plains:+3F Farm | Hills:+3P Mine",
		10,
		Color(0.65, 0.70, 0.76)
	)
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_vbox.add_child(legend)

	# Victory / Defeat Overlay
	_overlay = ColorRect.new()
	_overlay.color = Color(0.04, 0.06, 0.09, 0.76)
	_overlay.anchor_left = 0.0
	_overlay.anchor_right = 1.0
	_overlay.anchor_top = 0.0
	_overlay.anchor_bottom = 1.0
	_overlay.visible = false
	add_child(_overlay)

	var center_box: CenterContainer = CenterContainer.new()
	center_box.anchor_left = 0.0
	center_box.anchor_right = 1.0
	center_box.anchor_top = 0.0
	center_box.anchor_bottom = 1.0
	_overlay.add_child(center_box)

	var modal: PanelContainer = PanelContainer.new()
	modal.custom_minimum_size = Vector2(440.0, 220.0)
	modal.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.18, 0.24, 0.98)))
	center_box.add_child(modal)

	var modal_vbox: VBoxContainer = VBoxContainer.new()
	modal_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	modal_vbox.add_theme_constant_override("separation", 18)
	modal.add_child(modal_vbox)

	_result_title = _make_label("VICTORY!", 32, Color.WHITE)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_vbox.add_child(_result_title)

	_result_body = _make_label("", 15, Color(0.88, 0.91, 0.96))
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_vbox.add_child(_result_body)

	var modal_diff_box: HBoxContainer = HBoxContainer.new()
	modal_diff_box.alignment = BoxContainer.ALIGNMENT_CENTER
	modal_diff_box.add_theme_constant_override("separation", 8)
	modal_diff_box.add_child(_make_label("Next Match AI:", 14, Color(0.86, 0.88, 0.92)))
	_modal_difficulty_option = _make_difficulty_option()
	_modal_difficulty_option.custom_minimum_size = Vector2(120.0, 32.0)
	_modal_difficulty_option.item_selected.connect(func(idx: int) -> void:
		var chosen: MatchState.AIDifficulty = _modal_difficulty_option.get_item_id(idx) as MatchState.AIDifficulty
		difficulty_selected.emit(chosen, false)
	)
	modal_diff_box.add_child(_modal_difficulty_option)
	modal_vbox.add_child(modal_diff_box)

	var replay_btn: Button = Button.new()
	replay_btn.text = "Play Again (Restart)"
	replay_btn.custom_minimum_size = Vector2(220.0, 44.0)
	replay_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	replay_btn.pressed.connect(func() -> void: restart_pressed.emit())
	modal_vbox.add_child(replay_btn)

	# Startup AI Difficulty Selection Overlay
	_start_overlay = ColorRect.new()
	_start_overlay.color = Color(0.04, 0.06, 0.09, 0.80)
	_start_overlay.anchor_left = 0.0
	_start_overlay.anchor_right = 1.0
	_start_overlay.anchor_top = 0.0
	_start_overlay.anchor_bottom = 1.0
	_start_overlay.visible = false
	add_child(_start_overlay)

	var start_center: CenterContainer = CenterContainer.new()
	start_center.anchor_left = 0.0
	start_center.anchor_right = 1.0
	start_center.anchor_top = 0.0
	start_center.anchor_bottom = 1.0
	_start_overlay.add_child(start_center)

	var start_modal: PanelContainer = PanelContainer.new()
	start_modal.custom_minimum_size = Vector2(460.0, 270.0)
	start_modal.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.18, 0.24, 0.98)))
	start_center.add_child(start_modal)

	var start_vbox: VBoxContainer = VBoxContainer.new()
	start_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	start_vbox.add_theme_constant_override("separation", 12)
	start_modal.add_child(start_vbox)

	var start_title: Label = _make_label("THE LAST VALLEY", 26, Color(0.96, 0.98, 1.0))
	start_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_vbox.add_child(start_title)

	var start_sub: Label = _make_label("Select Opponent AI Difficulty", 14, Color(0.76, 0.84, 0.94))
	start_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_vbox.add_child(start_sub)

	var normal_btn: Button = Button.new()
	normal_btn.text = "Normal — Approachable baseline AI (equal resources)"
	normal_btn.custom_minimum_size = Vector2(400.0, 40.0)
	normal_btn.pressed.connect(func() -> void: difficulty_selected.emit(MatchState.AIDifficulty.NORMAL, true))
	start_vbox.add_child(normal_btn)

	var difficult_btn: Button = Button.new()
	difficult_btn.text = "Difficult — Smart tactical & economic AI (equal resources)"
	difficult_btn.custom_minimum_size = Vector2(400.0, 40.0)
	difficult_btn.pressed.connect(func() -> void: difficulty_selected.emit(MatchState.AIDifficulty.DIFFICULT, true))
	start_vbox.add_child(difficult_btn)

	_start_hell_btn = Button.new()
	_start_hell_btn.text = "Hell — Threat-aware AI (+3 start Prod, +2/turn)"
	_start_hell_btn.custom_minimum_size = Vector2(400.0, 40.0)
	_start_hell_btn.pressed.connect(func() -> void: difficulty_selected.emit(MatchState.AIDifficulty.HELL, true))
	start_vbox.add_child(_start_hell_btn)


func _make_difficulty_option() -> OptionButton:
	var opt: OptionButton = OptionButton.new()
	opt.add_item("Normal", int(MatchState.AIDifficulty.NORMAL))
	opt.add_item("Difficult", int(MatchState.AIDifficulty.DIFFICULT))
	opt.add_item("Hell", int(MatchState.AIDifficulty.HELL))
	opt.select(0)
	return opt


func _build_difficulty_tooltip(state: MatchState) -> String:
	match state.ai_difficulty:
		MatchState.AIDifficulty.NORMAL:
			return "Normal: Baseline AI with equal resources. Selecting a new level starts a fresh match."
		MatchState.AIDifficulty.DIFFICULT:
			return "Difficult: Coordinated tactical & economic AI with equal resources. Selecting a new level starts a fresh match."
		MatchState.AIDifficulty.HELL:
			return "Hell: Threat-aware tactical AI (+%d starting Prod, +%d Prod/turn). Selecting a new level starts a fresh match." % [
				state.tuning.hell_rival_starting_prod_bonus,
				state.tuning.hell_rival_prod_per_turn_bonus,
			]
	return "Select opponent AI difficulty."


func _make_icon_group(icon_kind: String) -> HBoxContainer:
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_child(ResourceIcon.new(icon_kind))
	return hbox


func _make_section_header(text: String) -> Label:
	return _make_label(text, 11, Color(0.62, 0.72, 0.85))


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_panel_style(bg: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	sb.border_color = Color(0.24, 0.30, 0.38)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	return sb
