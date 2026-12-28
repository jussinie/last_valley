class_name RivalAI
extends RefCounted

## Rival AI nation controller (Iteration 2).
## Executes all economic, movement, and combat actions exclusively through
## MatchRules so it obeys identical costs, army capacity, action limits,
## and combat rules as the human player.


func execute_turn(state: MatchState, rules: MatchRules) -> Array[String]:
	var log_entries: Array[String] = []
	var touched_coords: Array[Vector2i] = []

	if state.match_over or state.active_nation_id != MatchState.NATION_RIVAL:
		return log_entries

	# 1. Try best economic action before movement (e.g., recruiting if capital is open).
	_try_best_economic_action(state, rules, log_entries, touched_coords)

	# 2. Act with existing rival soldiers (closest to landmark first so units
	#    ahead clear space for units behind, including freeing the capital).
	var unit_ids: Array[int] = _sorted_unit_ids_toward_landmark(state, MatchState.NATION_RIVAL)
	for unit_id: int in unit_ids:
		var unit: UnitState = state.get_unit(unit_id)
		if unit == null or unit.has_acted:
			continue
		_act_with_unit(state, rules, unit, log_entries, touched_coords)

	# 3. If economic action is still available (e.g., capital was freed by movement),
	#    evaluate economic options again.
	_try_best_economic_action(state, rules, log_entries, touched_coords)

	if log_entries.is_empty():
		log_entries.append("Rival held position (saving Production).")

	state.last_rival_events = log_entries
	state.last_rival_coords = touched_coords
	return log_entries


func _try_best_economic_action(
	state: MatchState,
	rules: MatchRules,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival == null or rival.econ_actions_used >= state.tuning.econ_actions_per_turn:
		return

	var rival_army: int = state.get_army_count(MatchState.NATION_RIVAL)
	var army_cap: int = state.get_army_capacity(MatchState.NATION_RIVAL)
	var player_army: int = state.get_army_count(MatchState.NATION_PLAYER)
	var farm_count: int = state.count_nation_farms(MatchState.NATION_RIVAL)
	var mine_count: int = state.count_nation_mines(MatchState.NATION_RIVAL)
	var tower_count: int = state.count_nation_watchtowers(MatchState.NATION_RIVAL)
	var empty_owned_tiles: int = _count_empty_buildable_tiles(state, MatchState.NATION_RIVAL)
	var player_on_landmark: bool = state.get_landmark_occupant_id() == MatchState.NATION_PLAYER

	var best_action: Dictionary = {}
	var best_score: int = 0

	# Candidate A: Recruit Soldier, Archer, or Raider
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

	# Candidate B: Build Farm, Mine, or Watchtower on owned tiles
	for coord: Vector2i in state.tile_coords:
		var tile: TileState = state.tiles[coord] as TileState
		if tile.owner_id != MatchState.NATION_RIVAL:
			continue

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.FARM).ok:
			var f_score: int = 28
			if rival_army >= army_cap:
				f_score += 55
			elif rival_army >= army_cap - 1 and farm_count == 0:
				f_score += 30
			if farm_count < 2:
				f_score += 10
			f_score += mini(HexCoord.distance(coord, state.landmark_coord), 4) * 2
			if _is_better_action(f_score, coord, best_score, best_action):
				best_score = f_score
				best_action = {"kind": "build", "building": TileState.Building.FARM, "coord": coord}

		if rules.validate_build_improvement(state, MatchState.NATION_RIVAL, coord, TileState.Building.MINE).ok:
			var m_score: int = 34
			if mine_count == 0:
				m_score += 24
			elif mine_count == 1:
				m_score += 10
			if state.get_income_per_turn(MatchState.NATION_RIVAL) < 7:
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

	# Candidate C: Claim an adjacent unowned tile
	for coord: Vector2i in state.tile_coords:
		if not rules.validate_claim_tile(state, MatchState.NATION_RIVAL, coord).ok:
			continue
		var tile: TileState = state.tiles[coord] as TileState
		var dist_lm: int = HexCoord.distance(coord, state.landmark_coord)
		var c_score: int = 20 + maxi(5 - dist_lm, 0) * 5
		if empty_owned_tiles == 0:
			c_score += 35
		if tile.terrain == TileState.Terrain.HILLS:
			c_score += 8
		elif tile.terrain == TileState.Terrain.FOREST:
			c_score += 5
		if _is_better_action(c_score, coord, best_score, best_action):
			best_score = c_score
			best_action = {"kind": "claim", "coord": coord}

	if best_action.is_empty():
		return

	var kind: String = best_action["kind"] as String
	var target_coord: Vector2i = best_action["coord"] as Vector2i
	match kind:
		"recruit":
			var u_type: UnitState.UnitType = best_action["unit_type"] as UnitState.UnitType
			var res: ActionResult = rules.execute_recruit_unit(state, MatchState.NATION_RIVAL, u_type)
			if res.ok:
				log_entries.append(
					"Recruited %s at %s." % [rules.get_unit_name(u_type), HexCoord.format_offset(target_coord)]
				)
				_record_coord(touched_coords, target_coord)
		"build":
			var b_type: TileState.Building = best_action["building"] as TileState.Building
			var res: ActionResult = rules.execute_build_improvement(
				state,
				MatchState.NATION_RIVAL,
				target_coord,
				b_type
			)
			if res.ok:
				log_entries.append(
					"Built %s at %s." % [rules.get_building_name(b_type), HexCoord.format_offset(target_coord)]
				)
				_record_coord(touched_coords, target_coord)
		"claim":
			var res: ActionResult = rules.execute_claim_tile(state, MatchState.NATION_RIVAL, target_coord)
			if res.ok:
				log_entries.append("Claimed %s." % HexCoord.format_offset(target_coord))
				_record_coord(touched_coords, target_coord)


func _act_with_unit(
	state: MatchState,
	rules: MatchRules,
	unit: UnitState,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	# Priority A: Evaluate legal attacks using shared combat preview.
	var attack_targets: Array[Vector2i] = rules.get_legal_attacks(state, unit.coord)
	if not attack_targets.is_empty():
		var best_attack: Dictionary = _pick_best_attack(state, rules, unit, attack_targets)
		if best_attack.get("should_attack", false) as bool:
			var target_coord: Vector2i = best_attack["coord"] as Vector2i
			var atk_res: ActionResult = rules.execute_attack_unit(
				state,
				MatchState.NATION_RIVAL,
				unit.coord,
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
			return

	# Priority B: If already holding the central landmark, stay put.
	if state.has_landmark and unit.coord == state.landmark_coord:
		return

	# Priority C: Move tactically toward landmark (or defending threat), valuing defensive terrain.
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

		# Archers prefer firing from 2 hexes away rather than stepping right into melee.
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
		var from_coord: Vector2i = unit.coord
		var move_res: ActionResult = rules.execute_move_unit(
			state,
			MatchState.NATION_RIVAL,
			from_coord,
			best_move
		)
		if move_res.ok:
			log_entries.append(
				"Moved %s %s -> %s." % [
					unit.unit_type_label(),
					HexCoord.format_offset(from_coord),
					HexCoord.format_offset(best_move),
				]
			)
			_record_coord(touched_coords, best_move)


func _pick_best_attack(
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


func _pick_movement_goal(state: MatchState, _unit: UnitState) -> Vector2i:
	var rival: NationState = state.get_nation(MatchState.NATION_RIVAL)
	if rival != null:
		# Defend threatened capital area if a player unit is right next to Rival capital.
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


func _is_adjacent_to_enemy(state: MatchState, coord: Vector2i, enemy_nation_id: int) -> bool:
	for neighbor: Vector2i in HexCoord.neighbors(coord):
		var u: UnitState = state.get_unit_at(neighbor)
		if u != null and u.owner_id == enemy_nation_id:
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


func _coord_less(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


func _record_coord(list: Array[Vector2i], coord: Vector2i) -> void:
	if not list.has(coord):
		list.append(coord)
