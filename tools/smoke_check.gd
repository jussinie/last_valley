extends SceneTree

## Headless smoke check for The Last Valley MVP rules layer (LAST-5).
## Run with: godot --headless --path . --script res://tools/smoke_check.gd

var _failures: Array[String] = []


func _init() -> void:
	var tuning: GameTuning = load("res://src/config/default_tuning.tres") as GameTuning
	var map_def: MapDefinition = load("res://src/config/default_map.tres") as MapDefinition
	_assert(tuning != null, "default_tuning.tres loads as GameTuning")
	_assert(map_def != null, "default_map.tres loads as MapDefinition")

	var main_scene: PackedScene = load("res://src/app/main.tscn") as PackedScene
	_assert(main_scene != null, "main.tscn loads cleanly")

	if tuning != null and map_def != null:
		_check_economy_and_turn_cycle(map_def, tuning)
		_check_movement_and_combat(map_def, tuning)
		_check_rival_ai_turns(map_def, tuning)
		_check_landmark_countdown_reset_and_win(map_def, tuning)

	if _failures.is_empty():
		print("ALL SMOKE CHECKS PASSED.")
		quit(0)
	else:
		for msg: String in _failures:
			push_error("SMOKE CHECK FAILED: " + msg)
		quit(1)


func _check_economy_and_turn_cycle(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	_assert(state.tiles.size() == 49, "7x7 map has 49 tiles")
	_assert(state.has_landmark, "Map contains central landmark")

	var player: NationState = state.get_nation(MatchState.NATION_PLAYER)
	_assert(player.production == tuning.starting_production, "Player starts with starting_production")

	# Build a mine on owned tile (0, 5)
	var mine_coord: Vector2i = HexCoord.offset_to_axial(0, 5)
	var mine_res: ActionResult = rules.execute_build_mine(state, MatchState.NATION_PLAYER, mine_coord)
	_assert(mine_res.ok, "Build mine on owned tile succeeds: " + mine_res.reason)
	_assert(
		player.production == tuning.starting_production - tuning.build_mine_cost_prod,
		"Build mine deducts production"
	)

	# Second economic action in same turn must be blocked
	var claim_coord: Vector2i = HexCoord.offset_to_axial(2, 5)
	var second_econ: ActionResult = rules.execute_claim_tile(state, MatchState.NATION_PLAYER, claim_coord)
	_assert(not second_econ.ok, "Second economic action in same turn is blocked")

	# Advance through Rival turn to Round 2
	_assert(rules.end_turn(state).ok, "End player turn succeeds")
	_assert(state.active_nation_id == MatchState.NATION_RIVAL, "Active nation switches to Rival")
	_assert(
		state.get_nation(MatchState.NATION_RIVAL).production == tuning.starting_production,
		"Rival does not get duplicate payout on Round 1"
	)
	_assert(rules.end_turn(state).ok, "End rival turn advances to Round 2")
	_assert(state.round_number == 2, "Round increments to 2")

	var expected_income: int = tuning.capital_prod_per_turn + tuning.mine_prod_per_turn
	_assert(
		player.production == (tuning.starting_production - tuning.build_mine_cost_prod + expected_income),
		"Player receives exact capital + mine income once on Round 2"
	)

	# Claim an adjacent unowned tile on Round 2
	var claim_res: ActionResult = rules.execute_claim_tile(state, MatchState.NATION_PLAYER, claim_coord)
	_assert(claim_res.ok, "Claiming adjacent unowned tile succeeds: " + claim_res.reason)
	_assert(state.get_tile(claim_coord).owner_id == MatchState.NATION_PLAYER, "Claimed tile is now owned by Player")

	# Cannot claim mountain
	var mountain_coord: Vector2i = HexCoord.offset_to_axial(1, 3)
	_assert(
		not rules.validate_claim_tile(state, MatchState.NATION_PLAYER, mountain_coord).ok,
		"Mountain cannot be claimed"
	)


func _check_movement_and_combat(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	# Recruit player soldier at capital (1, 5)
	var recruit_res: ActionResult = rules.execute_recruit_soldier(state, MatchState.NATION_PLAYER)
	_assert(recruit_res.ok, "Player recruits soldier on Turn 1: " + recruit_res.reason)

	var cap_coord: Vector2i = HexCoord.offset_to_axial(1, 5)
	var step_coord: Vector2i = HexCoord.offset_to_axial(2, 5)
	var move_res: ActionResult = rules.execute_move_unit(state, MatchState.NATION_PLAYER, cap_coord, step_coord)
	_assert(move_res.ok, "Soldier moves 1 adjacent hex: " + move_res.reason)

	# Exhausted soldier cannot move again same turn
	var second_move: ActionResult = rules.execute_move_unit(
		state,
		MatchState.NATION_PLAYER,
		step_coord,
		HexCoord.offset_to_axial(3, 5)
	)
	_assert(not second_move.ok, "Exhausted soldier cannot move again same turn")

	# Place an enemy soldier adjacent at (3, 5) via state setup to verify fixed-damage combat
	var enemy_coord: Vector2i = HexCoord.offset_to_axial(3, 5)
	var enemy: UnitState = UnitState.new(state.next_unit_id, MatchState.NATION_RIVAL, enemy_coord, tuning.soldier_max_hp)
	state.next_unit_id += 1
	state.units[enemy.id] = enemy
	state.get_tile(enemy_coord).unit_id = enemy.id

	# Advance round so player unit refreshes, then attack 3 times (10 -> 6 -> 2 -> defeated)
	var hits_needed: int = ceili(float(tuning.soldier_max_hp) / float(tuning.soldier_attack_damage))
	for hit_idx: int in range(hits_needed):
		_assert(rules.end_turn(state).ok, "End player turn for combat round")
		_assert(rules.end_turn(state).ok, "End rival turn for combat round")
		var atk_res: ActionResult = rules.execute_attack_unit(
			state,
			MatchState.NATION_PLAYER,
			step_coord,
			enemy_coord
		)
		_assert(atk_res.ok, "Attack %d succeeds: %s" % [hit_idx + 1, atk_res.reason])

	_assert(state.get_unit_at(enemy_coord) == null, "Defeated enemy unit is removed from board")
	_assert(not state.units.has(enemy.id), "Defeated enemy unit is removed from state.units")


func _check_rival_ai_turns(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var ai: RivalAI = RivalAI.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	# Run 4 full rounds of passive player vs active Rival AI
	for _i: int in range(4):
		_assert(rules.end_turn(state).ok, "Player ends turn")
		var events: Array[String] = ai.execute_turn(state, rules)
		_assert(not events.is_empty(), "Rival AI produces readable turn log")
		_assert(rules.end_turn(state).ok, "Rival ends turn")

	var rival_units: Array[UnitState] = state.get_nation_units(MatchState.NATION_RIVAL)
	_assert(not rival_units.is_empty(), "Rival AI recruited at least one soldier")
	var rival_cap: Vector2i = state.get_nation(MatchState.NATION_RIVAL).capital_coord
	var min_dist: int = 99
	for u: UnitState in rival_units:
		min_dist = mini(min_dist, HexCoord.distance(u.coord, state.landmark_coord))
	_assert(
		min_dist < HexCoord.distance(rival_cap, state.landmark_coord),
		"Rival AI advanced soldiers toward central landmark"
	)


func _check_landmark_countdown_reset_and_win(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	# Place player unit on landmark (3, 3)
	var lm: Vector2i = state.landmark_coord
	var u: UnitState = UnitState.new(state.next_unit_id, MatchState.NATION_PLAYER, lm, tuning.soldier_max_hp)
	state.next_unit_id += 1
	state.units[u.id] = u
	state.get_tile(lm).unit_id = u.id

	# Hold for 2 rounds
	for r: int in range(2):
		_assert(rules.end_turn(state).ok, "Hold round %d player end" % (r + 1))
		_assert(rules.end_turn(state).ok, "Hold round %d rival end" % (r + 1))
	_assert(state.landmark_holder_id == MatchState.NATION_PLAYER, "Player holds landmark")
	_assert(state.landmark_hold_rounds == 2, "Countdown reaches 2 rounds")

	# Step off landmark -> countdown resets to 0
	var adj: Vector2i = HexCoord.offset_to_axial(2, 3)
	_assert(rules.execute_move_unit(state, MatchState.NATION_PLAYER, lm, adj).ok, "Step off landmark")
	_assert(rules.end_turn(state).ok, "Vacate round player end")
	_assert(rules.end_turn(state).ok, "Vacate round rival end")
	_assert(state.landmark_hold_rounds == 0, "Vacating landmark resets countdown to 0")
	_assert(state.landmark_holder_id == MatchState.NATION_NONE, "Landmark holder clears on vacate")

	# Step back onto landmark and hold for landmark_hold_rounds (5)
	_assert(rules.execute_move_unit(state, MatchState.NATION_PLAYER, adj, lm).ok, "Step back onto landmark")
	for r: int in range(tuning.landmark_hold_rounds):
		_assert(rules.end_turn(state).ok, "Win round %d player end" % (r + 1))
		_assert(rules.end_turn(state).ok, "Win round %d rival end" % (r + 1))

	_assert(state.match_over, "Match ends when landmark hold reaches target rounds")
	_assert(state.winner_id == MatchState.NATION_PLAYER, "Player declared winner")
	_assert(
		not rules.execute_recruit_soldier(state, MatchState.NATION_PLAYER).ok,
		"Actions are blocked after match ends"
	)


func _assert(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)
