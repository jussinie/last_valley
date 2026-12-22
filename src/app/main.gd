class_name MainMatch
extends Node2D

## Composition root wiring input & AI -> sim -> render & UI.
## Owns match state explicitly so Restart simply constructs a fresh MatchState.

@export var tuning: GameTuning = preload("res://src/config/default_tuning.tres")
@export var map_definition: MapDefinition = preload("res://src/config/default_map.tres")

var _rules: MatchRules = MatchRules.new()
var _rival_ai: RivalAI = RivalAI.new()
var _layout: HexLayout = HexLayout.new(48.0, Vector2(180.0, 140.0))
var _state: MatchState = null

var _board_view: HexBoardView
var _board_input: BoardInput
var _hud: MatchHUD

var _has_selection: bool = false
var _selected_coord: Vector2i = Vector2i.ZERO
var _legal_moves: Array[Vector2i] = []
var _legal_attacks: Array[Vector2i] = []
var _feedback_message: String = ""


func _ready() -> void:
	_board_view = HexBoardView.new()
	_board_view.name = "HexBoardView"
	_board_view.configure(_layout)
	add_child(_board_view)

	_board_input = BoardInput.new()
	_board_input.name = "BoardInput"
	add_child(_board_input)
	_board_input.hex_clicked.connect(_on_hex_clicked)
	_board_input.deselect_requested.connect(_on_deselect_requested)

	_hud = MatchHUD.new()
	_hud.name = "MatchHUD"
	add_child(_hud)
	_hud.claim_pressed.connect(_on_claim_pressed)
	_hud.build_mine_pressed.connect(_on_build_mine_pressed)
	_hud.recruit_pressed.connect(_on_recruit_pressed)
	_hud.end_turn_pressed.connect(_on_end_turn_pressed)
	_hud.restart_pressed.connect(_on_restart_pressed)

	_start_new_match()


func _start_new_match() -> void:
	_state = _rules.create_match(map_definition, tuning)
	_board_input.configure(_layout, _state)
	_has_selection = false
	_selected_coord = Vector2i.ZERO
	_legal_moves.clear()
	_legal_attacks.clear()
	_feedback_message = "Match started. Claim, build a mine, or recruit a soldier!"
	_sync_views()


func _on_hex_clicked(coord: Vector2i) -> void:
	if _state == null:
		return

	# If a friendly ready soldier is selected and the player clicks a legal target, execute move/attack.
	if not _state.match_over and _has_selection and _state.active_nation_id == MatchState.NATION_PLAYER:
		if _legal_moves.has(coord):
			var move_res: ActionResult = _rules.execute_move_unit(
				_state,
				MatchState.NATION_PLAYER,
				_selected_coord,
				coord
			)
			if move_res.ok:
				_selected_coord = coord
				_feedback_message = "Soldier moved to %s." % HexCoord.format_offset(coord)
			else:
				_feedback_message = move_res.reason
			_recompute_unit_highlights()
			_sync_views()
			return

		if _legal_attacks.has(coord):
			var atk_res: ActionResult = _rules.execute_attack_unit(
				_state,
				MatchState.NATION_PLAYER,
				_selected_coord,
				coord
			)
			if atk_res.ok and not atk_res.events.is_empty():
				var ev: Dictionary = atk_res.events[0]
				var dmg: int = ev["damage"] as int
				var defeated: bool = ev["defeated"] as bool
				if defeated:
					_feedback_message = "Attacked Rival at %s for %d damage — defeated!" % [
						HexCoord.format_offset(coord),
						dmg,
					]
				else:
					var rem: int = ev["remaining_hp"] as int
					_feedback_message = "Attacked Rival at %s for %d damage (%d HP left)." % [
						HexCoord.format_offset(coord),
						dmg,
						rem,
					]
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
	_has_selection = false
	_legal_moves.clear()
	_legal_attacks.clear()
	_feedback_message = ""
	_sync_views()


func _on_claim_pressed() -> void:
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
	else:
		_feedback_message = res.reason
	_sync_views()


func _on_build_mine_pressed() -> void:
	if not _has_selection:
		_feedback_message = "Select one of your owned tiles first."
		_sync_views()
		return

	var res: ActionResult = _rules.execute_build_mine(_state, MatchState.NATION_PLAYER, _selected_coord)
	if res.ok:
		_feedback_message = "Built Mine at %s (+%d Prod/turn)." % [
			HexCoord.format_offset(_selected_coord),
			tuning.mine_prod_per_turn,
		]
	else:
		_feedback_message = res.reason
	_sync_views()


func _on_recruit_pressed() -> void:
	var res: ActionResult = _rules.execute_recruit_soldier(_state, MatchState.NATION_PLAYER)
	if res.ok:
		var player: NationState = _state.get_nation(MatchState.NATION_PLAYER)
		_has_selection = true
		_selected_coord = player.capital_coord
		_feedback_message = "Recruited Soldier at Capital %s." % HexCoord.format_offset(player.capital_coord)
	else:
		_feedback_message = res.reason
	_recompute_unit_highlights()
	_sync_views()


func _on_end_turn_pressed() -> void:
	if _state.match_over or _state.active_nation_id != MatchState.NATION_PLAYER:
		return

	var to_rival: ActionResult = _rules.end_turn(_state)
	if not to_rival.ok:
		_feedback_message = to_rival.reason
		_sync_views()
		return

	var _rival_log: Array[String] = _rival_ai.execute_turn(_state, _rules)

	var to_next_round: ActionResult = _rules.end_turn(_state)
	if not to_next_round.ok:
		_feedback_message = to_next_round.reason
	elif _state.match_over:
		_feedback_message = "%s wins the match!" % _state.get_nation_name(_state.winner_id)
	else:
		var income: int = _state.get_income_per_turn(MatchState.NATION_PLAYER)
		_feedback_message = "Round %d started (+%d Production)." % [_state.round_number, income]

	_recompute_unit_highlights()
	_sync_views()


func _on_restart_pressed() -> void:
	_start_new_match()


func _recompute_unit_highlights() -> void:
	_legal_moves.clear()
	_legal_attacks.clear()
	if not _has_selection or _state == null or _state.match_over:
		return
	var unit: UnitState = _state.get_unit_at(_selected_coord)
	if unit == null or unit.owner_id != MatchState.NATION_PLAYER:
		return
	_legal_moves = _rules.get_legal_moves(_state, _selected_coord)
	_legal_attacks = _rules.get_legal_attacks(_state, _selected_coord)


func _sync_views() -> void:
	_board_view.refresh(_state, _has_selection, _selected_coord, _legal_moves, _legal_attacks)
	_hud.refresh(_state, _rules, _has_selection, _selected_coord, _feedback_message)
