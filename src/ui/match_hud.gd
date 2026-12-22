class_name MatchHUD
extends CanvasLayer

## Greybox HUD for The Last Valley (Iteration 2).
## Displays match stats, Food/Population/Army cap, selected tile/unit info,
## combat preview, action buttons with rule-sourced disabled reasons, rival log,
## and Victory/Defeat modal.

signal claim_pressed()
signal build_improvement_pressed(building_type: TileState.Building)
signal recruit_pressed()
signal end_turn_pressed()
signal restart_pressed()

var _round_label: Label
var _prod_label: Label
var _food_label: Label
var _pop_label: Label
var _econ_label: Label
var _landmark_label: Label

var _tile_info_label: Label
var _unit_info_label: Label
var _combat_preview_label: Label
var _feedback_label: Label
var _rival_log_label: Label

var _claim_btn: Button
var _farm_btn: Button
var _mine_btn: Button
var _watchtower_btn: Button
var _recruit_btn: Button
var _end_turn_btn: Button
var _restart_btn: Button

var _overlay: ColorRect
var _result_title: Label
var _result_body: Label


func _ready() -> void:
	_build_ui()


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
	var econ_left: int = maxi(state.tuning.econ_actions_per_turn - player.econ_actions_used, 0)

	_round_label.text = "R%d (%s)" % [state.round_number, state.get_nation_name(state.active_nation_id)]
	_prod_label.text = "Prod: %d (+%d)" % [player.production, prod_total]
	_prod_label.tooltip_text = "Production/turn: +%d Capital, +%d Mines (%d)" % [
		breakdown["prod_capital"] as int,
		breakdown["prod_mines"] as int,
		breakdown["mine_count"] as int,
	]
	_food_label.text = "Food: %d/%d (+%d)" % [
		player.food,
		state.tuning.food_per_pop_growth,
		food_total,
	]
	_food_label.tooltip_text = "Food/turn: +%d Capital, +%d Farms (%d). Grows Population at %d." % [
		breakdown["food_capital"] as int,
		breakdown["food_farms"] as int,
		breakdown["farm_count"] as int,
		state.tuning.food_per_pop_growth,
	]
	_pop_label.text = "Pop: %d | Army: %d/%d" % [player.population, army_count, army_cap]
	_econ_label.text = "Econ: %d/%d" % [econ_left, state.tuning.econ_actions_per_turn]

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
		if tile.building == TileState.Building.WATCHTOWER:
			def_text = "+%d Def (+%d terrain, +%d tower)" % [
				total_def,
				terrain_def,
				state.tuning.watchtower_defense_bonus,
			]
		_tile_info_label.text = (
			"Hex: %s  |  Terrain: %s (%s)\nFeature: %s  |  Owner: %s\nBuilding: %s" % [
				HexCoord.format_offset(tile.coord),
				tile.terrain_label(),
				def_text,
				tile.feature_label(),
				state.get_nation_name(tile.owner_id),
				tile.building_label(),
			]
		)
		var unit: UnitState = state.get_unit_at(selected_coord)
		if unit != null:
			var status_str: String = "Exhausted" if unit.has_acted else "Ready"
			var hint_str: String = ""
			if unit.owner_id == MatchState.NATION_PLAYER and not unit.has_acted and not state.match_over:
				hint_str = "\nClick highlighted hex to Move or hover/click to Attack."
			_unit_info_label.text = (
				"Soldier (%s) — HP: %d / %d — %s%s" % [
					state.get_nation_name(unit.owner_id),
					unit.hp,
					unit.max_hp,
					status_str,
					hint_str,
				]
			)
		else:
			_unit_info_label.text = "No unit on this hex."
	else:
		_tile_info_label.text = "Click any hex on the board to inspect it."
		_unit_info_label.text = "No hex selected."

	# Combat preview (when hovering an adjacent legal enemy target)
	if combat_preview.get("valid", false) as bool:
		var dmg: int = combat_preview["damage"] as int
		var def_bonus: int = combat_preview["defender_def"] as int
		var def_kills: bool = combat_preview["defender_defeated"] as bool
		var retal: int = combat_preview["retaliation"] as int
		var atk_bonus: int = combat_preview["attacker_def"] as int
		var atk_kills: bool = combat_preview["attacker_defeated"] as bool
		var def_outcome: String = "DEFEATED" if def_kills else "%d HP left" % (combat_preview["defender_hp_after"] as int)
		var retal_line: String = "No retaliation (target defeated)."
		if not def_kills:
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
	_farm_btn.text = "Build Farm (%d Prod, +%d Food)" % [
		state.tuning.build_farm_cost_prod,
		state.tuning.farm_food_per_turn,
	]
	_mine_btn.text = "Build Mine (%d Prod, +%d Prod)" % [
		state.tuning.build_mine_cost_prod,
		state.tuning.mine_prod_per_turn,
	]
	_watchtower_btn.text = "Build Watchtower (%d Prod, +%d Def)" % [
		state.tuning.build_watchtower_cost_prod,
		state.tuning.watchtower_defense_bonus,
	]
	_recruit_btn.text = "Recruit Soldier (%d Prod)" % state.tuning.recruit_soldier_cost_prod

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

	var recruit_check: ActionResult = rules.validate_recruit_soldier(state, MatchState.NATION_PLAYER)

	_apply_button_check(_claim_btn, claim_check, input_locked)
	_apply_button_check(_farm_btn, farm_check, input_locked)
	_apply_button_check(_mine_btn, mine_check, input_locked)
	_apply_button_check(_watchtower_btn, tower_check, input_locked)
	_apply_button_check(_recruit_btn, recruit_check, input_locked)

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
		if not recruit_check.ok:
			hints.append("Recruit: %s" % recruit_check.reason)
		_feedback_label.text = "\n".join(hints) if not hints.is_empty() else "Ready."
	else:
		_feedback_label.text = "Select a hex to Claim/Build, or Recruit a Soldier."

	# Rival turn log
	if state.last_rival_events.is_empty():
		_rival_log_label.text = "No rival actions yet."
	else:
		_rival_log_label.text = "\n".join(state.last_rival_events)

	# Victory / Defeat modal
	_overlay.visible = state.match_over
	if state.match_over:
		if state.winner_id == MatchState.NATION_PLAYER:
			_result_title.text = "VICTORY!"
			_result_title.add_theme_color_override("font_color", Color(0.40, 0.80, 1.0))
			_result_body.text = (
				"You held the Central Landmark for %d consecutive rounds\n(Won on Round %d)." % [
					state.tuning.landmark_hold_rounds,
					state.round_number,
				]
			)
		else:
			_result_title.text = "DEFEAT"
			_result_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.40))
			_result_body.text = (
				"The Rival held the Central Landmark for %d consecutive rounds\n(Ended on Round %d)." % [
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
	top_hbox.add_theme_constant_override("separation", 16)
	top_panel.add_child(top_hbox)

	_round_label = _make_label("R1 (Player)", 15, Color(0.95, 0.96, 0.98))
	_prod_label = _make_label("Prod: 5 (+3)", 15, Color(1.0, 0.86, 0.45))
	_prod_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_food_label = _make_label("Food: 0/6 (+2)", 15, Color(0.58, 0.94, 0.62))
	_food_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_pop_label = _make_label("Pop: 2 | Army: 0/2", 15, Color(0.68, 0.86, 1.0))
	_econ_label = _make_label("Econ: 1/1", 14, Color(0.82, 0.92, 0.82))
	_landmark_label = _make_label("Landmark: Uncontested", 14, Color(1.0, 0.82, 0.35))
	_landmark_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_restart_btn = Button.new()
	_restart_btn.text = "Restart"
	_restart_btn.custom_minimum_size = Vector2(88.0, 32.0)
	_restart_btn.pressed.connect(func() -> void: restart_pressed.emit())

	top_hbox.add_child(_round_label)
	top_hbox.add_child(_prod_label)
	top_hbox.add_child(_food_label)
	top_hbox.add_child(_pop_label)
	top_hbox.add_child(_econ_label)
	top_hbox.add_child(_landmark_label)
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
	side_vbox.add_theme_constant_override("separation", 7)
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
	side_vbox.add_child(_make_section_header("ACTIONS (1 ECON / TURN)"))

	_claim_btn = Button.new()
	_claim_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_claim_btn.pressed.connect(func() -> void: claim_pressed.emit())
	side_vbox.add_child(_claim_btn)

	_farm_btn = Button.new()
	_farm_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_farm_btn.pressed.connect(func() -> void: build_improvement_pressed.emit(TileState.Building.FARM))
	side_vbox.add_child(_farm_btn)

	_mine_btn = Button.new()
	_mine_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_mine_btn.pressed.connect(func() -> void: build_improvement_pressed.emit(TileState.Building.MINE))
	side_vbox.add_child(_mine_btn)

	_watchtower_btn = Button.new()
	_watchtower_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_watchtower_btn.pressed.connect(func() -> void: build_improvement_pressed.emit(TileState.Building.WATCHTOWER))
	side_vbox.add_child(_watchtower_btn)

	_recruit_btn = Button.new()
	_recruit_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_recruit_btn.pressed.connect(func() -> void: recruit_pressed.emit())
	side_vbox.add_child(_recruit_btn)

	_feedback_label = _make_label("", 11, Color(0.95, 0.80, 0.55))
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.custom_minimum_size = Vector2(0.0, 42.0)
	side_vbox.add_child(_feedback_label)

	_end_turn_btn = Button.new()
	_end_turn_btn.text = "End Turn"
	_end_turn_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_end_turn_btn.pressed.connect(func() -> void: end_turn_pressed.emit())
	side_vbox.add_child(_end_turn_btn)

	side_vbox.add_child(HSeparator.new())
	side_vbox.add_child(_make_section_header("RIVAL LAST TURN"))
	_rival_log_label = _make_label("No rival actions yet.", 11, Color(0.86, 0.76, 0.76))
	_rival_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rival_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vbox.add_child(_rival_log_label)

	var legend: Label = _make_label(
		"Forest: +1 Def | Hills: +2 Def | Watchtower: +1 Def | Landmark: Hold 5 rounds",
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

	var replay_btn: Button = Button.new()
	replay_btn.text = "Play Again (Restart)"
	replay_btn.custom_minimum_size = Vector2(220.0, 44.0)
	replay_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	replay_btn.pressed.connect(func() -> void: restart_pressed.emit())
	modal_vbox.add_child(replay_btn)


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
