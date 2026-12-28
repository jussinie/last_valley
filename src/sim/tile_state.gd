class_name TileState
extends RefCounted

enum Terrain {
	PLAINS,
	FOREST,
	HILLS,
	MOUNTAIN,
}

enum Feature {
	NONE,
	CAPITAL,
	LANDMARK,
}

enum Building {
	NONE,
	FARM,
	MINE,
	WATCHTOWER,
}

var coord: Vector2i = Vector2i.ZERO
var offset_coord: Vector2i = Vector2i.ZERO
var terrain: Terrain = Terrain.PLAINS
var feature: Feature = Feature.NONE
var owner_id: int = 0
var building: Building = Building.NONE
var construction_turns_remaining: int = 0
var unit_id: int = -1


func _init(
	p_coord: Vector2i = Vector2i.ZERO,
	p_offset: Vector2i = Vector2i.ZERO,
	p_terrain: Terrain = Terrain.PLAINS,
	p_feature: Feature = Feature.NONE,
	p_owner_id: int = 0
) -> void:
	coord = p_coord
	offset_coord = p_offset
	terrain = p_terrain
	feature = p_feature
	owner_id = p_owner_id


func is_passable() -> bool:
	return terrain != Terrain.MOUNTAIN


func has_unit() -> bool:
	return unit_id != -1


func is_under_construction() -> bool:
	return building != Building.NONE and construction_turns_remaining > 0


func is_building_active() -> bool:
	return building != Building.NONE and construction_turns_remaining <= 0


func terrain_label() -> String:
	match terrain:
		Terrain.PLAINS:
			return "Plains"
		Terrain.FOREST:
			return "Forest"
		Terrain.HILLS:
			return "Hills"
		Terrain.MOUNTAIN:
			return "Mountain (Impassable)"
	return "Unknown"


func feature_label() -> String:
	match feature:
		Feature.NONE:
			return "None"
		Feature.CAPITAL:
			return "Capital"
		Feature.LANDMARK:
			return "Central Landmark"
	return "Unknown"


func building_label() -> String:
	match building:
		Building.NONE:
			return "None"
		Building.FARM:
			return "Farm"
		Building.MINE:
			return "Mine"
		Building.WATCHTOWER:
			return "Watchtower"
	return "Unknown"
