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
		_check_capital_tier_progression(map_def, tuning)
		_check_tactical_combat_and_retaliation(map_def, tuning)
		_check_out_of_combat_healing(map_def, tuning)
		_check_rival_ai_turns(map_def, tuning)
		_check_rival_ai_difficulties_and_tactics(map_def, tuning)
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

	_assert(state.tiles.size() == 99, "11x9 map has 99 tiles")
	_assert(state.has_landmark, "Map contains central landmark")

	var p_cap: Vector2i = state.get_nation(MatchState.NATION_PLAYER).capital_coord
	var r_cap: Vector2i = state.get_nation(MatchState.NATION_RIVAL).capital_coord
	var p_dist: int = HexCoord.distance(p_cap, state.landmark_coord)
	var r_dist: int = HexCoord.distance(r_cap, state.landmark_coord)
	_assert(p_dist == r_dist and p_dist >= 5, "Capitals are equidistant (>= 5 hexes) from Landmark")

	var forest_count: int = 0
	var hills_count: int = 0
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if tile.terrain == TileState.Terrain.FOREST:
			forest_count += 1
		elif tile.terrain == TileState.Terrain.HILLS:
			hills_count += 1

	_assert(forest_count >= 6, "Map contains Forests")
	_assert(hills_count >= 6, "Map contains Hills")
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

	# Build a mine on owned Plains tile (0, 6) — takes build_mine_turns (2T)
	var mine_coord: Vector2i = HexCoord.offset_to_axial(0, 6)
	var mine_res: ActionResult = rules.execute_build_mine(state, MatchState.NATION_PLAYER, mine_coord)
	_assert(mine_res.ok, "Build mine on owned tile succeeds: " + mine_res.reason)
	_assert(
		player.production == tuning.starting_production - tuning.build_mine_cost_prod,
		"Build mine deducts production"
	)
	_assert(state.get_tile(mine_coord).is_under_construction(), "Newly started Mine is under construction")
	_assert(
		state.get_income_per_turn(MatchState.NATION_PLAYER) == tuning.capital_prod_per_turn,
		"Under-construction Mine does not grant Production yet"
	)

	# Multiple economic actions in the same turn are allowed when Production is available
	player.production += tuning.claim_tile_cost_prod
	var claim_coord: Vector2i = HexCoord.offset_to_axial(2, 6)
	var second_econ: ActionResult = rules.execute_claim_tile(state, MatchState.NATION_PLAYER, claim_coord)
	_assert(second_econ.ok, "Second economic action in same turn succeeds when affordable")

	# Advance to Round 2 (Mine has 1T left -> still not producing)
	_assert(rules.end_turn(state).ok, "End player turn succeeds")
	_assert(state.active_nation_id == MatchState.NATION_RIVAL, "Active nation switches to Rival")
	_assert(
		state.get_nation(MatchState.NATION_RIVAL).production == tuning.starting_production,
		"Rival does not get duplicate payout on Round 1"
	)
	_assert(rules.end_turn(state).ok, "End rival turn advances to Round 2")
	_assert(state.round_number == 2, "Round increments to 2")
	_assert(
		state.get_tile(mine_coord).construction_turns_remaining == 1,
		"Mine construction timer ticks down to 1 on Round 2"
	)
	_assert(
		player.production == (tuning.starting_production - tuning.build_mine_cost_prod + tuning.capital_prod_per_turn),
		"Round 2 pays only Capital production while Mine is still building"
	)
	_assert(
		player.food == tuning.starting_food + tuning.capital_food_per_turn,
		"Player receives exact capital food income once on Round 2"
	)

	# Advance to Round 3 (Mine finishes at start of Round 3 and pays out!)
	var prod_before_r3: int = player.production
	_assert(rules.end_turn(state).ok, "Advance player turn to Round 3")
	_assert(rules.end_turn(state).ok, "Advance rival turn to Round 3")
	_assert(state.get_tile(mine_coord).is_building_active(), "Mine comes online on Round 3")
	_assert(
		player.production == prod_before_r3 + tuning.capital_prod_per_turn + tuning.mine_prod_plains,
		"Completed Mine pays terrain-synergy production on completion turn"
	)

	# Advance 1 more round to trigger Population growth (capital_food_per_turn = 2, threshold = 6 -> 3 income rounds)
	var initial_pop: int = player.population
	_assert(rules.end_turn(state).ok, "Advance player turn for pop growth")
	_assert(rules.end_turn(state).ok, "Advance rival turn for pop growth")
	_assert(player.population == initial_pop + 1, "Population grows when Food reaches food_per_pop_growth")

	# Verify army capacity blocks recruitment when full
	var cap: int = state.get_army_capacity(MatchState.NATION_PLAYER)
	player.production = 100
	var fill_coords: Array[Vector2i] = [
		HexCoord.offset_to_axial(0, 6),
		HexCoord.offset_to_axial(1, 7),
		HexCoord.offset_to_axial(2, 6),
		HexCoord.offset_to_axial(1, 5),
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
	var player: NationState = state.get_nation(MatchState.NATION_PLAYER)
	player.production = 30

	var tile_a: Vector2i = HexCoord.offset_to_axial(0, 6) # owned Plains
	var tile_b: Vector2i = HexCoord.offset_to_axial(1, 7) # owned Plains
	var hills_coord: Vector2i = HexCoord.offset_to_axial(2, 6) # adjacent Hills

	# Claim Hills, start Farm on Plains (2T), Mine on Hills (2T), Watchtower on Plains (1T) — all in Turn 1!
	var farm_res: ActionResult = rules.execute_build_improvement(
		state,
		MatchState.NATION_PLAYER,
		tile_a,
		TileState.Building.FARM
	)
	_assert(farm_res.ok, "Build Farm succeeds: " + farm_res.reason)

	var claim_hills: ActionResult = rules.execute_claim_tile(state, MatchState.NATION_PLAYER, hills_coord)
	_assert(claim_hills.ok, "Claim adjacent Hills succeeds: " + claim_hills.reason)

	var hills_mine: ActionResult = rules.execute_build_improvement(
		state,
		MatchState.NATION_PLAYER,
		hills_coord,
		TileState.Building.MINE
	)
	_assert(hills_mine.ok, "Build Mine on Hills succeeds: " + hills_mine.reason)

	var tower_res: ActionResult = rules.execute_build_improvement(
		state,
		MatchState.NATION_PLAYER,
		tile_b,
		TileState.Building.WATCHTOWER
	)
	_assert(tower_res.ok, "Build Watchtower succeeds: " + tower_res.reason)

	# None are active on Turn 1
	_assert(
		state.get_tile_defense_bonus(tile_b) == tuning.plains_defense_bonus,
		"Under-construction Watchtower grants no defense yet"
	)

	# Advance 1 round -> Watchtower (1T) is online, Farm/Mine (2T) still building
	_assert(rules.end_turn(state).ok, "End player turn 1")
	_assert(rules.end_turn(state).ok, "End rival turn 1")
	_assert(
		state.get_tile_defense_bonus(tile_b) == tuning.plains_defense_bonus + tuning.watchtower_defense_bonus,
		"Watchtower comes online after 1 turn and adds defense bonus"
	)
	_assert(state.get_tile(tile_a).is_under_construction(), "Farm still under construction after 1 turn")

	# Advance 1 more round -> Farm & Mine (2T) come online with terrain-synergy yields
	_assert(rules.end_turn(state).ok, "End player turn 2")
	_assert(rules.end_turn(state).ok, "End rival turn 2")
	_assert(
		state.get_food_income_per_turn(MatchState.NATION_PLAYER) == tuning.capital_food_per_turn + tuning.farm_food_plains,
		"Completed Farm on Plains grants terrain-synergy Food income"
	)
	_assert(
		state.get_income_per_turn(MatchState.NATION_PLAYER) == tuning.capital_prod_per_turn + tuning.mine_prod_hills,
		"Completed Mine on Hills grants terrain-synergy Production income"
	)

	# Cannot build a second building on an already improved tile
	var dup_build: ActionResult = rules.validate_build_improvement(
		state,
		MatchState.NATION_PLAYER,
		tile_a,
		TileState.Building.MINE
	)
	_assert(not dup_build.ok, "Cannot build second improvement on tile with existing Farm")


func _check_capital_tier_progression(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)
	var player: NationState = state.get_nation(MatchState.NATION_PLAYER)

	# Tier 1: Archers & Raiders are locked
	player.production = 30
	var archer_t1: ActionResult = rules.validate_recruit_unit(state, MatchState.NATION_PLAYER, UnitState.UnitType.ARCHER)
	var raider_t1: ActionResult = rules.validate_recruit_unit(state, MatchState.NATION_PLAYER, UnitState.UnitType.RAIDER)
	_assert(not archer_t1.ok and "tier 2" in archer_t1.reason.to_lower(), "Archer locked at Capital Tier 1")
	_assert(not raider_t1.ok and "tier 2" in raider_t1.reason.to_lower(), "Raider locked at Capital Tier 1")

	# Upgrade to Tier 2 blocked by Population (starts at 2, needs 3)
	var up_low_pop: ActionResult = rules.validate_upgrade_capital(state, MatchState.NATION_PLAYER)
	_assert(not up_low_pop.ok and "population" in up_low_pop.reason.to_lower(), "Capital T2 requires Population threshold")

	# Meet Pop 3 and start Capital upgrade to Tier 2 (takes capital_upgrade_turns = 2T)
	player.population = tuning.capital_t2_req_pop
	var up_t2: ActionResult = rules.execute_upgrade_capital(state, MatchState.NATION_PLAYER)
	_assert(up_t2.ok, "Start Capital upgrade to Tier 2 succeeds: " + up_t2.reason)
	_assert(player.capital_tier == 1 and player.is_capital_upgrading(), "Capital stays T1 while upgrading")
	_assert(not rules.validate_upgrade_capital(state, MatchState.NATION_PLAYER).ok, "Duplicate Capital upgrade blocked while upgrading")

	# Advance 2 rounds -> Tier 2 (Keep) completes!
	for _r: int in range(tuning.capital_upgrade_turns):
		_assert(rules.end_turn(state).ok, "End player turn for T2 upgrade")
		_assert(rules.end_turn(state).ok, "End rival turn for T2 upgrade")
	_assert(player.capital_tier == 2 and not player.is_capital_upgrading(), "Capital reaches Tier 2 after 2 turns")
	_assert(
		state.get_capital_prod_per_turn(MatchState.NATION_PLAYER) == tuning.capital_t2_prod_per_turn,
		"Capital T2 boosts Production/turn"
	)
	_assert(
		state.get_army_capacity(MatchState.NATION_PLAYER) == player.population * tuning.army_cap_per_population + tuning.capital_t2_army_cap_bonus,
		"Capital T2 grants Army Cap bonus"
	)
	_assert(
		rules.validate_recruit_unit(state, MatchState.NATION_PLAYER, UnitState.UnitType.ARCHER).ok,
		"Archer unlocked at Capital Tier 2"
	)
	_assert(
		rules.validate_recruit_unit(state, MatchState.NATION_PLAYER, UnitState.UnitType.RAIDER).ok,
		"Raider unlocked at Capital Tier 2"
	)

	# Upgrade to Tier 3 (Citadel) and verify faster construction (-1T build time, min 1)
	player.population = tuning.capital_t3_req_pop
	player.production = 30
	var up_t3: ActionResult = rules.execute_upgrade_capital(state, MatchState.NATION_PLAYER)
	_assert(up_t3.ok, "Start Capital upgrade to Tier 3 succeeds: " + up_t3.reason)
	for _r: int in range(tuning.capital_upgrade_turns):
		_assert(rules.end_turn(state).ok, "End player turn for T3 upgrade")
		_assert(rules.end_turn(state).ok, "End rival turn for T3 upgrade")
	_assert(player.capital_tier == 3, "Capital reaches Tier 3 after 2 turns")
	_assert(
		state.get_effective_build_turns(MatchState.NATION_PLAYER, TileState.Building.MINE) == maxi(tuning.build_mine_turns - tuning.capital_t3_build_time_reduction_turns, 1),
		"Capital T3 Citadel reduces Mine build time by 1 turn"
	)


func _check_tactical_combat_and_retaliation(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	# Place player on Plains (1, 6) and rival on Hills (2, 6)
	var atk_coord: Vector2i = HexCoord.offset_to_axial(1, 6)
	var def_coord: Vector2i = HexCoord.offset_to_axial(2, 6)
	_assert(state.get_tile(def_coord).terrain == TileState.Terrain.HILLS, "(2, 6) is Hills on default map")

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


func _check_out_of_combat_healing(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	var p_coord: Vector2i = HexCoord.offset_to_axial(1, 6)
	var r_coord: Vector2i = HexCoord.offset_to_axial(2, 6)

	var p_unit: UnitState = UnitState.new(state.next_unit_id, MatchState.NATION_PLAYER, p_coord, tuning.soldier_max_hp)
	state.next_unit_id += 1
	state.units[p_unit.id] = p_unit
	state.get_tile(p_coord).unit_id = p_unit.id

	var r_unit: UnitState = UnitState.new(state.next_unit_id, MatchState.NATION_RIVAL, r_coord, tuning.soldier_max_hp)
	state.next_unit_id += 1
	state.units[r_unit.id] = r_unit
	state.get_tile(r_coord).unit_id = r_unit.id

	# Round 1: Player attacks Rival -> both units are in combat
	_assert(rules.execute_attack_unit(state, MatchState.NATION_PLAYER, p_coord, r_coord).ok, "Attack marks both units in combat")
	var p_hp_after_atk: int = p_unit.hp
	var r_hp_after_atk: int = r_unit.hp
	_assert(p_unit.was_in_combat and r_unit.was_in_combat, "Both attacker and defender flagged as in combat")

	# End Round 1 -> neither should heal at start of Round 2 because both were in combat
	_assert(rules.end_turn(state).ok, "End player turn 1")
	_assert(rules.end_turn(state).ok, "End rival turn 1")
	_assert(p_unit.hp == p_hp_after_atk, "Attacker does not heal after combat turn")
	_assert(not p_unit.was_in_combat, "Player combat flag resets on new turn")

	# Round 2: Neither unit attacks -> at start of Rival Turn 2, Rival was in combat on Player Turn 1 so does NOT heal yet.
	# Wait: Rival's Round 1 turn had grant_income=false (no heal) and reset was_in_combat=false.
	# So during Round 2: Player does nothing -> Rival Turn 2 begins (Rival was out of combat since R1 -> heals +1!).
	# Rival does nothing -> Player Turn 3 begins (Player was out of combat all of R2 -> heals +1!).
	_assert(rules.end_turn(state).ok, "End player turn 2 (out of combat)")
	_assert(r_unit.hp == mini(r_hp_after_atk + tuning.unit_out_of_combat_heal_hp, r_unit.max_hp), "Out-of-combat Rival unit heals +1 HP")
	_assert(rules.end_turn(state).ok, "End rival turn 2 (out of combat)")
	_assert(p_unit.hp == mini(p_hp_after_atk + tuning.unit_out_of_combat_heal_hp, p_unit.max_hp), "Out-of-combat Player unit heals +1 HP")


func _check_rival_ai_turns(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var ai: RivalAI = RivalAI.new()
	var state: MatchState = rules.create_match(map_def, tuning)

	# Run 12 full rounds of passive player vs active Rival AI on the expanded 11x9 map
	for _i: int in range(12):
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

	var rival_nation: NationState = state.get_nation(MatchState.NATION_RIVAL)
	_assert(rival_nation.capital_tier >= 2, "Rival AI upgrades its Capital to at least Tier 2")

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


func _check_rival_ai_difficulties_and_tactics(map_def: MapDefinition, tuning: GameTuning) -> void:
	var rules: MatchRules = MatchRules.new()
	var ai: RivalAI = RivalAI.new()

	# 1. Verify resource parity on Normal & Difficult, and tunable Hell bonus in sim/
	var s_norm: MatchState = rules.create_match(map_def, tuning, MatchState.AIDifficulty.NORMAL)
	var s_diff: MatchState = rules.create_match(map_def, tuning, MatchState.AIDifficulty.DIFFICULT)
	var s_hell: MatchState = rules.create_match(map_def, tuning, MatchState.AIDifficulty.HELL)
	_assert(
		s_norm.get_nation(MatchState.NATION_RIVAL).production == tuning.starting_production,
		"Normal Rival starts with equal starting_production"
	)
	_assert(
		s_diff.get_nation(MatchState.NATION_RIVAL).production == tuning.starting_production,
		"Difficult Rival starts with equal starting_production"
	)
	_assert(
		s_hell.get_nation(MatchState.NATION_RIVAL).production == tuning.starting_production + tuning.hell_rival_starting_prod_bonus,
		"Hell Rival starts with GameTuning Hell starting Production bonus"
	)
	_assert(
		s_hell.get_income_per_turn(MatchState.NATION_RIVAL) == tuning.capital_prod_per_turn + tuning.hell_rival_prod_per_turn_bonus,
		"Hell Rival income includes GameTuning Hell per-turn Production bonus"
	)

	# 2. Verify Difficult AI executes Archer-first focus-fire so melee finishes without retaliation
	var tactic_state: MatchState = rules.create_match(map_def, tuning, MatchState.AIDifficulty.DIFFICULT)
	tactic_state.active_nation_id = MatchState.NATION_RIVAL
	var target_coord: Vector2i = tactic_state.landmark_coord
	var melee_coord: Vector2i = HexCoord.offset_to_axial(6, 4) # adjacent to (5,4)
	var archer_coord: Vector2i = HexCoord.offset_to_axial(7, 4) # distance 2 from (5,4)

	# Player Soldier with 6 HP on Landmark: Archer deals 4 (leaves 2 HP), Rival Soldier finishes for 4 -> 0 retaliation!
	var p_unit: UnitState = UnitState.new(tactic_state.next_unit_id, MatchState.NATION_PLAYER, target_coord, tuning.soldier_max_hp, UnitState.UnitType.SOLDIER)
	p_unit.hp = 6
	tactic_state.next_unit_id += 1
	tactic_state.units[p_unit.id] = p_unit
	tactic_state.get_tile(target_coord).unit_id = p_unit.id

	var r_soldier: UnitState = UnitState.new(tactic_state.next_unit_id, MatchState.NATION_RIVAL, melee_coord, tuning.soldier_max_hp, UnitState.UnitType.SOLDIER)
	tactic_state.next_unit_id += 1
	tactic_state.units[r_soldier.id] = r_soldier
	tactic_state.get_tile(melee_coord).unit_id = r_soldier.id

	var r_archer: UnitState = UnitState.new(tactic_state.next_unit_id, MatchState.NATION_RIVAL, archer_coord, tuning.archer_max_hp, UnitState.UnitType.ARCHER)
	tactic_state.next_unit_id += 1
	tactic_state.units[r_archer.id] = r_archer
	tactic_state.get_tile(archer_coord).unit_id = r_archer.id

	ai.execute_turn(tactic_state, rules)
	_assert(tactic_state.get_unit_at(target_coord) == null, "Difficult AI focus-fires and eliminates Player unit on Landmark")
	_assert(r_soldier.hp == tuning.soldier_max_hp, "Difficult AI shoots with Archer first so Soldier finishes kill with 0 retaliation")

	# 3. Run 12 rounds for Difficult and Hell to confirm legality, expansion, and Landmark pressure
	for diff: MatchState.AIDifficulty in [MatchState.AIDifficulty.DIFFICULT, MatchState.AIDifficulty.HELL]:
		var st: MatchState = rules.create_match(map_def, tuning, diff)
		for _r: int in range(12):
			_assert(rules.end_turn(st).ok, "%s: Player ends turn" % MatchState.get_difficulty_name(diff))
			var evs: Array[String] = ai.execute_turn(st, rules)
			_assert(not evs.is_empty(), "%s: Rival AI produces turn log" % MatchState.get_difficulty_name(diff))
			_assert(
				st.get_army_count(MatchState.NATION_RIVAL) <= st.get_army_capacity(MatchState.NATION_RIVAL),
				"%s: Rival AI respects army capacity" % MatchState.get_difficulty_name(diff)
			)
			_assert(rules.end_turn(st).ok, "%s: Rival ends turn" % MatchState.get_difficulty_name(diff))
			if st.match_over:
				break
		var r_nat: NationState = st.get_nation(MatchState.NATION_RIVAL)
		_assert(r_nat.capital_tier >= 2, "%s: Rival AI upgrades Capital to Tier 2+" % MatchState.get_difficulty_name(diff))
		var r_units: Array[UnitState] = st.get_nation_units(MatchState.NATION_RIVAL)
		_assert(
			r_units.size() >= 2 or (st.match_over and st.winner_id == MatchState.NATION_RIVAL),
			"%s: Rival AI fields >= 2 units or wins within 12 rounds (got %d units, round=%d, over=%s, prod=%d)" % [
				MatchState.get_difficulty_name(diff),
				r_units.size(),
				st.round_number,
				str(st.match_over),
				r_nat.production,
			]
		)
		var best_dist: int = 99
		for u: UnitState in r_units:
			best_dist = mini(best_dist, HexCoord.distance(u.coord, st.landmark_coord))
		_assert(best_dist <= 2, "%s: Rival AI pushes units into Landmark contest range (<=2)" % MatchState.get_difficulty_name(diff))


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
	var adj: Vector2i = HexCoord.offset_to_axial(4, 4)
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
