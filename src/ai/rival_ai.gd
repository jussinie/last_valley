class_name RivalAI
extends RefCounted

## Rival AI nation controller.
## Executes all actions exclusively through MatchRules so it obeys identical
## costs, action limits, movement, and combat rules as the human player.


func execute_turn(state: MatchState, rules: MatchRules) -> Array[String]:
	var log_entries: Array[String] = []
	var touched_coords: Array[Vector2i] = []

	if state.match_over or state.active_nation_id != MatchState.NATION_RIVAL:
		return log_entries

	# 1. Try recruiting at capital first if unoccupied and affordable.
	_try_recruit(state, rules, log_entries, touched_coords)

	# 2. Act with existing rival soldiers (closest to landmark first so units
	#    ahead clear space for units behind, including freeing the capital).
	var unit_ids: Array[int] = _sorted_unit_ids_toward_landmark(state, MatchState.NATION_RIVAL)
	for unit_id: int in unit_ids:
		var unit: UnitState = state.get_unit(unit_id)
		if unit == null or unit.has_acted:
			continue
		_act_with_unit(state, rules, unit, log_entries, touched_coords)

	# 3. If capital was previously occupied and just freed by a moving soldier,
	#    try recruiting now (still obeys 1 economic action/turn via MatchRules).
	_try_recruit(state, rules, log_entries, touched_coords)

	if log_entries.is_empty():
		log_entries.append("Rival held position (saving Production).")

	state.last_rival_events = log_entries
	state.last_rival_coords = touched_coords
	return log_entries


func _try_recruit(
	state: MatchState,
	rules: MatchRules,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	var result: ActionResult = rules.execute_recruit_soldier(state, MatchState.NATION_RIVAL)
	if result.ok and not result.events.is_empty():
		var ev: Dictionary = result.events[0]
		var coord: Vector2i = ev["coord"] as Vector2i
		log_entries.append("Recruited Soldier at %s." % HexCoord.format_offset(coord))
		_record_coord(touched_coords, coord)


func _act_with_unit(
	state: MatchState,
	rules: MatchRules,
	unit: UnitState,
	log_entries: Array[String],
	touched_coords: Array[Vector2i]
) -> void:
	# Priority A: Attack an adjacent enemy soldier (lowest HP first).
	var attack_targets: Array[Vector2i] = rules.get_legal_attacks(state, unit.coord)
	if not attack_targets.is_empty():
		var best_target: Vector2i = _pick_best_attack_target(state, attack_targets)
		var atk_res: ActionResult = rules.execute_attack_unit(
			state,
			MatchState.NATION_RIVAL,
			unit.coord,
			best_target
		)
		if atk_res.ok and not atk_res.events.is_empty():
			var ev: Dictionary = atk_res.events[0]
			var dmg: int = ev["damage"] as int
			var defeated: bool = ev["defeated"] as bool
			var target_label: String = HexCoord.format_offset(best_target)
			if defeated:
				log_entries.append("Attacked Player at %s (-%d HP, defeated)." % [target_label, dmg])
			else:
				var rem: int = ev["remaining_hp"] as int
				log_entries.append("Attacked Player at %s (-%d HP, %d left)." % [target_label, dmg, rem])
			_record_coord(touched_coords, best_target)
		return

	# Priority B: If already holding the central landmark, stay put.
	if state.has_landmark and unit.coord == state.landmark_coord:
		return

	# Priority C: Move 1 hex toward the central landmark.
	var legal_moves: Array[Vector2i] = rules.get_legal_moves(state, unit.coord)
	if legal_moves.is_empty():
		return

	var current_dist: int = HexCoord.distance(unit.coord, state.landmark_coord)
	var rival_nation: NationState = state.get_nation(MatchState.NATION_RIVAL)
	var on_capital: bool = rival_nation != null and unit.coord == rival_nation.capital_coord

	var best_move: Vector2i = legal_moves[0]
	var best_dist: int = HexCoord.distance(best_move, state.landmark_coord)
	for candidate: Vector2i in legal_moves:
		var cand_dist: int = HexCoord.distance(candidate, state.landmark_coord)
		if cand_dist < best_dist or (cand_dist == best_dist and _coord_less(candidate, best_move)):
			best_move = candidate
			best_dist = cand_dist

	# Move if strictly closer, or if stepping off capital at equal distance to allow recruiting.
	if best_dist < current_dist or (on_capital and best_dist <= current_dist):
		var from_coord: Vector2i = unit.coord
		var move_res: ActionResult = rules.execute_move_unit(
			state,
			MatchState.NATION_RIVAL,
			from_coord,
			best_move
		)
		if move_res.ok:
			log_entries.append(
				"Moved Soldier %s -> %s." % [
					HexCoord.format_offset(from_coord),
					HexCoord.format_offset(best_move),
				]
			)
			_record_coord(touched_coords, best_move)


func _pick_best_attack_target(state: MatchState, targets: Array[Vector2i]) -> Vector2i:
	var best: Vector2i = targets[0]
	var best_hp: int = state.get_unit_at(best).hp
	var best_dist: int = HexCoord.distance(best, state.landmark_coord)

	for coord: Vector2i in targets:
		var u: UnitState = state.get_unit_at(coord)
		var dist: int = HexCoord.distance(coord, state.landmark_coord)
		if u.hp < best_hp or (u.hp == best_hp and dist < best_dist):
			best = coord
			best_hp = u.hp
			best_dist = dist
	return best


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
