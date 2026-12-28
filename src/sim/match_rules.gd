class_name MatchRules
extends RefCounted

## Shared rules and action validation/execution layer used identically by
## both the human player and the rival AI. Pure RefCounted — no Node/UI/render calls.


func create_match(
	map_def: MapDefinition,
	tuning: GameTuning,
	ai_difficulty: MatchState.AIDifficulty = MatchState.AIDifficulty.NORMAL
) -> MatchState:
	var state: MatchState = MatchState.new()
	state.tuning = tuning
	state.ai_difficulty = ai_difficulty
	state.map_width = map_def.width
	state.map_height = map_def.height
	state.round_number = 1
	state.active_nation_id = MatchState.NATION_PLAYER

	var player_capital: Vector2i = Vector2i.ZERO
	var rival_capital: Vector2i = Vector2i.ZERO

	for row: int in range(map_def.rows.size()):
		var tokens: PackedStringArray = map_def.rows[row].strip_edges().split(" ", false)
		for col: int in range(tokens.size()):
			var code: String = tokens[col]
			var axial: Vector2i = HexCoord.offset_to_axial(col, row)
			var offset: Vector2i = Vector2i(col, row)
			var terrain: TileState.Terrain = TileState.Terrain.PLAINS
			var feature: TileState.Feature = TileState.Feature.NONE
			var owner_id: int = MatchState.NATION_NONE

			match code:
				"F":
					terrain = TileState.Terrain.FOREST
				"H":
					terrain = TileState.Terrain.HILLS
				"M":
					terrain = TileState.Terrain.MOUNTAIN
				"L":
					feature = TileState.Feature.LANDMARK
					state.landmark_coord = axial
					state.has_landmark = true
				"P":
					feature = TileState.Feature.CAPITAL
					owner_id = MatchState.NATION_PLAYER
					player_capital = axial
				"p":
					owner_id = MatchState.NATION_PLAYER
				"R":
					feature = TileState.Feature.CAPITAL
					owner_id = MatchState.NATION_RIVAL
					rival_capital = axial
				"r":
					owner_id = MatchState.NATION_RIVAL
				_:
					pass

			var tile: TileState = TileState.new(axial, offset, terrain, feature, owner_id)
			state.tiles[axial] = tile
			state.tile_coords.append(axial)

	state.nations[MatchState.NATION_PLAYER] = NationState.new(
		MatchState.NATION_PLAYER,
		"Player",
		false,
		player_capital,
		tuning.starting_production,
		tuning.starting_food,
		tuning.starting_population
	)
	var rival_start_prod: int = tuning.starting_production
	if ai_difficulty == MatchState.AIDifficulty.HELL:
		rival_start_prod += tuning.hell_rival_starting_prod_bonus
	state.nations[MatchState.NATION_RIVAL] = NationState.new(
		MatchState.NATION_RIVAL,
		"Rival",
		true,
		rival_capital,
		rival_start_prod,
		tuning.starting_food,
		tuning.starting_population
	)

	return state


func get_economy_breakdown(state: MatchState, nation_id: int) -> Dictionary:
	var mine_count: int = state.count_nation_mines(nation_id)
	var farm_count: int = state.count_nation_farms(nation_id)
	var prod_cap: int = state.get_capital_prod_per_turn(nation_id)
	var prod_mines: int = state.get_mines_prod_per_turn(nation_id)
	var prod_diff: int = state.get_difficulty_prod_bonus(nation_id)
	var food_cap: int = state.get_capital_food_per_turn(nation_id)
	var food_farms: int = state.get_farms_food_per_turn(nation_id)
	return {
		"prod_capital": prod_cap,
		"prod_mines": prod_mines,
		"prod_difficulty_bonus": prod_diff,
		"prod_total": prod_cap + prod_mines + prod_diff,
		"food_capital": food_cap,
		"food_farms": food_farms,
		"food_total": food_cap + food_farms,
		"mine_count": mine_count,
		"farm_count": farm_count,
	}


func get_capital_upgrade_cost(state: MatchState, next_tier: int) -> int:
	match next_tier:
		2:
			return state.tuning.capital_t2_cost_prod
		3:
			return state.tuning.capital_t3_cost_prod
	return 0


func get_capital_upgrade_req_pop(state: MatchState, next_tier: int) -> int:
	match next_tier:
		2:
			return state.tuning.capital_t2_req_pop
		3:
			return state.tuning.capital_t3_req_pop
	return 0


func get_unit_required_capital_tier(state: MatchState, unit_type: UnitState.UnitType) -> int:
	match unit_type:
		UnitState.UnitType.ARCHER:
			return state.tuning.archer_req_capital_tier
		UnitState.UnitType.RAIDER:
			return state.tuning.raider_req_capital_tier
		_:
			return 1


func get_building_cost(state: MatchState, building_type: TileState.Building) -> int:
	match building_type:
		TileState.Building.FARM:
			return state.tuning.build_farm_cost_prod
		TileState.Building.MINE:
			return state.tuning.build_mine_cost_prod
		TileState.Building.WATCHTOWER:
			return state.tuning.build_watchtower_cost_prod
	return 0


func get_building_name(building_type: TileState.Building) -> String:
	match building_type:
		TileState.Building.FARM:
			return "Farm"
		TileState.Building.MINE:
			return "Mine"
		TileState.Building.WATCHTOWER:
			return "Watchtower"
	return "Building"


func get_unit_cost(state: MatchState, unit_type: UnitState.UnitType) -> int:
	match unit_type:
		UnitState.UnitType.SOLDIER:
			return state.tuning.recruit_soldier_cost_prod
		UnitState.UnitType.ARCHER:
			return state.tuning.recruit_archer_cost_prod
		UnitState.UnitType.RAIDER:
			return state.tuning.recruit_raider_cost_prod
	return 0


func get_unit_name(unit_type: UnitState.UnitType) -> String:
	match unit_type:
		UnitState.UnitType.SOLDIER:
			return "Soldier"
		UnitState.UnitType.ARCHER:
			return "Archer"
		UnitState.UnitType.RAIDER:
			return "Raider"
	return "Unit"


func get_unit_max_hp(state: MatchState, unit_type: UnitState.UnitType) -> int:
	match unit_type:
		UnitState.UnitType.SOLDIER:
			return state.tuning.soldier_max_hp
		UnitState.UnitType.ARCHER:
			return state.tuning.archer_max_hp
		UnitState.UnitType.RAIDER:
			return state.tuning.raider_max_hp
	return state.tuning.soldier_max_hp


func get_unit_attack_damage(state: MatchState, unit_type: UnitState.UnitType) -> int:
	match unit_type:
		UnitState.UnitType.SOLDIER:
			return state.tuning.soldier_attack_damage
		UnitState.UnitType.ARCHER:
			return state.tuning.archer_attack_damage
		UnitState.UnitType.RAIDER:
			return state.tuning.raider_attack_damage
	return state.tuning.soldier_attack_damage


func get_unit_retaliation_damage(state: MatchState, unit_type: UnitState.UnitType) -> int:
	match unit_type:
		UnitState.UnitType.SOLDIER:
			return state.tuning.soldier_retaliation_damage
		UnitState.UnitType.ARCHER:
			return state.tuning.archer_retaliation_damage
		UnitState.UnitType.RAIDER:
			return state.tuning.raider_retaliation_damage
	return state.tuning.soldier_retaliation_damage


func get_unit_move_range(state: MatchState, unit_type: UnitState.UnitType) -> int:
	match unit_type:
		UnitState.UnitType.SOLDIER:
			return state.tuning.soldier_move_range_hexes
		UnitState.UnitType.ARCHER:
			return state.tuning.archer_move_range_hexes
		UnitState.UnitType.RAIDER:
			return state.tuning.raider_move_range_hexes
	return state.tuning.soldier_move_range_hexes


func get_unit_attack_range(state: MatchState, unit_type: UnitState.UnitType) -> int:
	match unit_type:
		UnitState.UnitType.SOLDIER:
			return state.tuning.soldier_attack_range_hexes
		UnitState.UnitType.ARCHER:
			return state.tuning.archer_attack_range_hexes
		UnitState.UnitType.RAIDER:
			return state.tuning.raider_attack_range_hexes
	return 1


func validate_claim_tile(state: MatchState, nation_id: int, coord: Vector2i) -> ActionResult:
	var common: ActionResult = _validate_econ_prereqs(
		state,
		nation_id,
		state.tuning.claim_tile_cost_prod
	)
	if not common.ok:
		return common

	var tile: TileState = state.get_tile(coord)
	if tile == null:
		return ActionResult.fail("Select a valid tile to claim.")
	if not tile.is_passable():
		return ActionResult.fail("Cannot claim impassable mountains.")
	if tile.owner_id != MatchState.NATION_NONE:
		return ActionResult.fail("Tile is already owned.")
	if not _is_adjacent_to_nation(state, nation_id, coord):
		return ActionResult.fail("Tile must be adjacent to your territory.")

	return ActionResult.succeed()


func execute_claim_tile(state: MatchState, nation_id: int, coord: Vector2i) -> ActionResult:
	var check: ActionResult = validate_claim_tile(state, nation_id, coord)
	if not check.ok:
		return check

	var nation: NationState = state.get_nation(nation_id)
	var tile: TileState = state.get_tile(coord)
	nation.production -= state.tuning.claim_tile_cost_prod
	tile.owner_id = nation_id

	return ActionResult.succeed([{
		"type": "claim_tile",
		"nation_id": nation_id,
		"coord": coord,
		"cost": state.tuning.claim_tile_cost_prod,
	}])


func validate_build_improvement(
	state: MatchState,
	nation_id: int,
	coord: Vector2i,
	building_type: TileState.Building
) -> ActionResult:
	if building_type == TileState.Building.NONE:
		return ActionResult.fail("Invalid building type.")

	var cost: int = get_building_cost(state, building_type)
	var common: ActionResult = _validate_econ_prereqs(state, nation_id, cost)
	if not common.ok:
		return common

	var label: String = get_building_name(building_type)
	var tile: TileState = state.get_tile(coord)
	if tile == null:
		return ActionResult.fail("Select a valid tile to build a %s." % label)
	if tile.owner_id != nation_id:
		return ActionResult.fail("You can only build a %s on your own territory." % label)
	if not tile.is_passable():
		return ActionResult.fail("Cannot build on impassable mountains.")
	if tile.feature == TileState.Feature.CAPITAL:
		return ActionResult.fail("Cannot build a %s on your capital." % label)
	if tile.feature == TileState.Feature.LANDMARK:
		return ActionResult.fail("Cannot build a %s on the Central Landmark." % label)
	if tile.building != TileState.Building.NONE:
		return ActionResult.fail("Tile already has a %s." % tile.building_label())

	return ActionResult.succeed()


func execute_build_improvement(
	state: MatchState,
	nation_id: int,
	coord: Vector2i,
	building_type: TileState.Building
) -> ActionResult:
	var check: ActionResult = validate_build_improvement(state, nation_id, coord, building_type)
	if not check.ok:
		return check

	var cost: int = get_building_cost(state, building_type)
	var nation: NationState = state.get_nation(nation_id)
	var tile: TileState = state.get_tile(coord)
	var build_turns: int = state.get_effective_build_turns(nation_id, building_type)
	nation.production -= cost
	tile.building = building_type
	tile.construction_turns_remaining = build_turns

	return ActionResult.succeed([{
		"type": "build_improvement",
		"building": building_type,
		"building_name": get_building_name(building_type),
		"nation_id": nation_id,
		"coord": coord,
		"cost": cost,
		"turns": build_turns,
	}])


func validate_build_mine(state: MatchState, nation_id: int, coord: Vector2i) -> ActionResult:
	return validate_build_improvement(state, nation_id, coord, TileState.Building.MINE)


func execute_build_mine(state: MatchState, nation_id: int, coord: Vector2i) -> ActionResult:
	return execute_build_improvement(state, nation_id, coord, TileState.Building.MINE)


func validate_upgrade_capital(state: MatchState, nation_id: int) -> ActionResult:
	var turn_check: ActionResult = _validate_active_turn(state, nation_id)
	if not turn_check.ok:
		return turn_check

	var nation: NationState = state.get_nation(nation_id)
	if nation.capital_tier >= state.tuning.capital_max_tier:
		return ActionResult.fail(
			"Capital is already max tier (%s)." % state.get_capital_tier_name(nation.capital_tier)
		)
	if nation.is_capital_upgrading():
		return ActionResult.fail(
			"Capital upgrade already in progress (%d turns left)." % nation.capital_upgrade_turns_remaining
		)

	var next_tier: int = nation.capital_tier + 1
	var req_pop: int = get_capital_upgrade_req_pop(state, next_tier)
	if nation.population < req_pop:
		return ActionResult.fail(
			"Need Population %d for %s (have %d)." % [
				req_pop,
				state.get_capital_tier_name(next_tier),
				nation.population,
			]
		)

	var cost: int = get_capital_upgrade_cost(state, next_tier)
	return _validate_econ_prereqs(state, nation_id, cost)


func execute_upgrade_capital(state: MatchState, nation_id: int) -> ActionResult:
	var check: ActionResult = validate_upgrade_capital(state, nation_id)
	if not check.ok:
		return check

	var nation: NationState = state.get_nation(nation_id)
	var next_tier: int = nation.capital_tier + 1
	var cost: int = get_capital_upgrade_cost(state, next_tier)
	var turns: int = maxi(state.tuning.capital_upgrade_turns, 1)
	nation.production -= cost
	nation.capital_upgrade_turns_remaining = turns

	return ActionResult.succeed([{
		"type": "upgrade_capital",
		"nation_id": nation_id,
		"target_tier": next_tier,
		"tier_name": state.get_capital_tier_name(next_tier),
		"coord": nation.capital_coord,
		"cost": cost,
		"turns": turns,
	}])


func validate_recruit_unit(
	state: MatchState,
	nation_id: int,
	unit_type: UnitState.UnitType
) -> ActionResult:
	var turn_check: ActionResult = _validate_active_turn(state, nation_id)
	if not turn_check.ok:
		return turn_check

	var nation: NationState = state.get_nation(nation_id)
	var req_tier: int = get_unit_required_capital_tier(state, unit_type)
	if nation.capital_tier < req_tier:
		return ActionResult.fail(
			"Requires Capital Tier %d (%s)." % [req_tier, state.get_capital_tier_name(req_tier)]
		)

	var cost: int = get_unit_cost(state, unit_type)
	var common: ActionResult = _validate_econ_prereqs(state, nation_id, cost)
	if not common.ok:
		return common

	var army_count: int = state.get_army_count(nation_id)
	var army_cap: int = state.get_army_capacity(nation_id)
	if army_count >= army_cap:
		return ActionResult.fail(
			"Army capacity full (%d/%d). Grow Population or upgrade Capital." % [army_count, army_cap]
		)

	var capital_tile: TileState = state.get_tile(nation.capital_coord)
	if capital_tile == null:
		return ActionResult.fail("Capital tile not found.")
	if capital_tile.has_unit():
		return ActionResult.fail("Capital tile is already occupied.")

	return ActionResult.succeed()


func execute_recruit_unit(
	state: MatchState,
	nation_id: int,
	unit_type: UnitState.UnitType
) -> ActionResult:
	var check: ActionResult = validate_recruit_unit(state, nation_id, unit_type)
	if not check.ok:
		return check

	var cost: int = get_unit_cost(state, unit_type)
	var nation: NationState = state.get_nation(nation_id)
	var capital_tile: TileState = state.get_tile(nation.capital_coord)
	nation.production -= cost

	var unit: UnitState = UnitState.new(
		state.next_unit_id,
		nation_id,
		nation.capital_coord,
		get_unit_max_hp(state, unit_type),
		unit_type
	)
	state.next_unit_id += 1
	state.units[unit.id] = unit
	capital_tile.unit_id = unit.id

	return ActionResult.succeed([{
		"type": "recruit_unit",
		"unit_type": unit_type,
		"unit_name": get_unit_name(unit_type),
		"nation_id": nation_id,
		"unit_id": unit.id,
		"coord": nation.capital_coord,
		"cost": cost,
	}])


func validate_recruit_soldier(state: MatchState, nation_id: int) -> ActionResult:
	return validate_recruit_unit(state, nation_id, UnitState.UnitType.SOLDIER)


func execute_recruit_soldier(state: MatchState, nation_id: int) -> ActionResult:
	return execute_recruit_unit(state, nation_id, UnitState.UnitType.SOLDIER)


func validate_move_unit(
	state: MatchState,
	nation_id: int,
	from_coord: Vector2i,
	to_coord: Vector2i
) -> ActionResult:
	var turn_check: ActionResult = _validate_active_turn(state, nation_id)
	if not turn_check.ok:
		return turn_check

	var unit: UnitState = state.get_unit_at(from_coord)
	if unit == null:
		return ActionResult.fail("No unit on source tile.")
	if unit.owner_id != nation_id:
		return ActionResult.fail("You do not control that unit.")
	if unit.has_acted:
		return ActionResult.fail("Unit has already acted this turn.")

	var target_tile: TileState = state.get_tile(to_coord)
	if target_tile == null:
		return ActionResult.fail("Target tile is outside the board.")
	if not target_tile.is_passable():
		return ActionResult.fail("Cannot move onto impassable mountains.")
	if target_tile.has_unit():
		return ActionResult.fail("Target tile is occupied.")
	var move_range: int = get_unit_move_range(state, unit.unit_type)
	var dist: int = HexCoord.distance(from_coord, to_coord)
	if dist < 1 or dist > move_range:
		return ActionResult.fail("Target tile is out of movement range.")
	if dist > 1 and not _get_reachable_move_coords(state, from_coord, move_range).has(to_coord):
		return ActionResult.fail("Path to target tile is blocked.")

	return ActionResult.succeed()


func execute_move_unit(
	state: MatchState,
	nation_id: int,
	from_coord: Vector2i,
	to_coord: Vector2i
) -> ActionResult:
	var check: ActionResult = validate_move_unit(state, nation_id, from_coord, to_coord)
	if not check.ok:
		return check

	var from_tile: TileState = state.get_tile(from_coord)
	var to_tile: TileState = state.get_tile(to_coord)
	var unit: UnitState = state.get_unit(from_tile.unit_id)

	from_tile.unit_id = -1
	to_tile.unit_id = unit.id
	unit.coord = to_coord
	unit.has_acted = true

	return ActionResult.succeed([{
		"type": "move_unit",
		"nation_id": nation_id,
		"unit_id": unit.id,
		"from": from_coord,
		"to": to_coord,
	}])


func validate_attack_unit(
	state: MatchState,
	nation_id: int,
	attacker_coord: Vector2i,
	target_coord: Vector2i
) -> ActionResult:
	var turn_check: ActionResult = _validate_active_turn(state, nation_id)
	if not turn_check.ok:
		return turn_check

	var attacker: UnitState = state.get_unit_at(attacker_coord)
	if attacker == null:
		return ActionResult.fail("No attacking unit on source tile.")
	if attacker.owner_id != nation_id:
		return ActionResult.fail("You do not control that unit.")
	if attacker.has_acted:
		return ActionResult.fail("Unit has already acted this turn.")

	var atk_range: int = get_unit_attack_range(state, attacker.unit_type)
	var dist: int = HexCoord.distance(attacker_coord, target_coord)
	if dist < 1 or dist > atk_range:
		if atk_range == 1:
			return ActionResult.fail("Target must be adjacent to attack.")
		return ActionResult.fail("Target is out of attack range (max %d hexes)." % atk_range)

	var target: UnitState = state.get_unit_at(target_coord)
	if target == null:
		return ActionResult.fail("No enemy unit on target tile.")
	if target.owner_id == nation_id:
		return ActionResult.fail("Cannot attack your own unit.")

	return ActionResult.succeed()


func preview_combat(
	state: MatchState,
	attacker_coord: Vector2i,
	target_coord: Vector2i
) -> Dictionary:
	var attacker: UnitState = state.get_unit_at(attacker_coord)
	var target: UnitState = state.get_unit_at(target_coord)
	if attacker == null or target == null:
		return {"valid": false}

	var dist: int = HexCoord.distance(attacker_coord, target_coord)
	var is_ranged: bool = dist > 1
	var defender_def: int = state.get_tile_defense_bonus(target_coord)
	var attacker_def: int = state.get_tile_defense_bonus(attacker_coord)
	var min_dmg: int = state.tuning.min_combat_damage

	var base_atk: int = get_unit_attack_damage(state, attacker.unit_type)
	var damage: int = maxi(base_atk - defender_def, min_dmg)
	var defender_hp_after: int = maxi(target.hp - damage, 0)
	var defender_defeated: bool = target.hp - damage <= 0

	# Ranged attacks (distance > 1) do not trigger melee retaliation.
	var retaliation: int = 0
	if not defender_defeated and not is_ranged:
		var base_retal: int = get_unit_retaliation_damage(state, target.unit_type)
		retaliation = maxi(base_retal - attacker_def, min_dmg)
	var attacker_hp_after: int = maxi(attacker.hp - retaliation, 0)
	var attacker_defeated: bool = (not defender_defeated) and (not is_ranged) and (attacker.hp - retaliation <= 0)

	return {
		"valid": true,
		"is_ranged": is_ranged,
		"damage": damage,
		"defender_def": defender_def,
		"defender_hp_after": defender_hp_after,
		"defender_defeated": defender_defeated,
		"retaliation": retaliation,
		"attacker_def": attacker_def,
		"attacker_hp_after": attacker_hp_after,
		"attacker_defeated": attacker_defeated,
	}


func execute_attack_unit(
	state: MatchState,
	nation_id: int,
	attacker_coord: Vector2i,
	target_coord: Vector2i
) -> ActionResult:
	var check: ActionResult = validate_attack_unit(state, nation_id, attacker_coord, target_coord)
	if not check.ok:
		return check

	var attacker: UnitState = state.get_unit_at(attacker_coord)
	var target: UnitState = state.get_unit_at(target_coord)
	var preview: Dictionary = preview_combat(state, attacker_coord, target_coord)
	var damage: int = preview["damage"] as int
	var retaliation: int = preview["retaliation"] as int
	var is_ranged: bool = preview["is_ranged"] as bool

	attacker.has_acted = true
	attacker.was_in_combat = true
	target.was_in_combat = true
	target.hp -= damage
	var defeated: bool = target.hp <= 0
	if defeated:
		var target_tile: TileState = state.get_tile(target_coord)
		target_tile.unit_id = -1
		state.units.erase(target.id)

	var attacker_defeated: bool = false
	if not defeated and retaliation > 0:
		attacker.hp -= retaliation
		attacker_defeated = attacker.hp <= 0
		if attacker_defeated:
			var attacker_tile: TileState = state.get_tile(attacker_coord)
			attacker_tile.unit_id = -1
			state.units.erase(attacker.id)

	return ActionResult.succeed([{
		"type": "attack_unit",
		"nation_id": nation_id,
		"attacker_id": attacker.id,
		"attacker_name": attacker.unit_type_label(),
		"target_id": target.id,
		"target_name": target.unit_type_label(),
		"from": attacker_coord,
		"to": target_coord,
		"is_ranged": is_ranged,
		"damage": damage,
		"defeated": defeated,
		"remaining_hp": maxi(target.hp, 0),
		"retaliation": retaliation,
		"attacker_defeated": attacker_defeated,
		"attacker_remaining_hp": maxi(attacker.hp, 0),
		"defender_def": preview["defender_def"] as int,
		"attacker_def": preview["attacker_def"] as int,
	}])


func get_legal_moves(state: MatchState, unit_coord: Vector2i) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	var unit: UnitState = state.get_unit_at(unit_coord)
	if unit == null or unit.owner_id != state.active_nation_id or unit.has_acted or state.match_over:
		return moves

	var move_range: int = get_unit_move_range(state, unit.unit_type)
	var reachable: Array[Vector2i] = _get_reachable_move_coords(state, unit_coord, move_range)
	for coord: Vector2i in reachable:
		if validate_move_unit(state, unit.owner_id, unit_coord, coord).ok:
			moves.append(coord)
	return moves


func get_legal_attacks(state: MatchState, unit_coord: Vector2i) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	var unit: UnitState = state.get_unit_at(unit_coord)
	if unit == null or unit.owner_id != state.active_nation_id or unit.has_acted or state.match_over:
		return targets

	var atk_range: int = get_unit_attack_range(state, unit.unit_type)
	for coord: Vector2i in state.tile_coords:
		var dist: int = HexCoord.distance(unit_coord, coord)
		if dist >= 1 and dist <= atk_range:
			if validate_attack_unit(state, unit.owner_id, unit_coord, coord).ok:
				targets.append(coord)
	return targets


func _get_reachable_move_coords(state: MatchState, start: Vector2i, max_steps: int) -> Array[Vector2i]:
	var reachable: Array[Vector2i] = []
	if max_steps <= 0:
		return reachable
	var visited: Dictionary = {start: 0}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		var depth: int = visited[current] as int
		if depth >= max_steps:
			continue
		for neighbor: Vector2i in HexCoord.neighbors(current):
			if visited.has(neighbor):
				continue
			var tile: TileState = state.get_tile(neighbor)
			if tile == null or not tile.is_passable() or tile.has_unit():
				continue
			visited[neighbor] = depth + 1
			reachable.append(neighbor)
			queue.append(neighbor)
	return reachable


func end_turn(state: MatchState) -> ActionResult:
	if state.match_over:
		return ActionResult.fail("Match is already over.")

	var events: Array[Dictionary] = []

	if state.active_nation_id == MatchState.NATION_PLAYER:
		state.active_nation_id = MatchState.NATION_RIVAL
		# Both nations start Round 1 with starting resources; income begins on Round 2.
		var grant_income: bool = state.round_number > 1
		var rival_turn: Dictionary = _begin_nation_turn(state, MatchState.NATION_RIVAL, grant_income)
		events.append({
			"type": "turn_started",
			"nation_id": MatchState.NATION_RIVAL,
			"round": state.round_number,
			"income": rival_turn["prod_income"] as int,
			"food_income": rival_turn["food_income"] as int,
			"pop_gained": rival_turn["pop_gained"] as int,
			"completed_buildings": rival_turn["completed_buildings"],
			"capital_completed_tier": rival_turn["capital_completed_tier"] as int,
			"healed_units": rival_turn["healed_units"],
		})
		return ActionResult.succeed(events)

	# Rival just finished its turn -> resolve round-end landmark countdown.
	var landmark_event: Dictionary = _resolve_round_end_landmark(state)
	events.append(landmark_event)
	if state.match_over:
		events.append({
			"type": "match_won",
			"winner_id": state.winner_id,
			"round": state.round_number,
		})
		return ActionResult.succeed(events)

	state.round_number += 1
	state.active_nation_id = MatchState.NATION_PLAYER
	var player_turn: Dictionary = _begin_nation_turn(state, MatchState.NATION_PLAYER, true)
	events.append({
		"type": "turn_started",
		"nation_id": MatchState.NATION_PLAYER,
		"round": state.round_number,
		"income": player_turn["prod_income"] as int,
		"food_income": player_turn["food_income"] as int,
		"pop_gained": player_turn["pop_gained"] as int,
		"completed_buildings": player_turn["completed_buildings"],
		"capital_completed_tier": player_turn["capital_completed_tier"] as int,
		"healed_units": player_turn["healed_units"],
	})
	return ActionResult.succeed(events)


func _begin_nation_turn(state: MatchState, nation_id: int, grant_income: bool) -> Dictionary:
	var nation: NationState = state.get_nation(nation_id)
	var completed_buildings: Array[Dictionary] = []
	var capital_completed_tier: int = 0

	# Advance construction timers before collecting income so newly finished
	# buildings and Capital tiers come online immediately on completion turn.
	if nation.capital_upgrade_turns_remaining > 0:
		nation.capital_upgrade_turns_remaining -= 1
		if nation.capital_upgrade_turns_remaining == 0 and nation.capital_tier < state.tuning.capital_max_tier:
			nation.capital_tier += 1
			capital_completed_tier = nation.capital_tier

	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if tile.owner_id == nation_id and tile.is_under_construction():
			tile.construction_turns_remaining -= 1
			if tile.construction_turns_remaining == 0:
				completed_buildings.append({
					"coord": coord,
					"building": tile.building,
					"building_name": get_building_name(tile.building),
				})

	var prod_income: int = 0
	var food_income: int = 0
	var pop_gained: int = 0
	if grant_income:
		prod_income = state.get_income_per_turn(nation_id)
		food_income = state.get_food_income_per_turn(nation_id)
		nation.production += prod_income
		nation.food += food_income
		var growth_threshold: int = maxi(state.tuning.food_per_pop_growth, 1)
		while nation.food >= growth_threshold:
			nation.food -= growth_threshold
			nation.population += 1
			pop_gained += 1

	var healed_units: Array[Dictionary] = []
	var heal_amount: int = maxi(state.tuning.unit_out_of_combat_heal_hp, 0)
	for unit: UnitState in state.get_nation_units(nation_id):
		if grant_income and heal_amount > 0 and not unit.was_in_combat and unit.hp < unit.max_hp:
			var gained: int = mini(heal_amount, unit.max_hp - unit.hp)
			unit.hp += gained
			healed_units.append({
				"unit_id": unit.id,
				"coord": unit.coord,
				"amount": gained,
				"hp": unit.hp,
				"max_hp": unit.max_hp,
			})
		unit.has_acted = false
		unit.was_in_combat = false

	return {
		"prod_income": prod_income,
		"food_income": food_income,
		"pop_gained": pop_gained,
		"completed_buildings": completed_buildings,
		"capital_completed_tier": capital_completed_tier,
		"healed_units": healed_units,
	}


func _resolve_round_end_landmark(state: MatchState) -> Dictionary:
	var occupant_id: int = state.get_landmark_occupant_id()
	if occupant_id == MatchState.NATION_NONE:
		state.landmark_holder_id = MatchState.NATION_NONE
		state.landmark_hold_rounds = 0
	elif occupant_id == state.landmark_holder_id:
		state.landmark_hold_rounds += 1
	else:
		state.landmark_holder_id = occupant_id
		state.landmark_hold_rounds = 1

	if state.landmark_holder_id != MatchState.NATION_NONE and state.landmark_hold_rounds >= state.tuning.landmark_hold_rounds:
		state.winner_id = state.landmark_holder_id
		state.match_over = true

	return {
		"type": "landmark_check",
		"holder_id": state.landmark_holder_id,
		"hold_rounds": state.landmark_hold_rounds,
		"target_rounds": state.tuning.landmark_hold_rounds,
	}


func _validate_active_turn(state: MatchState, nation_id: int) -> ActionResult:
	if state.match_over:
		return ActionResult.fail("Match is over. Restart to play again.")
	if state.active_nation_id != nation_id:
		return ActionResult.fail("Not your turn.")
	if state.get_nation(nation_id) == null:
		return ActionResult.fail("Invalid nation.")
	return ActionResult.succeed()


func _validate_econ_prereqs(state: MatchState, nation_id: int, cost: int) -> ActionResult:
	var turn_check: ActionResult = _validate_active_turn(state, nation_id)
	if not turn_check.ok:
		return turn_check

	var nation: NationState = state.get_nation(nation_id)
	if nation.production < cost:
		return ActionResult.fail("Need %d Production (have %d)." % [cost, nation.production])
	return ActionResult.succeed()


func _is_adjacent_to_nation(state: MatchState, nation_id: int, coord: Vector2i) -> bool:
	for neighbor: Vector2i in HexCoord.neighbors(coord):
		var neighbor_tile: TileState = state.get_tile(neighbor)
		if neighbor_tile != null and neighbor_tile.owner_id == nation_id:
			return true
	return false
