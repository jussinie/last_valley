class_name MainMatch
extends Node2D

## Composition root wiring input & AI -> sim -> render & UI.
## Owns match state explicitly so Restart simply constructs a fresh MatchState.

@export var tuning: GameTuning = preload("res://src/config/default_tuning.tres")
@export var map_definition: MapDefinition = preload("res://src/config/default_map.tres")

const ACTION_LOCK_SECONDS: float = 0.18
const DEFAULT_CAMERA_ZOOM: float = 0.90

var _rules: MatchRules = MatchRules.new()
var _rival_ai: RivalAI = RivalAI.new()
var _layout: HexLayout = HexLayout.new(48.0, Vector2(120.0, 110.0))
var _state: MatchState = null

var _camera: Camera2D
var _board_view: HexBoardView
var _board_input: BoardInput
var _hud: MatchHUD

var _has_selection: bool = false
var _selected_coord: Vector2i = Vector2i.ZERO
var _legal_moves: Array[Vector2i] = []
var _legal_attacks: Array[Vector2i] = []

var _has_hover: bool = false
var _hovered_coord: Vector2i = Vector2i.ZERO
var _has_hover_attack: bool = false
var _hover_combat_preview: Dictionary = {}

var _input_locked: bool = false
var _match_generation: int = 0
var _ai_difficulty: MatchState.AIDifficulty = MatchState.AIDifficulty.NORMAL
var _awaiting_difficulty_choice: bool = true
var _feedback_message: String = ""


func _ready() -> void:
	_camera = Camera2D.new()
	_camera.name = "BoardCamera"
	_camera.enabled = true
	_camera.zoom = Vector2(DEFAULT_CAMERA_ZOOM, DEFAULT_CAMERA_ZOOM)
	add_child(_camera)

	_board_view = HexBoardView.new()
	_board_view.name = "HexBoardView"
	_board_view.configure(_layout)
	add_child(_board_view)

	_board_input = BoardInput.new()
	_board_input.name = "BoardInput"
	add_child(_board_input)
	_board_input.hex_clicked.connect(_on_hex_clicked)
	_board_input.hex_hovered.connect(_on_hex_hovered)
	_board_input.hex_hover_cleared.connect(_on_hex_hover_cleared)
	_board_input.deselect_requested.connect(_on_deselect_requested)
	_board_input.focus_capital_requested.connect(_on_focus_capital_requested)
	_board_input.focus_landmark_requested.connect(_on_focus_landmark_requested)

	_hud = MatchHUD.new()
	_hud.name = "MatchHUD"
	add_child(_hud)
	_hud.claim_pressed.connect(_on_claim_pressed)
	_hud.build_improvement_pressed.connect(_on_build_improvement_pressed)
	_hud.upgrade_capital_pressed.connect(_on_upgrade_capital_pressed)
	_hud.recruit_unit_pressed.connect(_on_recruit_unit_pressed)
	_hud.end_turn_pressed.connect(_on_end_turn_pressed)
	_hud.restart_pressed.connect(_on_restart_pressed)
	_hud.focus_capital_pressed.connect(_on_focus_capital_requested)
	_hud.difficulty_selected.connect(_on_difficulty_selected)

	_start_new_match()
	_awaiting_difficulty_choice = true
	_board_input.set_input_locked(true)
	_hud.set_start_prompt_visible(true)


func _start_new_match() -> void:
	_match_generation += 1
	_input_locked = false
	_board_input.set_input_locked(false)
	_board_view.clear_effects()

	_state = _rules.create_match(map_definition, tuning, _ai_difficulty)
	var bounds: Rect2 = _layout.get_board_bounds(_state.tile_coords)
	_board_input.configure(_layout, _state, _camera, bounds)
	_camera.zoom = Vector2(DEFAULT_CAMERA_ZOOM, DEFAULT_CAMERA_ZOOM)
	_focus_camera_on_home_valley()

	_has_selection = false
	_selected_coord = Vector2i.ZERO
	_legal_moves.clear()
	_legal_attacks.clear()
	_has_hover = false
	_has_hover_attack = false
	_hover_combat_preview = {}
	_feedback_message = "AI: %s | Farms thrive on Plains (+%dF), Mines on Hills (+%dP). Upgrade Capital for Archers & Raiders." % [
		MatchState.get_difficulty_name(_ai_difficulty),
		tuning.farm_food_plains,
		tuning.mine_prod_hills,
	]
	_sync_views()


func _focus_camera_on_home_valley() -> void:
	if _camera == null or _state == null:
		return
	var player: NationState = _state.get_nation(MatchState.NATION_PLAYER)
	if player == null:
		return
	var cap_pos: Vector2 = _layout.axial_to_pixel(player.capital_coord)
	var lm_pos: Vector2 = _layout.axial_to_pixel(_state.landmark_coord)
	# Frame the player's home valley + approach toward the landmark, offset for the right HUD.
	var target: Vector2 = cap_pos.lerp(lm_pos, 0.35) + Vector2(140.0, 0.0)
	_camera.position = target
	_board_input.clamp_camera()


func _on_focus_capital_requested() -> void:
	if _camera == null or _state == null:
		return
	var player: NationState = _state.get_nation(MatchState.NATION_PLAYER)
	if player == null:
		return
	_camera.position = _layout.axial_to_pixel(player.capital_coord) + Vector2(140.0, 0.0)
	_board_input.clamp_camera()


func _on_focus_landmark_requested() -> void:
	if _camera == null or _state == null or not _state.has_landmark:
		return
	_camera.position = _layout.axial_to_pixel(_state.landmark_coord) + Vector2(140.0, 0.0)
	_board_input.clamp_camera()


func _on_hex_hovered(coord: Vector2i) -> void:
	_has_hover = true
	_hovered_coord = coord
	_recompute_combat_preview()
	_sync_views()


func _on_hex_hover_cleared() -> void:
	_has_hover = false
	_has_hover_attack = false
	_hover_combat_preview = {}
	_sync_views()


func _on_hex_clicked(coord: Vector2i) -> void:
	if _state == null or _input_locked:
		return

	# If a friendly ready soldier is selected and the player clicks a legal target, execute move/attack.
	if not _state.match_over and _has_selection and _state.active_nation_id == MatchState.NATION_PLAYER:
		if _legal_moves.has(coord):
			var from_coord: Vector2i = _selected_coord
			var moving_unit: UnitState = _state.get_unit_at(from_coord)
			var unit_name: String = moving_unit.unit_type_label() if moving_unit != null else "Unit"
			var move_res: ActionResult = _rules.execute_move_unit(
				_state,
				MatchState.NATION_PLAYER,
				from_coord,
				coord
			)
			if move_res.ok:
				_selected_coord = coord
				_feedback_message = "%s moved to %s." % [unit_name, HexCoord.format_offset(coord)]
				_board_view.add_action_trail(from_coord, coord, Color(0.32, 0.95, 0.72, 0.9))
				_lock_input_briefly()
			else:
				_feedback_message = move_res.reason
			_recompute_unit_highlights()
			_sync_views()
			return

		if _legal_attacks.has(coord):
			var from_coord: Vector2i = _selected_coord
			var atk_res: ActionResult = _rules.execute_attack_unit(
				_state,
				MatchState.NATION_PLAYER,
				from_coord,
				coord
			)
			if atk_res.ok and not atk_res.events.is_empty():
				var ev: Dictionary = atk_res.events[0]
				var dmg: int = ev["damage"] as int
				var defeated: bool = ev["defeated"] as bool
				var retal: int = ev["retaliation"] as int
				var atk_defeated: bool = ev["attacker_defeated"] as bool
				var is_ranged: bool = ev["is_ranged"] as bool
				var atk_name: String = ev["attacker_name"] as String
				var tgt_name: String = ev["target_name"] as String

				var trail_color: Color = Color(1.0, 0.78, 0.25, 0.95) if is_ranged else Color(1.0, 0.45, 0.20, 0.95)
				_board_view.add_action_trail(from_coord, coord, trail_color, is_ranged)
				_board_view.add_floating_text(coord, "-%d" % dmg, Color(1.0, 0.42, 0.32))
				if retal > 0:
					_board_view.add_floating_text(from_coord, "-%d" % retal, Color(1.0, 0.75, 0.35))

				if defeated:
					_feedback_message = "%s defeated Rival %s at %s (-%d dmg)!" % [
						atk_name,
						tgt_name,
						HexCoord.format_offset(coord),
						dmg,
					]
				elif atk_defeated:
					_feedback_message = "%s dealt %d dmg, but Rival retaliated for %d and defeated it!" % [
						atk_name,
						dmg,
						retal,
					]
				elif is_ranged:
					var rem_r: int = ev["remaining_hp"] as int
					_feedback_message = "%s shot Rival %s for %d dmg (%d HP left, no retaliation)." % [
						atk_name,
						tgt_name,
						dmg,
						rem_r,
					]
				else:
					var rem: int = ev["remaining_hp"] as int
					_feedback_message = "%s dealt %d dmg (%d HP left); took %d retaliation." % [
						atk_name,
						dmg,
						rem,
						retal,
					]
				_lock_input_briefly()
			else:
				_feedback_message = atk_res.reason
			_recompute_unit_highlights()
			_sync_views()
			return

	# Otherwise select the clicked hex.
	_has_selection = true
	_selected_coord = coord
	_feedback_message = ""
	_recompute_unit_highlights()
	_sync_views()


func _on_deselect_requested() -> void:
	if _input_locked:
		return
	_has_selection = false
	_legal_moves.clear()
	_legal_attacks.clear()
	_has_hover_attack = false
	_hover_combat_preview = {}
	_feedback_message = ""
	_sync_views()


func _on_claim_pressed() -> void:
	if _input_locked:
		return
	if not _has_selection:
		_feedback_message = "Select an adjacent unowned tile first."
		_sync_views()
		return

	var res: ActionResult = _rules.execute_claim_tile(_state, MatchState.NATION_PLAYER, _selected_coord)
	if res.ok:
		_feedback_message = "Claimed %s (-%d Prod)." % [
			HexCoord.format_offset(_selected_coord),
			tuning.claim_tile_cost_prod,
		]
		_board_view.add_floating_text(_selected_coord, "CLAIMED", Color(0.45, 0.80, 1.0))
	else:
		_feedback_message = res.reason
	_sync_views()


func _on_build_improvement_pressed(building_type: TileState.Building) -> void:
	if _input_locked:
		return
	if not _has_selection:
		_feedback_message = "Select one of your owned tiles first."
		_sync_views()
		return

	var res: ActionResult = _rules.execute_build_improvement(
		_state,
		MatchState.NATION_PLAYER,
		_selected_coord,
		building_type
	)
	if res.ok and not res.events.is_empty():
		var ev: Dictionary = res.events[0]
		var turns: int = ev["turns"] as int
		var tile: TileState = _state.get_tile(_selected_coord)
		var label: String = _rules.get_building_name(building_type)
		var effect: String = ""
		match building_type:
			TileState.Building.FARM:
				effect = "+%d Food/turn" % _state.get_farm_yield_for_terrain(tile.terrain)
			TileState.Building.MINE:
				effect = "+%d Prod/turn" % _state.get_mine_yield_for_terrain(tile.terrain)
			TileState.Building.WATCHTOWER:
				effect = "+%d Def" % tuning.watchtower_defense_bonus
			_:
				pass
		_feedback_message = "Started %s at %s (%dT -> %s)." % [
			label,
			HexCoord.format_offset(_selected_coord),
			turns,
			effect,
		]
		_board_view.add_floating_text(_selected_coord, "BLD %dT" % turns, Color(1.0, 0.86, 0.45))
	else:
		_feedback_message = res.reason
	_sync_views()


func _on_upgrade_capital_pressed() -> void:
	if _input_locked:
		return
	var res: ActionResult = _rules.execute_upgrade_capital(_state, MatchState.NATION_PLAYER)
	if res.ok and not res.events.is_empty():
		var ev: Dictionary = res.events[0]
		var target_tier: int = ev["target_tier"] as int
		var tier_name: String = ev["tier_name"] as String
		var turns: int = ev["turns"] as int
		var cap_coord: Vector2i = ev["coord"] as Vector2i
		_feedback_message = "Started Capital upgrade -> Tier %d %s (%d turns)." % [target_tier, tier_name, turns]
		_board_view.add_floating_text(cap_coord, "UPG %dT" % turns, Color(1.0, 0.86, 0.42), -24.0)
	else:
		_feedback_message = res.reason
	_sync_views()


func _on_recruit_unit_pressed(unit_type: UnitState.UnitType) -> void:
	if _input_locked:
		return
	var res: ActionResult = _rules.execute_recruit_unit(_state, MatchState.NATION_PLAYER, unit_type)
	if res.ok:
		var player: NationState = _state.get_nation(MatchState.NATION_PLAYER)
		var unit_name: String = _rules.get_unit_name(unit_type)
		_has_selection = true
		_selected_coord = player.capital_coord
		_feedback_message = "Recruited %s at Capital %s." % [unit_name, HexCoord.format_offset(player.capital_coord)]
		_board_view.add_floating_text(player.capital_coord, "+%s" % unit_name.to_upper(), Color(0.45, 0.80, 1.0))
	else:
		_feedback_message = res.reason
	_recompute_unit_highlights()
	_sync_views()


func _on_end_turn_pressed() -> void:
	if _input_locked or _state.match_over or _state.active_nation_id != MatchState.NATION_PLAYER:
		return

	var to_rival: ActionResult = _rules.end_turn(_state)
	if not to_rival.ok:
		_feedback_message = to_rival.reason
		_sync_views()
		return
	for r_ev: Dictionary in to_rival.events:
		if r_ev.get("type", "") == "turn_started":
			for h_var: Variant in (r_ev.get("healed_units", []) as Array):
				var h_ev: Dictionary = h_var as Dictionary
				_board_view.add_floating_text(h_ev["coord"] as Vector2i, "+%d HP" % (h_ev["amount"] as int), Color(0.45, 0.96, 0.56))

	var _rival_log: Array[String] = _rival_ai.execute_turn(_state, _rules)

	var to_next_round: ActionResult = _rules.end_turn(_state)
	if not to_next_round.ok:
		_feedback_message = to_next_round.reason
	elif _state.match_over:
		_feedback_message = "%s wins the match!" % _state.get_nation_name(_state.winner_id)
	else:
		var prod_inc: int = _state.get_income_per_turn(MatchState.NATION_PLAYER)
		var food_inc: int = _state.get_food_income_per_turn(MatchState.NATION_PLAYER)
		var notes: Array[String] = []
		var player: NationState = _state.get_nation(MatchState.NATION_PLAYER)
		for ev: Dictionary in to_next_round.events:
			if ev.get("type", "") != "turn_started":
				continue
			if (ev.get("pop_gained", 0) as int) > 0:
				var gained: int = ev["pop_gained"] as int
				notes.append("Pop +%d!" % gained)
				_board_view.add_floating_text(player.capital_coord, "POP +%d" % gained, Color(0.55, 0.96, 0.62))
			var cap_done: int = ev.get("capital_completed_tier", 0) as int
			if cap_done > 0:
				var t_name: String = _state.get_capital_tier_name(cap_done)
				notes.append("Capital -> T%d %s!" % [cap_done, t_name])
				_board_view.add_floating_text(player.capital_coord, "T%d %s!" % [cap_done, t_name.to_upper()], Color(1.0, 0.90, 0.40), -36.0)
			var done_blds: Array = ev.get("completed_buildings", []) as Array
			for b_var: Variant in done_blds:
				var b_ev: Dictionary = b_var as Dictionary
				var b_coord: Vector2i = b_ev["coord"] as Vector2i
				var b_name: String = b_ev["building_name"] as String
				notes.append("%s online!" % b_name)
				_board_view.add_floating_text(b_coord, "%s ONLINE!" % b_name.to_upper(), Color(0.88, 0.98, 0.62), -28.0)
			var healed_list: Array = ev.get("healed_units", []) as Array
			for h_var: Variant in healed_list:
				var h_ev: Dictionary = h_var as Dictionary
				_board_view.add_floating_text(h_ev["coord"] as Vector2i, "+%d HP" % (h_ev["amount"] as int), Color(0.45, 0.96, 0.56))
		_spawn_player_income_popups()
		var extra_note: String = (" | " + ", ".join(notes)) if not notes.is_empty() else ""
		_feedback_message = "Round %d (+%d Prod, +%d Food%s)." % [
			_state.round_number,
			prod_inc,
			food_inc,
			extra_note,
		]

	_recompute_unit_highlights()
	_sync_views()


func _spawn_player_income_popups() -> void:
	var player: NationState = _state.get_nation(MatchState.NATION_PLAYER)
	if player != null:
		var cap_p: int = _state.get_capital_prod_per_turn(MatchState.NATION_PLAYER)
		var cap_f: int = _state.get_capital_food_per_turn(MatchState.NATION_PLAYER)
		_board_view.add_floating_text(
			player.capital_coord,
			"+%dP +%dF" % [cap_p, cap_f],
			Color(1.0, 0.90, 0.55),
			-28.0
		)
	for coord: Vector2i in _state.tile_coords:
		var tile: TileState = _state.tiles[coord] as TileState
		if tile.owner_id != MatchState.NATION_PLAYER:
			continue
		if tile.building == TileState.Building.MINE and tile.is_building_active():
			var mine_p: int = _state.get_mine_yield_for_terrain(tile.terrain)
			_board_view.add_floating_text(coord, "+%d Prod" % mine_p, Color(1.0, 0.84, 0.36))
		elif tile.building == TileState.Building.FARM and tile.is_building_active():
			var farm_f: int = _state.get_farm_yield_for_terrain(tile.terrain)
			_board_view.add_floating_text(coord, "+%d Food" % farm_f, Color(0.54, 0.96, 0.58))


func _on_restart_pressed() -> void:
	_start_new_match()


func _on_difficulty_selected(difficulty: MatchState.AIDifficulty, restart_immediately: bool) -> void:
	_ai_difficulty = difficulty
	if _awaiting_difficulty_choice:
		_awaiting_difficulty_choice = false
		_hud.set_start_prompt_visible(false)
		_start_new_match()
		return
	if restart_immediately:
		_start_new_match()
		_feedback_message = "Started new match — AI Difficulty: %s." % MatchState.get_difficulty_name(_ai_difficulty)
		_sync_views()


func _lock_input_briefly() -> void:
	_input_locked = true
	_board_input.set_input_locked(true)
	var gen: int = _match_generation
	get_tree().create_timer(ACTION_LOCK_SECONDS).timeout.connect(func() -> void:
		if gen != _match_generation:
			return
		_input_locked = false
		_board_input.set_input_locked(false)
		_sync_views()
	)


func _recompute_unit_highlights() -> void:
	_legal_moves.clear()
	_legal_attacks.clear()
	if not _has_selection or _state == null or _state.match_over:
		_recompute_combat_preview()
		return
	var unit: UnitState = _state.get_unit_at(_selected_coord)
	if unit == null or unit.owner_id != MatchState.NATION_PLAYER:
		_recompute_combat_preview()
		return
	_legal_moves = _rules.get_legal_moves(_state, _selected_coord)
	_legal_attacks = _rules.get_legal_attacks(_state, _selected_coord)
	_recompute_combat_preview()


func _recompute_combat_preview() -> void:
	_has_hover_attack = false
	_hover_combat_preview = {}
	if _state == null or _state.match_over or not _has_selection or not _has_hover:
		return
	if _legal_attacks.has(_hovered_coord):
		_hover_combat_preview = _rules.preview_combat(_state, _selected_coord, _hovered_coord)
		_has_hover_attack = _hover_combat_preview.get("valid", false) as bool


func _sync_views() -> void:
	_board_view.refresh(
		_state,
		_has_selection,
		_selected_coord,
		_legal_moves,
		_legal_attacks,
		_has_hover_attack,
		_hovered_coord,
		_hover_combat_preview
	)
	_hud.refresh(
		_state,
		_rules,
		_has_selection,
		_selected_coord,
		_feedback_message,
		_hover_combat_preview,
		_input_locked
	)
