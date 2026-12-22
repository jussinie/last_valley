class_name MatchHUD
extends CanvasLayer

## Greybox HUD for The Last Valley MVP.
## Displays match stats, selected tile/unit info, action buttons with
## rule-sourced disabled reasons, rival turn log, and Victory/Defeat modal.

signal claim_pressed()
signal build_mine_pressed()
signal recruit_pressed()
signal end_turn_pressed()
signal restart_pressed()

var _round_label: Label
var _turn_label: Label
var _prod_label: Label
var _econ_label: Label
var _landmark_label: Label

var _tile_info_label: Label
var _unit_info_label: Label
var _feedback_label: Label
var _rival_log_label: Label

var _claim_btn: Button
var _mine_btn: Button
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
	feedback_message: String
) -> void:
	if state == null:
		return

	var player: NationState = state.get_nation(MatchState.NATION_PLAYER)
	var player_income: int = state.get_income_per_turn(MatchState.NATION_PLAYER)
	var econ_left: int = maxi(state.tuning.econ_actions_per_turn - player.econ_actions_used, 0)

	_round_label.text = "Round %d" % state.round_number
	_turn_label.text = "Turn: %s" % state.get_nation_name(state.active_nation_id)
	_prod_label.text = "Production: %d (+%d/turn)" % [player.production, player_income]
	_econ_label.text = "Econ Action: %d/%d left" % [econ_left, state.tuning.econ_actions_per_turn]

	var occ_id: int = state.get_landmark_occupant_id()
	var holder_text: String = "Uncontested"
	if state.landmark_holder_id != MatchState.NATION_NONE:
		holder_text = "%s (%d/%d rounds)" % [
			state.get_nation_name(state.landmark_holder_id),
			state.landmark_hold_rounds,
			state.tuning.landmark_hold_rounds,
		]
	elif occ_id != MatchState.NATION_NONE:
		holder_text = "%s on tile (0/%d)" % [
			state.get_nation_name(occ_id),
			state.tuning.landmark_hold_rounds,
		]
	_landmark_label.text = "Landmark: %s" % holder_text

	# Selected tile & unit info
	if has_selection and state.tiles.has(selected_coord):
		var tile: TileState = state.get_tile(selected_coord)
		_tile_info_label.text = (
			"Hex: %s\nTerrain: %s\nFeature: %s\nOwner: %s\nBuilding: %s" % [
				HexCoord.format_offset(tile.coord),
				tile.terrain_label(),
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
				hint_str = "\nClick a highlighted hex to Move or Attack."
			_unit_info_label.text = (
				"Soldier (%s)\nHealth: %d / %d\nStatus: %s%s" % [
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

	# Action button labels & legality (sourced strictly from MatchRules)
	_claim_btn.text = "Claim Tile (%d Prod)" % state.tuning.claim_tile_cost_prod
	_mine_btn.text = "Build Mine (%d Prod)" % state.tuning.build_mine_cost_prod
	_recruit_btn.text = "Recruit Soldier (%d Prod)" % state.tuning.recruit_soldier_cost_prod

	var claim_check: ActionResult
	var mine_check: ActionResult
	if has_selection:
		claim_check = rules.validate_claim_tile(state, MatchState.NATION_PLAYER, selected_coord)
		mine_check = rules.validate_build_mine(state, MatchState.NATION_PLAYER, selected_coord)
	else:
		claim_check = ActionResult.fail("Select an adjacent unowned tile first.")
		mine_check = ActionResult.fail("Select one of your owned tiles first.")

	var recruit_check: ActionResult = rules.validate_recruit_soldier(state, MatchState.NATION_PLAYER)

	_claim_btn.disabled = not claim_check.ok
	_claim_btn.tooltip_text = "" if claim_check.ok else claim_check.reason

	_mine_btn.disabled = not mine_check.ok
	_mine_btn.tooltip_text = "" if mine_check.ok else mine_check.reason

	_recruit_btn.disabled = not recruit_check.ok
	_recruit_btn.tooltip_text = "" if recruit_check.ok else recruit_check.reason

	_end_turn_btn.disabled = state.match_over or state.active_nation_id != MatchState.NATION_PLAYER

	# Feedback message: prefer explicit action feedback, otherwise show why selected tile actions are blocked.
	if not feedback_message.is_empty():
		_feedback_label.text = feedback_message
	elif state.match_over:
		_feedback_label.text = "Match finished. Click Restart to play again."
	elif has_selection:
		var hints: Array[String] = []
		if not claim_check.ok:
			hints.append("Claim: %s" % claim_check.reason)
		if not mine_check.ok:
			hints.append("Mine: %s" % mine_check.reason)
		if not recruit_check.ok:
			hints.append("Recruit: %s" % recruit_check.reason)
		_feedback_label.text = "\n".join(hints) if not hints.is_empty() else "Ready."
	else:
		_feedback_label.text = "Select a hex or Recruit a Soldier at your capital."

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
	top_hbox.add_theme_constant_override("separation", 20)
	top_panel.add_child(top_hbox)

	_round_label = _make_label("Round 1", 16, Color(0.95, 0.96, 0.98))
	_turn_label = _make_label("Turn: Player", 16, Color(0.45, 0.78, 1.0))
	_prod_label = _make_label("Production: 5 (+3/turn)", 16, Color(1.0, 0.86, 0.45))
	_econ_label = _make_label("Econ Action: 1/1 left", 15, Color(0.75, 0.92, 0.75))
	_landmark_label = _make_label("Landmark: Uncontested", 15, Color(1.0, 0.82, 0.35))
	_landmark_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_restart_btn = Button.new()
	_restart_btn.text = "Restart"
	_restart_btn.custom_minimum_size = Vector2(96.0, 32.0)
	_restart_btn.pressed.connect(func() -> void: restart_pressed.emit())

	top_hbox.add_child(_round_label)
	top_hbox.add_child(_turn_label)
	top_hbox.add_child(_prod_label)
	top_hbox.add_child(_econ_label)
	top_hbox.add_child(_landmark_label)
	top_hbox.add_child(_restart_btn)

	# Right side panel
	var side_panel: PanelContainer = PanelContainer.new()
	side_panel.anchor_left = 1.0
	side_panel.anchor_right = 1.0
	side_panel.anchor_top = 0.0
	side_panel.anchor_bottom = 1.0
	side_panel.offset_left = -340.0
	side_panel.offset_top = 56.0
	side_panel.offset_right = -12.0
	side_panel.offset_bottom = -12.0
	side_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.16, 0.21, 0.96)))
	add_child(side_panel)

	var side_vbox: VBoxContainer = VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 10)
	side_panel.add_child(side_vbox)

	side_vbox.add_child(_make_section_header("SELECTED HEX"))
	_tile_info_label = _make_label("", 13, Color(0.88, 0.90, 0.94))
	_tile_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_vbox.add_child(_tile_info_label)

	side_vbox.add_child(HSeparator.new())
	side_vbox.add_child(_make_section_header("UNIT"))
	_unit_info_label = _make_label("", 13, Color(0.88, 0.90, 0.94))
	_unit_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_vbox.add_child(_unit_info_label)

	side_vbox.add_child(HSeparator.new())
	side_vbox.add_child(_make_section_header("ACTIONS (1 ECON / TURN)"))

	_claim_btn = Button.new()
	_claim_btn.custom_minimum_size = Vector2(0.0, 34.0)
	_claim_btn.pressed.connect(func() -> void: claim_pressed.emit())
	side_vbox.add_child(_claim_btn)

	_mine_btn = Button.new()
	_mine_btn.custom_minimum_size = Vector2(0.0, 34.0)
	_mine_btn.pressed.connect(func() -> void: build_mine_pressed.emit())
	side_vbox.add_child(_mine_btn)

	_recruit_btn = Button.new()
	_recruit_btn.custom_minimum_size = Vector2(0.0, 34.0)
	_recruit_btn.pressed.connect(func() -> void: recruit_pressed.emit())
	side_vbox.add_child(_recruit_btn)

	_feedback_label = _make_label("", 12, Color(0.95, 0.80, 0.55))
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.custom_minimum_size = Vector2(0.0, 48.0)
	side_vbox.add_child(_feedback_label)

	_end_turn_btn = Button.new()
	_end_turn_btn.text = "End Turn"
	_end_turn_btn.custom_minimum_size = Vector2(0.0, 42.0)
	_end_turn_btn.pressed.connect(func() -> void: end_turn_pressed.emit())
	side_vbox.add_child(_end_turn_btn)

	side_vbox.add_child(HSeparator.new())
	side_vbox.add_child(_make_section_header("RIVAL LAST TURN"))
	_rival_log_label = _make_label("No rival actions yet.", 12, Color(0.86, 0.76, 0.76))
	_rival_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rival_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vbox.add_child(_rival_log_label)

	var legend: Label = _make_label(
		"Blue: Player | Red: Rival | Gold: Landmark (Hold 5 rounds) | Grey: Mountain",
		11,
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
	return _make_label(text, 12, Color(0.62, 0.72, 0.85))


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
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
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
