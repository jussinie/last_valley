class_name RivalAI
extends RefCounted

## Rival AI nation controller supporting three difficulty tiers:
## - NORMAL: Approachable baseline heuristics (equal resources).
## - DIFFICULT: BFS pathfinding, Archer-first focus-fire, role-based positioning,
##   and terrain-synergy economic planning (equal resources).
## - HELL: Full tactical intelligence with incoming-threat estimation, low-HP
##   retreat, aggressive Landmark denial, Tier 3 scaling, and GameTuning
##   economic pressure applied in sim/.
##
## All actions are validated and executed exclusively through MatchRules.


func execute_turn(state: MatchState, rules: MatchRules) -> Array[String]:
	var log_entries: Array[String] = []
	var touched_coords: Array[Vector2i] = []

	if state.match_over or state.active_nation_id != MatchState.NATION_RIVAL:
		return log_entries

	match state.ai_difficulty:
		MatchState.AIDifficulty.NORMAL:
			_execute_normal_turn(state, rules, log_entries, touched_coords)
		MatchState.AIDifficulty.DIFFICULT:
			_execute_tactical_turn(state, rules, false, log_entries, touched_coords)
		MatchState.AIDifficulty.HELL:
			_execute_tactical_turn(state, rules, true, log_entries, touched_coords)

	if log_entries.is_empty():
		log_entries.append("Rival held position (saving Production).")

	state.last_rival_events = log_entries
	state.last_rival_coords = touched_coords
	return log_entries


# ---------------------------------------------------------------------------
# NORMAL DIFFICULTY (Baseline)
# ---------------------------------------------------------------------------

func _execute_normal_turn(
	state: MatchState,
	rules: MatchRules,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	_spend_normal_economic_actions(state, rules, log_entries, touched_coords)

	var unit_ids: Array[int] = _sorted_unit_ids_toward_landmark(state, MatchState.NATION_RIVAL)
	for unit_id: int in unit_ids:
		var unit: UnitState = state.get_unit(unit_id)
		if unit == null or unit.has_acted:
			continue
		_act_with_unit_normal(state, rules, unit, log_entries, touched_coords)

	_spend_normal_economic_actions(state, rules, log_entries, touched_coords)


func _spend_normal_economic_actions(
	state: MatchState,
	rules: MatchRules,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival == null:
		return
	var guard: int = 0
	while guard < 6:
		guard += 1
		if not _try_normal_economic_action(state, rules, log_entries, touched_coords):
			break


func _try_normal_economic_action(
	state: MatchState,
	rules: MatchRules,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> bool:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival == null:
		return false

	var rival_army: int = state.get_army_count(MatchState.NATION_RIVAL)
	var army_cap: int = state.get_army_capacity(MatchState.NATION_RIVAL)
	var player_army: int = state.get_army_count(MatchState.NATION_PLAYER)
	var farm_count: int = state.count_nation_farms(MatchState.NATION_RIVAL, true)
	var mine_count: int = state.count_nation_mines(MatchState.NATION_RIVAL, true)
	var tower_count: int = state.count_nation_watchtowers(MatchState.NATION_RIVAL, true)
	var empty_owned_tiles: int = _count_empty_buildable_tiles(state, MatchState.NATION_RIVAL)
	var player_on_landmark: bool = state.get_landmark_occupant_id() == MatchState.NATION_PLAYER

	var best_action: Dictionary = {}
	var best_score: int = 0

	if rules.validate_upgrade_capital(state, MatchState.NATION_RIVAL).ok:
		var up_score: int = 96 if rival.capital_tier == 1 else 90
		if player_on_landmark and state.landmark_hold_rounds >= 3 and rival_army == 0:
			up_score -= 40
		if up_score > best_score:
			best_score = up_score
			best_action = {"kind": "upgrade_capital", "coord": rival.capital_coord}
	elif (
		rival.capital_tier < state.tuning.capital_max_tier
		and not rival.is_capital_upgrading()
		and rival_army >= 1
		and not (player_on_landmark and state.landmark_hold_rounds >= 3)
	):
		var next_tier: int = rival.capital_tier + 1
		var req_pop: int = rules.get_capital_upgrade_req_pop(state, next_tier)
		var up_cost: int = rules.get_capital_upgrade_cost(state, next_tier)
		if rival.population >= req_pop and rival.production < up_cost:
			return false

	var soldier_count: int = state.count_nation_units_of_type(MatchState.NATION_RIVAL, UnitState.UnitType.SOLDIER)
	var archer_count: int = state.count_nation_units_of_type(MatchState.NATION_RIVAL, UnitState.UnitType.ARCHER)
	var raider_count: int = state.count_nation_units_of_type(MatchState.NATION_RIVAL, UnitState.UnitType.RAIDER)

	var recruit_types: Array[UnitState.UnitType] = [
		UnitState.UnitType.SOLDIER,
		UnitState.UnitType.ARCHER,
		UnitState.UnitType.RAIDER,
	]
	for u_type: UnitState.UnitType in recruit_types:
		if not rules.validate_recruit_unit(state, MatchState.NATION_RIVAL, u_type).ok:
			continue
		var score: int = 56
		if rival_army == 0:
			score += 45
		if rival_army < player_army:
			score += 25
		if player_on_landmark:
			score += 20

		match u_type:
			UnitState.UnitType.SOLDIER:
				if soldier_count == 0:
					score += 18
				elif soldier_count >= 2:
					score -= 10
			UnitState.UnitType.ARCHER:
				if soldier_count >= 1 and archer_count == 0:
					score += 20
				elif archer_count < soldier_count:
					score += 8
				elif rival_army == 0:
					score -= 12
			UnitState.UnitType.RAIDER:
				if raider_count == 0 and rival_army >= 1:
					score += 14
				elif player_on_landmark and raider_count == 0:
					score += 12
				elif raider_count >= 2:
					score -= 12

		if score > best_score:
			best_score = score
			best_action = {"kind": "recruit", "unit_type": u_type, "coord": rival.capital_coord}

	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if tile.owner_id != MatchState.NATION_RIVAL:
			continue

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.FARM).ok:
			var f_yield: int = state.get_farm_yield_for_terrain(tile.terrain)
			var f_score: int = 12 + f_yield * 14
			if rival_army >= army_cap:
				f_score += 48
			elif rival.capital_tier == 1 and rival.population < state.tuning.capital_t2_req_pop and farm_count == 0:
				f_score += 36
			elif rival_army >= army_cap - 1 and farm_count == 0:
				f_score += 24
			if farm_count < 2:
				f_score += 8
			if _is_better_action(f_score, coord, best_score, best_action):
				best_score = f_score
				best_action = {"kind": "build", "building": TileState.Building.FARM, "coord": coord}

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.MINE).ok:
			var m_yield: int = state.get_mine_yield_for_terrain(tile.terrain)
			var m_score: int = 14 + m_yield * 15
			if mine_count == 0:
				m_score += 22
			elif mine_count == 1:
				m_score += 10
			if state.get_income_per_turn(MatchState.NATION_RIVAL) < 8:
				m_score += 8
			if _is_better_action(m_score, coord, best_score, best_action):
				best_score = m_score
				best_action = {"kind": "build", "building": TileState.Building.MINE, "coord": coord}

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.WATCHTOWER).ok:
			var dist_lm: int = HexCoord.distance(coord, state.landmark_coord)
			var near_enemy: bool = _is_adjacent_to_enemy(state, coord, MatchState.NATION_PLAYER)
			if dist_lm <= 2 or near_enemy:
				var w_score: int = 24
				if dist_lm <= 2:
					w_score += 22
				w_score += state.get_terrain_defense_bonus(tile.terrain) * 6
				if near_enemy:
					w_score += 16
				if tower_count >= 2:
					w_score -= 25
				if _is_better_action(w_score, coord, best_score, best_action):
					best_score = w_score
					best_action = {"kind": "build", "building": TileState.Building.WATCHTOWER, "coord": coord}

	for coord: Vector2i in state.tile_coords:
		if not rules.validate_claim_tile(state, MatchState.NATION_RIVAL, coord).ok:
			continue
		var tile: TileState = state.tiles[coord] as TileState
		var dist_lm: int = HexCoord.distance(coord, state.landmark_coord)
		var c_score: int = 20 + maxi(6 - dist_lm, 0) * 4
		if empty_owned_tiles == 0:
			c_score += 35
		if tile.terrain == TileState.Terrain.HILLS:
			c_score += 22 if mine_count == 0 else 12
		elif tile.terrain == TileState.Terrain.PLAINS and farm_count == 0:
			c_score += 12
		elif tile.terrain == TileState.Terrain.FOREST:
			c_score += 5
		if _is_better_action(c_score, coord, best_score, best_action):
			best_score = c_score
			best_action = {"kind": "claim", "coord": coord}

	return _execute_economic_action(state, rules, best_action, log_entries, touched_coords)


func _act_with_unit_normal(
	state: MatchState,
	rules: MatchRules,
	unit: UnitState,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	var attack_targets: Array[Vector2i] = rules.get_legal_attacks(state, unit.coord)
	if not attack_targets.is_empty():
		var best_attack: Dictionary = _pick_best_attack_normal(state, rules, unit, attack_targets)
		if best_attack.get("should_attack", false) as bool:
			_execute_logged_attack(state, rules, unit.coord, best_attack["coord"] as Vector2i, log_entries, touched_coords)
			return

	if state.has_landmark and unit.coord == state.landmark_coord:
		return

	var legal_moves: Array[Vector2i] = rules.get_legal_moves(state, unit.coord)
	if legal_moves.is_empty():
		return

	var goal_coord: Vector2i = _pick_movement_goal(state, unit)
	var current_dist: int = HexCoord.distance(unit.coord, goal_coord)
	var rival_nation: NationState = state.get_nation(MatchState.NATION_RIVAL)
	var on_capital: bool = rival_nation != null and unit.coord == rival_nation.capital_coord
	var wants_to_free_capital: bool = (
		on_capital
		and state.get_army_count(MatchState.NATION_RIVAL) < state.get_army_capacity(MatchState.NATION_RIVAL)
	)

	var best_move: Vector2i = Vector2i.ZERO
	var has_move: bool = false
	var best_move_score: int = -9999

	for candidate: Vector2i in legal_moves:
		var cand_dist: int = HexCoord.distance(candidate, goal_coord)
		var score: int = (current_dist - cand_dist) * 20
		score += state.get_tile_defense_bonus(candidate) * 6

		if unit.unit_type == UnitState.UnitType.ARCHER:
			var dist_to_lm: int = HexCoord.distance(candidate, state.landmark_coord)
			if dist_to_lm == 2:
				score += 18
			if _is_adjacent_to_enemy(state, candidate, MatchState.NATION_PLAYER):
				score -= 22
		elif state.has_landmark and candidate == state.landmark_coord:
			score += 100

		if wants_to_free_capital:
			score += 15

		if not has_move or score > best_move_score or (score == best_move_score and _coord_less(candidate, best_move)):
			has_move = true
			best_move = candidate
			best_move_score = score

	if has_move and (best_move_score > 0 or wants_to_free_capital):
		_execute_logged_move(state, rules, unit, best_move, log_entries, touched_coords)


func _pick_best_attack_normal(
	state: MatchState,
	rules: MatchRules,
	unit: UnitState,
	targets: Array[Vector2i]
) -> Dictionary:
	var best_coord: Vector2i = targets[0]
	var best_score: int = -9999

	for coord: Vector2i in targets:
		var preview: Dictionary = rules.preview_combat(state, unit.coord, coord)
		if not (preview.get("valid", false) as bool):
			continue
		var dmg: int = preview["damage"] as int
		var retal: int = preview["retaliation"] as int
		var kills: bool = preview["defender_defeated"] as bool
		var dies: bool = preview["attacker_defeated"] as bool
		var target_on_lm: bool = state.has_landmark and coord == state.landmark_coord

		var score: int = dmg * 10 - retal * 6
		if kills:
			score += 50
			if target_on_lm:
				score += 35
		elif target_on_lm:
			score += 18
		if dies and not (kills and target_on_lm):
			score -= 45

		if score > best_score or (score == best_score and _coord_less(coord, best_coord)):
			best_score = score
			best_coord = coord

	var holding_lm: bool = state.has_landmark and unit.coord == state.landmark_coord
	var should_attack: bool = best_score > 0 or (holding_lm and best_score >= -5)
	return {
		"should_attack": should_attack,
		"coord": best_coord,
		"score": best_score,
	}


# ---------------------------------------------------------------------------
# DIFFICULT & HELL DIFFICULTY (Coordinated Tactics, BFS Pathing & Smart Economy)
# ---------------------------------------------------------------------------

func _execute_tactical_turn(
	state: MatchState,
	rules: MatchRules,
	is_hell: bool,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	# 1. Pre-movement economy (Capital upgrades, high-synergy builds, recruiting if Capital is free).
	_spend_tactical_economic_actions(state, rules, is_hell, log_entries, touched_coords)

	# 2. Coordinated ranged attacks FIRST (Archers soften targets with 0 retaliation
	#    so melee units can finish kills cleanly without taking retaliation).
	var archer_ids: Array[int] = _sorted_unit_ids_of_type(state, MatchState.NATION_RIVAL, UnitState.UnitType.ARCHER)
	for unit_id: int in archer_ids:
		var archer: UnitState = state.get_unit(unit_id)
		if archer == null or archer.has_acted:
			continue
		var targets: Array[Vector2i] = rules.get_legal_attacks(state, archer.coord)
		if targets.is_empty():
			continue
		var best_atk: Dictionary = _pick_best_attack_tactical(state, rules, archer, targets, is_hell)
		if best_atk.get("should_attack", false) as bool:
			_execute_logged_attack(state, rules, archer.coord, best_atk["coord"] as Vector2i, log_entries, touched_coords)

	# 3. Coordinated melee attacks (Soldiers & Raiders), prioritizing kills and clearing the Landmark.
	#    Iterate greedily by best attack score across all ready melee units so finishers strike first.
	var attack_guard: int = 0
	while attack_guard < 16:
		attack_guard += 1
		var best_attacker: UnitState = null
		var best_target: Vector2i = Vector2i.ZERO
		var best_score: int = -9999

		for unit: UnitState in state.get_nation_units(MatchState.NATION_RIVAL):
			if unit.has_acted or unit.unit_type == UnitState.UnitType.ARCHER:
				continue
			var targets: Array[Vector2i] = rules.get_legal_attacks(state, unit.coord)
			if targets.is_empty():
				continue
			var pick: Dictionary = _pick_best_attack_tactical(state, rules, unit, targets, is_hell)
			if not (pick.get("should_attack", false) as bool):
				continue
			var sc: int = pick["score"] as int
			var tgt: Vector2i = pick["coord"] as Vector2i
			if best_attacker == null or sc > best_score or (sc == best_score and unit.id < best_attacker.id):
				best_attacker = unit
				best_target = tgt
				best_score = sc

		if best_attacker == null:
			break
		_execute_logged_attack(state, rules, best_attacker.coord, best_target, log_entries, touched_coords)

	# 4. Immediate Landmark capture if the Landmark is now open and any ready unit can step onto it.
	if state.has_landmark and state.get_unit_at(state.landmark_coord) == null:
		var best_capturer: UnitState = _pick_best_landmark_capturer(state, rules, is_hell)
		if best_capturer != null:
			_execute_logged_move(state, rules, best_capturer, state.landmark_coord, log_entries, touched_coords)

	# 5. Tactical movement with BFS pathfinding (closest to landmark first so bottlenecks clear).
	var move_ids: Array[int] = _sorted_unit_ids_toward_landmark(state, MatchState.NATION_RIVAL)
	for unit_id: int in move_ids:
		var unit: UnitState = state.get_unit(unit_id)
		if unit == null or unit.has_acted:
			continue
		_move_unit_tactical(state, rules, unit, is_hell, log_entries, touched_coords)

	# 6. Post-movement economy (e.g., recruiting now that a unit stepped off the Capital).
	_spend_tactical_economic_actions(state, rules, is_hell, log_entries, touched_coords)


func _spend_tactical_economic_actions(
	state: MatchState,
	rules: MatchRules,
	is_hell: bool,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival == null:
		return
	var guard: int = 0
	while guard < 8:
		guard += 1
		if not _try_tactical_economic_action(state, rules, is_hell, log_entries, touched_coords):
			break


func _try_tactical_economic_action(
	state: MatchState,
	rules: MatchRules,
	is_hell: bool,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> bool:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival == null:
		return false

	var rival_army: int = state.get_army_count(MatchState.NATION_RIVAL)
	var army_cap: int = state.get_army_capacity(MatchState.NATION_RIVAL)
	var player_army: int = state.get_army_count(MatchState.NATION_PLAYER)
	var farm_count: int = state.count_nation_farms(MatchState.NATION_RIVAL, true)
	var mine_count: int = state.count_nation_mines(MatchState.NATION_RIVAL, true)
	var tower_count: int = state.count_nation_watchtowers(MatchState.NATION_RIVAL, true)
	var player_on_landmark: bool = state.get_landmark_occupant_id() == MatchState.NATION_PLAYER
	var landmark_emergency: bool = player_on_landmark and state.landmark_hold_rounds >= 2
	var capital_threatened: bool = _has_enemy_near_coord(state, rival.capital_coord, MatchState.NATION_PLAYER, 3)

	var best_action: Dictionary = {}
	var best_score: int = 0

	# Candidate 0: Capital Tier upgrade (Keep unlocks Archers & Raiders; Citadel gives +7P & -1T builds)
	if rules.validate_upgrade_capital(state, MatchState.NATION_RIVAL).ok:
		var up_score: int = 112 if rival.capital_tier == 1 else (105 if is_hell else 92)
		if landmark_emergency and rival_army <= player_army:
			up_score -= 55
		if capital_threatened and rival_army == 0:
			up_score -= 70
		if up_score > best_score:
			best_score = up_score
			best_action = {"kind": "upgrade_capital", "coord": rival.capital_coord}
	elif (
		rival.capital_tier < state.tuning.capital_max_tier
		and not rival.is_capital_upgrading()
		and not landmark_emergency
		and not capital_threatened
		and rival_army >= maxi(1 if rival.capital_tier == 1 else 2, player_army)
	):
		# Save Production for Capital upgrade only when safely matching player army and close to affording it.
		var next_tier: int = rival.capital_tier + 1
		var req_pop: int = rules.get_capital_upgrade_req_pop(state, next_tier)
		var up_cost: int = rules.get_capital_upgrade_cost(state, next_tier)
		var income: int = maxi(state.get_income_per_turn(MatchState.NATION_RIVAL), 1)
		if rival.population >= req_pop and rival.production < up_cost and (rival.capital_tier == 1 or (up_cost - rival.production) <= income * 2):
			return false

	# Candidate A: Combined-arms Recruitment
	var soldier_count: int = state.count_nation_units_of_type(MatchState.NATION_RIVAL, UnitState.UnitType.SOLDIER)
	var archer_count: int = state.count_nation_units_of_type(MatchState.NATION_RIVAL, UnitState.UnitType.ARCHER)
	var raider_count: int = state.count_nation_units_of_type(MatchState.NATION_RIVAL, UnitState.UnitType.RAIDER)

	var recruit_types: Array[UnitState.UnitType] = [
		UnitState.UnitType.SOLDIER,
		UnitState.UnitType.ARCHER,
		UnitState.UnitType.RAIDER,
	]
	for u_type: UnitState.UnitType in recruit_types:
		if not rules.validate_recruit_unit(state, MatchState.NATION_RIVAL, u_type).ok:
			continue
		var score: int = 68 if is_hell else 62
		if rival_army == 0:
			score += 55
		if rival_army < player_army:
			score += 34
		elif is_hell and rival_army <= player_army:
			score += 20
		if landmark_emergency:
			score += 35
		elif player_on_landmark:
			score += 18
		if capital_threatened:
			score += 25

		match u_type:
			UnitState.UnitType.SOLDIER:
				if soldier_count == 0:
					score += 24
				elif soldier_count == 1 and archer_count >= 1:
					score += 12
				elif soldier_count >= 3:
					score -= 14
			UnitState.UnitType.ARCHER:
				# Archers shine once a frontline exists (zero-retaliation softening).
				if soldier_count >= 1 and archer_count == 0:
					score += 30
				elif archer_count < soldier_count and archer_count < 2:
					score += 18
				elif rival_army == 0:
					score -= 18
				elif archer_count >= 2:
					score -= 12
			UnitState.UnitType.RAIDER:
				# Raiders excel at 2-hex Landmark dashes and flanking player Archers.
				var player_archers: int = state.count_nation_units_of_type(MatchState.NATION_PLAYER, UnitState.UnitType.ARCHER)
				if raider_count == 0 and rival_army >= 1:
					score += 22
				if player_archers > 0 and raider_count < 2:
					score += 14
				if player_on_landmark and raider_count == 0:
					score += 16
				if raider_count >= 2:
					score -= 16

		if score > best_score:
			best_score = score
			best_action = {"kind": "recruit", "unit_type": u_type, "coord": rival.capital_coord}

	# Check whether high-synergy tiles are already owned vs claimable so we don't waste builds on +1 tiles.
	var has_empty_hills: bool = _has_empty_owned_terrain(state, MatchState.NATION_RIVAL, TileState.Terrain.HILLS)
	var has_claimable_hills: bool = _has_claimable_terrain(state, rules, MatchState.NATION_RIVAL, TileState.Terrain.HILLS)
	var has_empty_plains: bool = _has_empty_owned_terrain(state, MatchState.NATION_RIVAL, TileState.Terrain.PLAINS)

	# Candidate B: High-synergy Buildings
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if tile.owner_id != MatchState.NATION_RIVAL:
			continue

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.FARM).ok:
			var f_yield: int = state.get_farm_yield_for_terrain(tile.terrain)
			if f_yield <= 1 and has_empty_plains:
				continue
			var f_score: int = 10 + f_yield * 18
			if rival_army >= army_cap:
				f_score += 52
			elif rival.capital_tier == 1 and rival.population < state.tuning.capital_t2_req_pop and farm_count == 0:
				f_score += 48
			elif rival.capital_tier == 2 and rival.population < state.tuning.capital_t3_req_pop and farm_count < 2 and is_hell:
				f_score += 30
			elif rival_army >= army_cap - 1 and farm_count == 0:
				f_score += 26
			if farm_count >= 2 and rival_army < army_cap:
				f_score -= 18
			if _is_better_action(f_score, coord, best_score, best_action):
				best_score = f_score
				best_action = {"kind": "build", "building": TileState.Building.FARM, "coord": coord}

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.MINE).ok:
			var m_yield: int = state.get_mine_yield_for_terrain(tile.terrain)
			# Avoid building low-yield +1P Mines when a +3P Hills tile is owned or claimable.
			if m_yield <= 1 and (has_empty_hills or (has_claimable_hills and mine_count == 0)):
				continue
			var m_score: int = 12 + m_yield * 20
			if mine_count == 0:
				m_score += 32
			elif mine_count == 1:
				m_score += 16
			if state.get_income_per_turn(MatchState.NATION_RIVAL) < (11 if is_hell else 9):
				m_score += 12
			if _is_better_action(m_score, coord, best_score, best_action):
				best_score = m_score
				best_action = {"kind": "build", "building": TileState.Building.MINE, "coord": coord}

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.WATCHTOWER).ok:
			var dist_lm: int = HexCoord.distance(coord, state.landmark_coord)
			var near_enemy: bool = _is_adjacent_to_enemy(state, coord, MatchState.NATION_PLAYER)
			if (dist_lm <= 3 or near_enemy) and (mine_count >= 1 or farm_count >= 1) and tower_count < 2:
				var w_score: int = 26
				if dist_lm <= 2:
					w_score += 24
				w_score += state.get_terrain_defense_bonus(tile.terrain) * 8
				if near_enemy:
					w_score += 18
				if _is_better_action(w_score, coord, best_score, best_action):
					best_score = w_score
					best_action = {"kind": "build", "building": TileState.Building.WATCHTOWER, "coord": coord}

	# Candidate C: Strategic Tile Claims (prioritize Hills for +3P Mines & forward expansion toward Landmark)
	var empty_owned_tiles: int = _count_empty_buildable_tiles(state, MatchState.NATION_RIVAL)
	for coord: Vector2i in state.tile_coords:
		if not rules.validate_claim_tile(state, MatchState.NATION_RIVAL, coord).ok:
			continue
		var tile: TileState = state.tiles[coord] as TileState
		var dist_lm: int = HexCoord.distance(coord, state.landmark_coord)
		var c_score: int = 18 + maxi(7 - dist_lm, 0) * 5
		if empty_owned_tiles == 0:
			c_score += 38
		if tile.terrain == TileState.Terrain.HILLS:
			if not has_empty_hills and mine_count < 2:
				c_score += 46
			else:
				c_score += 18
		elif tile.terrain == TileState.Terrain.PLAINS and not has_empty_plains and farm_count < 2:
			c_score += 32
		elif tile.terrain == TileState.Terrain.FOREST and dist_lm <= 3:
			c_score += 12
		if _is_better_action(c_score, coord, best_score, best_action):
			best_score = c_score
			best_action = {"kind": "claim", "coord": coord}

	return _execute_economic_action(state, rules, best_action, log_entries, touched_coords)


func _pick_best_attack_tactical(
	state: MatchState,
	rules: MatchRules,
	unit: UnitState,
	targets: Array[Vector2i],
	is_hell: bool
) -> Dictionary:
	var best_coord: Vector2i = targets[0]
	var best_score: int = -9999

	var lm_urgent: bool = (
		state.get_landmark_occupant_id() == MatchState.NATION_PLAYER
		and state.landmark_hold_rounds >= maxi(state.tuning.landmark_hold_rounds - 2, 1)
	)

	for coord: Vector2i in targets:
		var preview: Dictionary = rules.preview_combat(state, unit.coord, coord)
		if not (preview.get("valid", false) as bool):
			continue
		var target_unit: UnitState = state.get_unit_at(coord)
		if target_unit == null:
			continue

		var dmg: int = preview["damage"] as int
		var retal: int = preview["retaliation"] as int
		var kills: bool = preview["defender_defeated"] as bool
		var dies: bool = preview["attacker_defeated"] as bool
		var is_ranged: bool = preview["is_ranged"] as bool
		var target_on_lm: bool = state.has_landmark and coord == state.landmark_coord

		var score: int = dmg * 12 - retal * 8
		if is_ranged:
			score += 14 # Free poke with zero retaliation.

		if kills:
			score += 75
			if target_on_lm:
				score += 65 if lm_urgent else 45
			# Prioritize eliminating high-threat Archers & Raiders.
			if target_unit.unit_type == UnitState.UnitType.ARCHER:
				score += 22
			elif target_unit.unit_type == UnitState.UnitType.RAIDER:
				score += 14
		else:
			if target_on_lm:
				score += 36 if lm_urgent else 22
			# Focus-fire combo: if another ready friendly unit can finish this target this turn!
			var followup_dmg: int = _estimate_friendly_followup_damage(state, rules, unit.id, coord)
			if dmg + followup_dmg >= target_unit.hp:
				score += 48 if is_ranged else 28
			elif target_unit.hp < target_unit.max_hp:
				score += 12 # Focus wounded enemies.

			if target_unit.unit_type == UnitState.UnitType.ARCHER:
				score += 12

		if dies:
			if kills and target_on_lm and lm_urgent:
				score -= 10 # Worth sacrificing to stop a winning Landmark hold!
			else:
				score -= 70

		if is_hell and not kills and not dies and not target_on_lm:
			# Penalize melee trades that leave us in 1-hit kill range next turn.
			var hp_after: int = preview["attacker_hp_after"] as int
			var incoming: int = _estimate_incoming_damage(state, rules, unit.coord, MatchState.NATION_PLAYER)
			if hp_after <= incoming and retal > 0:
				score -= 16

		if score > best_score or (score == best_score and _coord_less(coord, best_coord)):
			best_score = score
			best_coord = coord

	var holding_lm: bool = state.has_landmark and unit.coord == state.landmark_coord
	var should_attack: bool = best_score > 0 or (holding_lm and best_score >= -4)
	return {
		"should_attack": should_attack,
		"coord": best_coord,
		"score": best_score,
	}


func _pick_best_landmark_capturer(
	state: MatchState,
	rules: MatchRules,
	is_hell: bool
) -> UnitState:
	var best_unit: UnitState = null
	var best_score: int = -9999

	for unit: UnitState in state.get_nation_units(MatchState.NATION_RIVAL):
		if unit.has_acted:
			continue
		var moves: Array[Vector2i] = rules.get_legal_moves(state, unit.coord)
		if not moves.has(state.landmark_coord):
			continue
		# Prefer sturdy Soldiers over fragile Archers to hold the Landmark.
		var score: int = unit.hp * 6
		match unit.unit_type:
			UnitState.UnitType.SOLDIER:
				score += 40
			UnitState.UnitType.RAIDER:
				score += 20
			UnitState.UnitType.ARCHER:
				score -= 15
		if is_hell:
			var incoming: int = _estimate_incoming_damage(state, rules, state.landmark_coord, MatchState.NATION_PLAYER)
			if unit.hp > incoming:
				score += 25
		if best_unit == null or score > best_score or (score == best_score and unit.id < best_unit.id):
			best_unit = unit
			best_score = score

	return best_unit


func _move_unit_tactical(
	state: MatchState,
	rules: MatchRules,
	unit: UnitState,
	is_hell: bool,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	# Never step off the Landmark once holding it.
	if state.has_landmark and unit.coord == state.landmark_coord:
		return

	var legal_moves: Array[Vector2i] = rules.get_legal_moves(state, unit.coord)
	if legal_moves.is_empty():
		return

	var goal_coord: Vector2i = _pick_tactical_movement_goal(state, unit, is_hell)
	var dist_map: Dictionary = _compute_bfs_distances(state, goal_coord)
	var current_dist: int = _lookup_bfs_dist(dist_map, unit.coord, goal_coord)

	var rival_nation: NationState = state.get_nation(MatchState.NATION_RIVAL)
	var on_capital: bool = rival_nation != null and unit.coord == rival_nation.capital_coord
	var wants_to_free_capital: bool = (
		on_capital
		and state.get_army_count(MatchState.NATION_RIVAL) < state.get_army_capacity(MatchState.NATION_RIVAL)
	)

	var current_threat: int = _estimate_incoming_damage(state, rules, unit.coord, MatchState.NATION_PLAYER)
	var is_low_hp: bool = (
		(is_hell and unit.hp <= maxi(3, current_threat) and unit.hp <= unit.max_hp / 2)
		or (not is_hell and unit.hp <= 2 and current_threat >= unit.hp)
	)
	var lm_urgent: bool = (
		state.get_landmark_occupant_id() == MatchState.NATION_PLAYER
		and state.landmark_hold_rounds >= maxi(state.tuning.landmark_hold_rounds - 2, 1)
	)

	var best_move: Vector2i = Vector2i.ZERO
	var has_move: bool = false
	var best_move_score: int = -9999

	for candidate: Vector2i in legal_moves:
		var cand_dist: int = _lookup_bfs_dist(dist_map, candidate, goal_coord)
		var score: int = (current_dist - cand_dist) * 26
		var def_bonus: int = state.get_tile_defense_bonus(candidate)
		score += def_bonus * 10

		var cand_threat: int = _estimate_incoming_damage(state, rules, candidate, MatchState.NATION_PLAYER)

		if state.has_landmark and candidate == state.landmark_coord:
			score += 140

		match unit.unit_type:
			UnitState.UnitType.ARCHER:
				var dist_to_lm: int = HexCoord.distance(candidate, state.landmark_coord)
				var adj_enemy: bool = _is_adjacent_to_enemy(state, candidate, MatchState.NATION_PLAYER)
				var can_shoot_enemy: bool = _has_enemy_at_distance(state, candidate, MatchState.NATION_PLAYER, 2)
				if dist_to_lm == 2:
					score += 24
				elif dist_to_lm == 1:
					score -= 10
				if can_shoot_enemy and not adj_enemy:
					score += 26
				if adj_enemy:
					score -= 55 if is_hell else 36
				# Kiting bonus if currently threatened in melee and moving out of adjacency.
				if _is_adjacent_to_enemy(state, unit.coord, MatchState.NATION_PLAYER) and not adj_enemy:
					score += 38

			UnitState.UnitType.RAIDER:
				# Raiders love flanking enemy Archers or threatening the Landmark from 2 hexes.
				var dist_to_lm_r: int = HexCoord.distance(candidate, state.landmark_coord)
				if dist_to_lm_r <= 2:
					score += 14
				if _is_adjacent_to_enemy_type(state, candidate, MatchState.NATION_PLAYER, UnitState.UnitType.ARCHER):
					score += 34

			UnitState.UnitType.SOLDIER:
				# Soldiers screen the front and hold defensive terrain near the Landmark.
				if HexCoord.distance(candidate, state.landmark_coord) == 1:
					score += 16

		# Threat awareness & retreat behavior (stronger on Hell)
		if is_low_hp and not lm_urgent:
			score += (current_threat - cand_threat) * 14
			if cand_threat == 0:
				score += 28
		elif is_hell:
			if cand_threat >= unit.hp and not (state.has_landmark and candidate == state.landmark_coord) and not lm_urgent:
				score -= 42
			else:
				score -= cand_threat * 3
		else:
			if cand_threat >= unit.hp and unit.unit_type == UnitState.UnitType.ARCHER:
				score -= 28

		if wants_to_free_capital:
			score += 24

		if not has_move or score > best_move_score or (score == best_move_score and _coord_less(candidate, best_move)):
			has_move = true
			best_move = candidate
			best_move_score = score

	if has_move and (best_move_score > 0 or wants_to_free_capital):
		_execute_logged_move(state, rules, unit, best_move, log_entries, touched_coords)


func _pick_tactical_movement_goal(state: MatchState, unit: UnitState, is_hell: bool) -> Vector2i:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival != null:
		# 1. Defend threatened Capital if a player unit is right next to it.
		var closest_threat: Vector2i = Vector2i.ZERO
		var closest_dist: int = 99
		for enemy: UnitState in state.get_nation_units(MatchState.NATION_PLAYER):
			var d: int = HexCoord.distance(enemy.coord, rival.capital_coord)
			if d <= 2 and d < closest_dist:
				closest_dist = d
				closest_threat = enemy.coord
		if closest_dist <= 2:
			return closest_threat

	# 2. If player holds the Landmark, converge relentlessly on the Landmark.
	if state.get_landmark_occupant_id() == MatchState.NATION_PLAYER:
		return state.landmark_coord

	# 3. Raiders hunt exposed enemy Archers if within reasonable strike range.
	if unit.unit_type == UnitState.UnitType.RAIDER:
		var best_archer: Vector2i = Vector2i.ZERO
		var best_archer_dist: int = 99
		for enemy: UnitState in state.get_nation_units(MatchState.NATION_PLAYER):
			if enemy.unit_type == UnitState.UnitType.ARCHER:
				var d: int = HexCoord.distance(unit.coord, enemy.coord)
				if d <= (5 if is_hell else 4) and d < best_archer_dist:
					best_archer_dist = d
					best_archer = enemy.coord
		if best_archer_dist < 99:
			return best_archer

	return state.landmark_coord


# ---------------------------------------------------------------------------
# SHARED HELPERS (Pathfinding, Threat Estimation, Execution & Logging)
# ---------------------------------------------------------------------------

func _execute_economic_action(
	state: MatchState,
	rules: MatchRules,
	best_action: Dictionary,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> bool:
	if best_action.is_empty():
		return false

	var kind: String = best_action["kind"] as String
	var target_coord: Vector2i = best_action["coord"] as Vector2i
	match kind:
		"upgrade_capital":
			var res: ActionResult = rules.execute_upgrade_capital(state, MatchState.NATION_RIVAL)
			if res.ok and not res.events.is_empty():
				var ev: Dictionary = res.events[0]
				log_entries.append(
					"Started Capital upgrade -> T%d %s (%dT)." % [
						ev["target_tier"] as int,
						ev["tier_name"] as String,
						ev["turns"] as int,
					]
				)
				_record_coord(touched_coords, target_coord)
				return true
		"recruit":
			var u_type: UnitState.UnitType = best_action["unit_type"] as UnitState.UnitType
			var res: ActionResult = rules.execute_recruit_unit(state, MatchState.NATION_RIVAL, u_type)
			if res.ok:
				log_entries.append(
					"Recruited %s at %s." % [rules.get_unit_name(u_type), HexCoord.format_offset(target_coord)]
				)
				_record_coord(touched_coords, target_coord)
				return true
		"build":
			var b_type: TileState.Building = best_action["building"] as TileState.Building
			var res: ActionResult = rules.execute_build_improvement(
				state,
				MatchState.NATION_RIVAL,
				target_coord,
				b_type
			)
			if res.ok and not res.events.is_empty():
				var b_ev: Dictionary = res.events[0]
				log_entries.append(
					"Started %s at %s (%dT)." % [
						rules.get_building_name(b_type),
						HexCoord.format_offset(target_coord),
						b_ev["turns"] as int,
					]
				)
				_record_coord(touched_coords, target_coord)
				return true
		"claim":
			var res: ActionResult = rules.execute_claim_tile(state, MatchState.NATION_RIVAL, target_coord)
			if res.ok:
				log_entries.append("Claimed %s." % HexCoord.format_offset(target_coord))
				_record_coord(touched_coords, target_coord)
				return true
	return false


func _execute_logged_attack(
	state: MatchState,
	rules: MatchRules,
	from_coord: Vector2i,
	target_coord: Vector2i,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	var atk_res: ActionResult = rules.execute_attack_unit(
		state,
		MatchState.NATION_RIVAL,
		from_coord,
		target_coord
	)
	if atk_res.ok and not atk_res.events.is_empty():
		var ev: Dictionary = atk_res.events[0]
		var dmg: int = ev["damage"] as int
		var retal: int = ev["retaliation"] as int
		var defeated: bool = ev["defeated"] as bool
		var atk_defeated: bool = ev["attacker_defeated"] as bool
		var target_label: String = HexCoord.format_offset(target_coord)
		var atk_name: String = ev["attacker_name"] as String
		var tgt_name: String = ev["target_name"] as String
		var is_ranged: bool = ev["is_ranged"] as bool
		if defeated:
			log_entries.append("%s defeated Player %s at %s (-%d HP)." % [atk_name, tgt_name, target_label, dmg])
		elif atk_defeated:
			log_entries.append("%s attacked %s at %s (-%d HP, lost to -%d retal)." % [atk_name, tgt_name, target_label, dmg, retal])
		elif is_ranged:
			var rem_r: int = ev["remaining_hp"] as int
			log_entries.append("%s shot %s at %s (-%d HP, %d left)." % [atk_name, tgt_name, target_label, dmg, rem_r])
		else:
			var rem: int = ev["remaining_hp"] as int
			log_entries.append(
				"%s attacked %s at %s (-%d HP, %d left; took %d retal)." % [atk_name, tgt_name, target_label, dmg, rem, retal]
			)
		_record_coord(touched_coords, target_coord)


func _execute_logged_move(
	state: MatchState,
	rules: MatchRules,
	unit: UnitState,
	to_coord: Vector2i,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	var from_coord: Vector2i = unit.coord
	var move_res: ActionResult = rules.execute_move_unit(
		state,
		MatchState.NATION_RIVAL,
		from_coord,
		to_coord
	)
	if move_res.ok:
		log_entries.append(
			"Moved %s %s -> %s." % [
				unit.unit_type_label(),
				HexCoord.format_offset(from_coord),
				HexCoord.format_offset(to_coord),
			]
		)
		_record_coord(touched_coords, to_coord)


func _compute_bfs_distances(state: MatchState, target: Vector2i) -> Dictionary:
	var dists: Dictionary = {target: 0}
	var queue: Array[Vector2i] = [target]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var d: int = dists[cur] as int
		for nb: Vector2i in HexCoord.neighbors(cur):
			if dists.has(nb):
				continue
			var tile: TileState = state.get_tile(nb)
			if tile == null or not tile.is_passable():
				continue
			dists[nb] = d + 1
			queue.append(nb)
	return dists


func _lookup_bfs_dist(dist_map: Dictionary, coord: Vector2i, fallback_goal: Vector2i) -> int:
	if dist_map.has(coord):
		return dist_map[coord] as int
	return HexCoord.distance(coord, fallback_goal) + 10


func _estimate_incoming_damage(
	state: MatchState,
	rules: MatchRules,
	coord: Vector2i,
	enemy_nation_id: int
) -> int:
	var total: int = 0
	var tile_def: int = state.get_tile_defense_bonus(coord)
	var min_dmg: int = state.tuning.min_combat_damage
	for enemy: UnitState in state.get_nation_units(enemy_nation_id):
		var atk_range: int = rules.get_unit_attack_range(state, enemy.unit_type)
		var dist: int = HexCoord.distance(enemy.coord, coord)
		if dist >= 1 and dist <= atk_range:
			var base_atk: int = rules.get_unit_attack_damage(state, enemy.unit_type)
			total += maxi(base_atk - tile_def, min_dmg)
	return total


func _estimate_friendly_followup_damage(
	state: MatchState,
	rules: MatchRules,
	excluding_unit_id: int,
	target_coord: Vector2i
) -> int:
	var total: int = 0
	for ally: UnitState in state.get_nation_units(MatchState.NATION_RIVAL):
		if ally.id == excluding_unit_id or ally.has_acted:
			continue
		var atk_range: int = rules.get_unit_attack_range(state, ally.unit_type)
		var dist: int = HexCoord.distance(ally.coord, target_coord)
		if dist >= 1 and dist <= atk_range:
			var preview: Dictionary = rules.preview_combat(state, ally.coord, target_coord)
			if preview.get("valid", false) as bool:
				total += preview["damage"] as int
	return total


func _pick_movement_goal(state: MatchState, _unit: UnitState) -> Vector2i:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival != null:
		var closest_threat: Vector2i = Vector2i.ZERO
		var closest_dist: int = 99
		for enemy: UnitState in state.get_nation_units(MatchState.NATION_PLAYER):
			var d: int = HexCoord.distance(enemy.coord, rival.capital_coord)
			if d <= 2 and d < closest_dist:
				closest_dist = d
				closest_threat = enemy.coord
		if closest_dist <= 2:
			return closest_threat

	return state.landmark_coord


func _count_empty_buildable_tiles(state: MatchState, nation_id: int) -> int:
	var count: int = 0
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if (
			tile.owner_id == nation_id
			and tile.is_passable()
			and tile.feature == TileState.Feature.NONE
			and tile.building == TileState.Building.NONE
		):
			count += 1
	return count


func _has_empty_owned_terrain(state: MatchState, nation_id: int, terrain: TileState.Terrain) -> bool:
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if (
			tile.owner_id == nation_id
			and tile.terrain == terrain
			and tile.is_passable()
			and tile.feature == TileState.Feature.NONE
			and tile.building == TileState.Building.NONE
		):
			return true
	return false


func _has_claimable_terrain(
	state: MatchState,
	rules: MatchRules,
	nation_id: int,
	terrain: TileState.Terrain
) -> bool:
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if tile.terrain == terrain and tile.owner_id == MatchState.NATION_NONE:
			if rules.validate_claim_tile(state, nation_id, coord).ok:
				return true
	return false


func _is_adjacent_to_enemy(state: MatchState, coord: Vector2i, enemy_nation_id: int) -> bool:
	for neighbor: Vector2i in HexCoord.neighbors(coord):
		var u: UnitState = state.get_unit_at(neighbor)
		if u != null and u.owner_id == enemy_nation_id:
			return true
	return false


func _is_adjacent_to_enemy_type(
	state: MatchState,
	coord: Vector2i,
	enemy_nation_id: int,
	u_type: UnitState.UnitType
) -> bool:
	for neighbor: Vector2i in HexCoord.neighbors(coord):
		var u: UnitState = state.get_unit_at(neighbor)
		if u != null and u.owner_id == enemy_nation_id and u.unit_type == u_type:
			return true
	return false


func _has_enemy_at_distance(
	state: MatchState,
	coord: Vector2i,
	enemy_nation_id: int,
	target_dist: int
) -> bool:
	for enemy: UnitState in state.get_nation_units(enemy_nation_id):
		if HexCoord.distance(coord, enemy.coord) == target_dist:
			return true
	return false


func _has_enemy_near_coord(
	state: MatchState,
	coord: Vector2i,
	enemy_nation_id: int,
	max_dist: int
) -> bool:
	for enemy: UnitState in state.get_nation_units(enemy_nation_id):
		if HexCoord.distance(coord, enemy.coord) <= max_dist:
			return true
	return false


func _is_better_action(score: int, coord: Vector2i, best_score: int, best_action: Dictionary) -> bool:
	if score > best_score:
		return true
	if score == best_score and not best_action.is_empty():
		var best_coord: Vector2i = best_action["coord"] as Vector2i
		return _coord_less(coord, best_coord)
	return false


func _sorted_unit_ids_toward_landmark(state: MatchState, nation_id: int) -> Array[int]:
	var units: Array[UnitState] = state.get_nation_units(nation_id)
	units.sort_custom(func(a: UnitState, b: UnitState) -> bool:
		var da: int = HexCoord.distance(a.coord, state.landmark_coord)
		var db: int = HexCoord.distance(b.coord, state.landmark_coord)
		if da != db:
			return da < db
		return a.id < b.id
	)
	var ids: Array[int] = []
	for u: UnitState in units:
		ids.append(u.id)
	return ids


func _sorted_unit_ids_of_type(
	state: MatchState,
	nation_id: int,
	u_type: UnitState.UnitType
) -> Array[int]:
	var units: Array[UnitState] = []
	for u: UnitState in state.get_nation_units(nation_id):
		if u.unit_type == u_type:
			units.append(u)
	units.sort_custom(func(a: UnitState, b: UnitState) -> bool:
		var da: int = HexCoord.distance(a.coord, state.landmark_coord)
		var db: int = HexCoord.distance(b.coord, state.landmark_coord)
		if da != db:
			return da < db
		return a.id < b.id
	)
	var ids: Array[int] = []
	for u: UnitState in units:
		ids.append(u.id)
	return ids


func _coord_less(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


func _record_coord(list: Array[Vector2i], coord: Vector2i) -> void:
	if not list.has(coord):
		list.append(coord)
