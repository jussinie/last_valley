class_name MatchState
extends RefCounted

const NATION_NONE: int = 0
const NATION_PLAYER: int = 1
const NATION_RIVAL: int = 2

enum AIDifficulty {
	NORMAL,
	DIFFICULT,
	HELL,
}

var tuning: GameTuning = null
var ai_difficulty: AIDifficulty = AIDifficulty.NORMAL
var map_width: int = 0
var map_height: int = 0
var tiles: Dictionary = {} # Vector2i -> TileState
var tile_coords: Array[Vector2i] = []
var nations: Dictionary = {} # int -> NationState
var units: Dictionary = {} # int -> UnitState
var next_unit_id: int = 1

var round_number: int = 1
var active_nation_id: int = NATION_PLAYER

var landmark_coord: Vector2i = Vector2i.ZERO
var has_landmark: bool = false
var landmark_holder_id: int = NATION_NONE
var landmark_hold_rounds: int = 0

var winner_id: int = NATION_NONE
var match_over: bool = false

var last_rival_events: Array[String] = []
var last_rival_coords: Array[Vector2i] = []


func get_tile(coord: Vector2i) -> TileState:
	if not tiles.has(coord):
		return null
	return tiles[coord] as TileState


func get_nation(nation_id: int) -> NationState:
	if not nations.has(nation_id):
		return null
	return nations[nation_id] as NationState


func get_nation_name(nation_id: int) -> String:
	if nation_id == NATION_NONE:
		return "Unowned"
	var nation: NationState = get_nation(nation_id)
	if nation == null:
		return "Unknown"
	return nation.name


func get_unit(unit_id: int) -> UnitState:
	if not units.has(unit_id):
		return null
	return units[unit_id] as UnitState


func get_unit_at(coord: Vector2i) -> UnitState:
	var tile: TileState = get_tile(coord)
	if tile == null or tile.unit_id == -1:
		return null
	return get_unit(tile.unit_id)


func get_nation_units(nation_id: int) -> Array[UnitState]:
	var result: Array[UnitState] = []
	for unit_id_variant: Variant in units.keys():
		var unit_id: int = unit_id_variant as int
		var unit: UnitState = units[unit_id] as UnitState
		if unit.owner_id == nation_id:
			result.append(unit)
	return result


func count_nation_buildings(nation_id: int, building_type: TileState.Building, include_under_construction: bool = false) -> int:
	var count: int = 0
	for coord: Vector2i in tile_coords:
		var tile: TileState = tiles[coord] as TileState
		if tile.owner_id == nation_id and tile.building == building_type:
			if include_under_construction or tile.is_building_active():
				count += 1
	return count


func count_nation_mines(nation_id: int, include_under_construction: bool = false) -> int:
	return count_nation_buildings(nation_id, TileState.Building.MINE, include_under_construction)


func count_nation_farms(nation_id: int, include_under_construction: bool = false) -> int:
	return count_nation_buildings(nation_id, TileState.Building.FARM, include_under_construction)


func count_nation_watchtowers(nation_id: int, include_under_construction: bool = false) -> int:
	return count_nation_buildings(nation_id, TileState.Building.WATCHTOWER, include_under_construction)


func get_capital_tier_name(tier: int) -> String:
	match tier:
		1:
			return "Settlement"
		2:
			return "Keep"
		3:
			return "Citadel"
	return "Tier %d" % tier


func get_capital_prod_per_turn(nation_id: int) -> int:
	if tuning == null:
		return 0
	var nation: NationState = get_nation(nation_id)
	if nation == null:
		return tuning.capital_prod_per_turn
	match nation.capital_tier:
		2:
			return tuning.capital_t2_prod_per_turn
		3:
			return tuning.capital_t3_prod_per_turn
		_:
			return tuning.capital_prod_per_turn


func get_capital_food_per_turn(nation_id: int) -> int:
	if tuning == null:
		return 0
	var nation: NationState = get_nation(nation_id)
	if nation == null:
		return tuning.capital_food_per_turn
	match nation.capital_tier:
		2:
			return tuning.capital_t2_food_per_turn
		3:
			return tuning.capital_t3_food_per_turn
		_:
			return tuning.capital_food_per_turn


func get_effective_build_turns(nation_id: int, building_type: TileState.Building) -> int:
	if tuning == null:
		return 1
	var base_turns: int = 1
	match building_type:
		TileState.Building.FARM:
			base_turns = tuning.build_farm_turns
		TileState.Building.MINE:
			base_turns = tuning.build_mine_turns
		TileState.Building.WATCHTOWER:
			base_turns = tuning.build_watchtower_turns
		_:
			return 0
	var nation: NationState = get_nation(nation_id)
	if nation != null and nation.capital_tier >= 3:
		base_turns = maxi(base_turns - tuning.capital_t3_build_time_reduction_turns, 1)
	return maxi(base_turns, 1)


func get_capital_army_cap_bonus(nation_id: int) -> int:
	if tuning == null:
		return 0
	var nation: NationState = get_nation(nation_id)
	if nation == null:
		return 0
	match nation.capital_tier:
		2:
			return tuning.capital_t2_army_cap_bonus
		3:
			return tuning.capital_t3_army_cap_bonus
		_:
			return 0


func get_farm_yield_for_terrain(terrain: TileState.Terrain) -> int:
	if tuning == null:
		return 0
	match terrain:
		TileState.Terrain.PLAINS:
			return tuning.farm_food_plains
		TileState.Terrain.FOREST:
			return tuning.farm_food_forest
		TileState.Terrain.HILLS:
			return tuning.farm_food_hills
	return 0


func get_mine_yield_for_terrain(terrain: TileState.Terrain) -> int:
	if tuning == null:
		return 0
	match terrain:
		TileState.Terrain.HILLS:
			return tuning.mine_prod_hills
		TileState.Terrain.PLAINS:
			return tuning.mine_prod_plains
		TileState.Terrain.FOREST:
			return tuning.mine_prod_forest
	return 0


func get_building_yield_for_tile(tile: TileState, building_type: TileState.Building) -> int:
	if tile == null or tuning == null:
		return 0
	match building_type:
		TileState.Building.FARM:
			return get_farm_yield_for_terrain(tile.terrain)
		TileState.Building.MINE:
			return get_mine_yield_for_terrain(tile.terrain)
		TileState.Building.WATCHTOWER:
			return tuning.watchtower_defense_bonus
	return 0


func get_mines_prod_per_turn(nation_id: int) -> int:
	var total: int = 0
	for coord: Vector2i in tile_coords:
		var tile: TileState = tiles[coord] as TileState
		if tile.owner_id == nation_id and tile.building == TileState.Building.MINE and tile.is_building_active():
			total += get_mine_yield_for_terrain(tile.terrain)
	return total


func get_farms_food_per_turn(nation_id: int) -> int:
	var total: int = 0
	for coord: Vector2i in tile_coords:
		var tile: TileState = tiles[coord] as TileState
		if tile.owner_id == nation_id and tile.building == TileState.Building.FARM and tile.is_building_active():
			total += get_farm_yield_for_terrain(tile.terrain)
	return total


static func get_difficulty_name(difficulty: AIDifficulty) -> String:
	match difficulty:
		AIDifficulty.NORMAL:
			return "Normal"
		AIDifficulty.DIFFICULT:
			return "Difficult"
		AIDifficulty.HELL:
			return "Hell"
	return "Normal"


func get_difficulty_prod_bonus(nation_id: int) -> int:
	if tuning == null:
		return 0
	if nation_id == NATION_RIVAL and ai_difficulty == AIDifficulty.HELL:
		return tuning.hell_rival_prod_per_turn_bonus
	return 0


func get_income_per_turn(nation_id: int) -> int:
	if tuning == null:
		return 0
	return (
		get_capital_prod_per_turn(nation_id)
		+ get_mines_prod_per_turn(nation_id)
		+ get_difficulty_prod_bonus(nation_id)
	)


func get_food_income_per_turn(nation_id: int) -> int:
	if tuning == null:
		return 0
	return get_capital_food_per_turn(nation_id) + get_farms_food_per_turn(nation_id)


func get_army_count(nation_id: int) -> int:
	return get_nation_units(nation_id).size()


func count_nation_units_of_type(nation_id: int, unit_type: UnitState.UnitType) -> int:
	var count: int = 0
	for unit: UnitState in get_nation_units(nation_id):
		if unit.unit_type == unit_type:
			count += 1
	return count


func get_army_capacity(nation_id: int) -> int:
	if tuning == null:
		return 0
	var nation: NationState = get_nation(nation_id)
	if nation == null:
		return 0
	return nation.population * tuning.army_cap_per_population + get_capital_army_cap_bonus(nation_id)


func get_terrain_defense_bonus(terrain: TileState.Terrain) -> int:
	if tuning == null:
		return 0
	match terrain:
		TileState.Terrain.PLAINS:
			return tuning.plains_defense_bonus
		TileState.Terrain.FOREST:
			return tuning.forest_defense_bonus
		TileState.Terrain.HILLS:
			return tuning.hills_defense_bonus
	return 0


func get_tile_defense_bonus(coord: Vector2i) -> int:
	var tile: TileState = get_tile(coord)
	if tile == null or tuning == null:
		return 0
	var bonus: int = get_terrain_defense_bonus(tile.terrain)
	if tile.building == TileState.Building.WATCHTOWER and tile.is_building_active():
		bonus += tuning.watchtower_defense_bonus
	return bonus


func get_landmark_occupant_id() -> int:
	if not has_landmark:
		return NATION_NONE
	var unit: UnitState = get_unit_at(landmark_coord)
	if unit == null:
		return NATION_NONE
	return unit.owner_id
