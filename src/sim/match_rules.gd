class_name MatchRules
extends RefCounted

## Shared rules and action validation/execution layer used identically by
## both the human player and the rival AI. Pure RefCounted — no Node/UI/render calls.


func create_match(map_def: MapDefinition, tuning: GameTuning) -> MatchState:
	var state: MatchState = MatchState.new()
	state.tuning = tuning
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
		tuning.starting_production
	)
	state.nations[MatchState.NATION_RIVAL] = NationState.new(
		MatchState.NATION_RIVAL,
		"Rival",
		true,
		rival_capital,
		tuning.starting_production
	)

	return state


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
	nation.econ_actions_used += 1
	tile.owner_id = nation_id

	return ActionResult.succeed([{
		"type": "claim_tile",
		"nation_id": nation_id,
		"coord": coord,
		"cost": state.tuning.claim_tile_cost_prod,
	}])


func validate_build_mine(state: MatchState, nation_id: int, coord: Vector2i) -> ActionResult:
	var common: ActionResult = _validate_econ_prereqs(
		state,
		nation_id,
		state.tuning.build_mine_cost_prod
	)
	if not common.ok:
		return common

	var tile: TileState = state.get_tile(coord)
	if tile == null:
		return ActionResult.fail("Select a valid tile to build a mine.")
	if tile.owner_id != nation_id:
		return ActionResult.fail("You can only build a mine on your own territory.")
	if not tile.is_passable():
		return ActionResult.fail("Cannot build on impassable mountains.")
	if tile.feature == TileState.Feature.CAPITAL:
		return ActionResult.fail("Cannot build a mine on your capital.")
	if tile.feature == TileState.Feature.LANDMARK:
		return ActionResult.fail("Cannot build a mine on the Central Landmark.")
	if tile.building != TileState.Building.NONE:
		return ActionResult.fail("Tile already has a building.")

	return ActionResult.succeed()


func execute_build_mine(state: MatchState, nation_id: int, coord: Vector2i) -> ActionResult:
	var check: ActionResult = validate_build_mine(state, nation_id, coord)
	if not check.ok:
		return check

	var nation: NationState = state.get_nation(nation_id)
	var tile: TileState = state.get_tile(coord)
	nation.production -= state.tuning.build_mine_cost_prod
	nation.econ_actions_used += 1
	tile.building = TileState.Building.MINE

	return ActionResult.succeed([{
		"type": "build_mine",
		"nation_id": nation_id,
		"coord": coord,
		"cost": state.tuning.build_mine_cost_prod,
	}])


func validate_recruit_soldier(state: MatchState, nation_id: int) -> ActionResult:
	var common: ActionResult = _validate_econ_prereqs(
		state,
		nation_id,
		state.tuning.recruit_soldier_cost_prod
	)
	if not common.ok:
		return common

	var nation: NationState = state.get_nation(nation_id)
	var capital_tile: TileState = state.get_tile(nation.capital_coord)
	if capital_tile == null:
		return ActionResult.fail("Capital tile not found.")
	if capital_tile.has_unit():
		return ActionResult.fail("Capital tile is already occupied.")

	return ActionResult.succeed()


func execute_recruit_soldier(state: MatchState, nation_id: int) -> ActionResult:
	var check: ActionResult = validate_recruit_soldier(state, nation_id)
	if not check.ok:
		return check

	var nation: NationState = state.get_nation(nation_id)
	var capital_tile: TileState = state.get_tile(nation.capital_coord)
	nation.production -= state.tuning.recruit_soldier_cost_prod
	nation.econ_actions_used += 1

	var unit: UnitState = UnitState.new(
		state.next_unit_id,
		nation_id,
		nation.capital_coord,
		state.tuning.soldier_max_hp
	)
	state.next_unit_id += 1
	state.units[unit.id] = unit
	capital_tile.unit_id = unit.id

	return ActionResult.succeed([{
		"type": "recruit_soldier",
		"nation_id": nation_id,
		"unit_id": unit.id,
		"coord": nation.capital_coord,
		"cost": state.tuning.recruit_soldier_cost_prod,
	}])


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
	var dist: int = HexCoord.distance(from_coord, to_coord)
	if dist < 1 or dist > state.tuning.soldier_move_range_hexes:
		return ActionResult.fail("Target tile is out of movement range.")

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

	if not HexCoord.is_adjacent(attacker_coord, target_coord):
		return ActionResult.fail("Target must be adjacent to attack.")

	var target: UnitState = state.get_unit_at(target_coord)
	if target == null:
		return ActionResult.fail("No enemy unit on target tile.")
	if target.owner_id == nation_id:
		return ActionResult.fail("Cannot attack your own unit.")

	return ActionResult.succeed()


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
	var damage: int = state.tuning.soldier_attack_damage

	attacker.has_acted = true
	target.hp -= damage
	var defeated: bool = target.hp <= 0
	if defeated:
		var target_tile: TileState = state.get_tile(target_coord)
		target_tile.unit_id = -1
		state.units.erase(target.id)

	return ActionResult.succeed([{
		"type": "attack_unit",
		"nation_id": nation_id,
		"attacker_id": attacker.id,
		"target_id": target.id,
		"from": attacker_coord,
		"to": target_coord,
		"damage": damage,
		"defeated": defeated,
		"remaining_hp": maxi(target.hp, 0),
	}])


func get_legal_moves(state: MatchState, unit_coord: Vector2i) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	var unit: UnitState = state.get_unit_at(unit_coord)
	if unit == null or unit.owner_id != state.active_nation_id or unit.has_acted or state.match_over:
		return moves

	# MVP supports 1-hex movement; checks all adjacent hexes through validate_move_unit.
	for neighbor: Vector2i in HexCoord.neighbors(unit_coord):
		if validate_move_unit(state, unit.owner_id, unit_coord, neighbor).ok:
			moves.append(neighbor)
	return moves


func get_legal_attacks(state: MatchState, unit_coord: Vector2i) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	var unit: UnitState = state.get_unit_at(unit_coord)
	if unit == null or unit.owner_id != state.active_nation_id or unit.has_acted or state.match_over:
		return targets

	for neighbor: Vector2i in HexCoord.neighbors(unit_coord):
		if validate_attack_unit(state, unit.owner_id, unit_coord, neighbor).ok:
			targets.append(neighbor)
	return targets


func end_turn(state: MatchState) -> ActionResult:
	if state.match_over:
		return ActionResult.fail("Match is already over.")

	var events: Array[Dictionary] = []

	if state.active_nation_id == MatchState.NATION_PLAYER:
		state.active_nation_id = MatchState.NATION_RIVAL
		# Both nations start Round 1 with starting_production; income begins on Round 2.
		var grant_income: bool = state.round_number > 1
		var income: int = _begin_nation_turn(state, MatchState.NATION_RIVAL, grant_income)
		events.append({
			"type": "turn_started",
			"nation_id": MatchState.NATION_RIVAL,
			"round": state.round_number,
			"income": income,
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
	var player_income: int = _begin_nation_turn(state, MatchState.NATION_PLAYER, true)
	events.append({
		"type": "turn_started",
		"nation_id": MatchState.NATION_PLAYER,
		"round": state.round_number,
		"income": player_income,
	})
	return ActionResult.succeed(events)


func _begin_nation_turn(state: MatchState, nation_id: int, grant_income: bool) -> int:
	var nation: NationState = state.get_nation(nation_id)
	var income: int = 0
	if grant_income:
		income = state.get_income_per_turn(nation_id)
		nation.production += income
	nation.econ_actions_used = 0

	for unit: UnitState in state.get_nation_units(nation_id):
		unit.has_acted = false

	return income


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
	if nation.econ_actions_used >= state.tuning.econ_actions_per_turn:
		return ActionResult.fail("Economic action already used this turn.")
	if nation.production < cost:
		return ActionResult.fail("Need %d Production (have %d)." % [cost, nation.production])
	return ActionResult.succeed()


func _is_adjacent_to_nation(state: MatchState, nation_id: int, coord: Vector2i) -> bool:
	for neighbor: Vector2i in HexCoord.neighbors(coord):
		var neighbor_tile: TileState = state.get_tile(neighbor)
		if neighbor_tile != null and neighbor_tile.owner_id == nation_id:
			return true
	return false
