extends SceneTree

## Headless smoke check for The Last Valley rules & AI layer (MVP + Iteration 2).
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
		_check_terrain_and_map(map_def, tuning)
		_check_economy_food_population_and_cap(map_def, tuning)
		_check_farms_mines_and_watchtowers(map_def, tuning)
		_check_tactical_combat_and_retaliation(map_def, tuning)
		_check_rival_ai_turns(map_def, tuning)
		_check_landmark_countdown_reset_and_win(map_def, tuning)

	if _failures.is_empty():
		print("ALL SMOKE CHECKS PASSED.")
		quit(0)
	else:
		for msg: String in _failures:
			push_error("SMOKE CHECK FAILED: " + msg)
		quit(1)


func _check_terrain_and_map(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	_assert(state.tiles.size() == 49, "7x7 map has 49 tiles")
	_assert(state.has_landmark, "Map contains central landmark")

	var forest_count: int = 0
	var hills_count: int = 0
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if tile.terrain == TileState.Terrain.FOREST:
			forest_count += 1
		elif tile.terrain == TileState.Terrain.HILLS:
			hills_count += 1

	_assert(forest_count >= 4, "Map contains Forests")
	_assert(hills_count >= 4, "Map contains Hills")
	_assert(
		state.get_terrain_defense_bonus(TileState.Terrain.FOREST) == tuning.forest_defense_bonus,
		"Forest defense bonus sourced from GameTuning"
	)
	_assert(
		state.get_terrain_defense_bonus(TileState.Terrain.HILLS) == tuning.hills_defense_bonus,
		"Hills defense bonus sourced from GameTuning"
	)


func _check_economy_food_population_and_cap(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)
	var player: NationState = state.get_nation(MatchState.NATION_PLAYER)

	_assert(player.production == tuning.starting_production, "Player starts with starting_production")
	_assert(player.food == tuning.starting_food, "Player starts with starting_food")
	_assert(player.population == tuning.starting_population, "Player starts with starting_population")
	_assert(
		state.get_army_capacity(MatchState.NATION_PLAYER) == tuning.starting_population * tuning.army_cap_per_population,
		"Army capacity derived from Population"
	)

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

	var expected_prod_income: int = tuning.capital_prod_per_turn + tuning.mine_prod_per_turn
	_assert(
		player.production == (tuning.starting_production - tuning.build_mine_cost_prod + expected_prod_income),
		"Player receives exact capital + mine production income once on Round 2"
	)
	_assert(
		player.food == tuning.starting_food + tuning.capital_food_per_turn,
		"Player receives exact capital food income once on Round 2"
	)

	# Advance enough rounds to trigger Population growth (capital_food_per_turn = 2, threshold = 6 -> 3 income rounds)
	var initial_pop: int = player.population
	for _r: int in range(2):
		_assert(rules.end_turn(state).ok, "Advance player turn for pop growth")
		_assert(rules.end_turn(state).ok, "Advance rival turn for pop growth")
	_assert(player.population == initial_pop + 1, "Population grows when Food reaches food_per_pop_growth")

	# Verify army capacity blocks recruitment when full
	var cap: int = state.get_army_capacity(MatchState.NATION_PLAYER)
	player.production = 100
	var fill_coords: Array[Vector2i] = [
		HexCoord.offset_to_axial(0, 5),
		HexCoord.offset_to_axial(1, 6),
		HexCoord.offset_to_axial(2, 5),
		HexCoord.offset_to_axial(2, 4),
	]
	for i: int in range(cap):
		var u: UnitState = UnitState.new(state.next_unit_id, MatchState.NATION_PLAYER, fill_coords[i], tuning.soldier_max_hp)
		state.next_unit_id += 1
		state.units[u.id] = u
		state.get_tile(fill_coords[i]).unit_id = u.id

	var blocked_recruit: ActionResult = rules.validate_recruit_soldier(state, MatchState.NATION_PLAYER)
	_assert(not blocked_recruit.ok, "Recruitment blocked when army capacity is full")
	_assert("capacity" in blocked_recruit.reason.to_lower(), "Blocked recruit explains army capacity")


func _check_farms_mines_and_watchtowers(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	var tile_a: Vector2i = HexCoord.offset_to_axial(0, 5)
	var tile_b: Vector2i = HexCoord.offset_to_axial(1, 6)

	# Build Farm on owned tile (0, 5)
	var farm_res: ActionResult = rules.execute_build_improvement(
		state,
		MatchState.NATION_PLAYER,
		tile_a,
		TileState.Building.FARM
	)
	_assert(farm_res.ok, "Build Farm succeeds: " + farm_res.reason)
	_assert(
		state.get_food_income_per_turn(MatchState.NATION_PLAYER) == tuning.capital_food_per_turn + tuning.farm_food_per_turn,
		"Farm increases per-turn Food income"
	)

	# Advance round and build Watchtower on (1, 6)
	_assert(rules.end_turn(state).ok, "End player turn")
	_assert(rules.end_turn(state).ok, "End rival turn")

	var tower_res: ActionResult = rules.execute_build_improvement(
		state,
		MatchState.NATION_PLAYER,
		tile_b,
		TileState.Building.WATCHTOWER
	)
	_assert(tower_res.ok, "Build Watchtower succeeds: " + tower_res.reason)
	_assert(
		state.get_tile_defense_bonus(tile_b) == tuning.plains_defense_bonus + tuning.watchtower_defense_bonus,
		"Watchtower adds defense bonus to tile"
	)

	# Cannot build a second building on an already improved tile
	_assert(rules.end_turn(state).ok, "End player turn")
	_assert(rules.end_turn(state).ok, "End rival turn")
	var dup_build: ActionResult = rules.validate_build_improvement(
		state,
		MatchState.NATION_PLAYER,
		tile_a,
		TileState.Building.MINE
	)
	_assert(not dup_build.ok, "Cannot build second improvement on tile with existing Farm")


func _check_tactical_combat_and_retaliation(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	# Place player on Plains (1, 5) and rival on Hills (2, 5)
	var atk_coord: Vector2i = HexCoord.offset_to_axial(1, 5)
	var def_coord: Vector2i = HexCoord.offset_to_axial(2, 5)
	_assert(state.get_tile(def_coord).terrain == TileState.Terrain.HILLS, "(2, 5) is Hills on default map")

	var attacker: UnitState = UnitState.new(state.next_unit_id, MatchState.NATION_PLAYER, atk_coord, tuning.soldier_max_hp)
	state.next_unit_id += 1
	state.units[attacker.id] = attacker
	state.get_tile(atk_coord).unit_id = attacker.id

	var defender: UnitState = UnitState.new(state.next_unit_id, MatchState.NATION_RIVAL, def_coord, tuning.soldier_max_hp)
	state.next_unit_id += 1
	state.units[defender.id] = defender
	state.get_tile(def_coord).unit_id = defender.id

	var preview: Dictionary = rules.preview_combat(state, atk_coord, def_coord)
	_assert(preview["valid"] as bool, "Combat preview is valid")
	var expected_dmg: int = maxi(tuning.soldier_attack_damage - tuning.hills_defense_bonus, tuning.min_combat_damage)
	var expected_retal: int = maxi(tuning.soldier_retaliation_damage - tuning.plains_defense_bonus, tuning.min_combat_damage)
	_assert((preview["damage"] as int) == expected_dmg, "Hills defense reduces incoming attack damage")
	_assert((preview["retaliation"] as int) == expected_retal, "Surviving defender retaliates")

	var atk_res: ActionResult = rules.execute_attack_unit(state, MatchState.NATION_PLAYER, atk_coord, def_coord)
	_assert(atk_res.ok, "Tactical attack succeeds: " + atk_res.reason)
	_assert(defender.hp == tuning.soldier_max_hp - expected_dmg, "Executed damage matches preview")
	_assert(attacker.hp == tuning.soldier_max_hp - expected_retal, "Executed retaliation matches preview")

	# Verify no retaliation when defender is defeated
	defender.hp = 1
	_assert(rules.end_turn(state).ok, "Advance player turn")
	_assert(rules.end_turn(state).ok, "Advance rival turn")
	var atk_hp_before_kill: int = attacker.hp
	var kill_preview: Dictionary = rules.preview_combat(state, atk_coord, def_coord)
	_assert(kill_preview["defender_defeated"] as bool, "Preview predicts kill")
	_assert((kill_preview["retaliation"] as int) == 0, "Preview predicts 0 retaliation on kill")

	var kill_res: ActionResult = rules.execute_attack_unit(state, MatchState.NATION_PLAYER, atk_coord, def_coord)
	_assert(kill_res.ok, "Finishing attack succeeds")
	_assert(state.get_unit_at(def_coord) == null, "Defeated defender removed from board")
	_assert(attacker.hp == atk_hp_before_kill, "No retaliation damage taken when defender is defeated")


func _check_rival_ai_turns(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var ai: RivalAI = RivalAI.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	# Run 8 full rounds of passive player vs active Rival AI
	for _i: int in range(8):
		_assert(rules.end_turn(state).ok, "Player ends turn")
		var events: Array[String] = ai.execute_turn(state, rules)
		_assert(not events.is_empty(), "Rival AI produces readable turn log")
		_assert(
			state.get_army_count(MatchState.NATION_RIVAL) <= state.get_army_capacity(MatchState.NATION_RIVAL),
			"Rival AI respects Population-based army capacity"
		)
		_assert(rules.end_turn(state).ok, "Rival ends turn")
		if state.match_over:
			break

	var rival_units: Array[UnitState] = state.get_nation_units(MatchState.NATION_RIVAL)
	_assert(not rival_units.is_empty(), "Rival AI recruited at least one soldier")
	var rival_buildings: int = (
		state.count_nation_farms(MatchState.NATION_RIVAL)
		+ state.count_nation_mines(MatchState.NATION_RIVAL)
		+ state.count_nation_watchtowers(MatchState.NATION_RIVAL)
	)
	_assert(rival_buildings >= 1, "Rival AI develops economy with at least one improvement")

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
