class_name UnitState
extends RefCounted

enum UnitType {
	SOLDIER,
	ARCHER,
	RAIDER,
}

var id: int = -1
var owner_id: int = 0
var unit_type: UnitType = UnitType.SOLDIER
var coord: Vector2i = Vector2i.ZERO
var hp: int = 1
var max_hp: int = 1
var has_acted: bool = false
var was_in_combat: bool = false


func _init(
	p_id: int = -1,
	p_owner_id: int = 0,
	p_coord: Vector2i = Vector2i.ZERO,
	p_max_hp: int = 10,
	p_unit_type: UnitType = UnitType.SOLDIER
) -> void:
	id = p_id
	owner_id = p_owner_id
	unit_type = p_unit_type
	coord = p_coord
	max_hp = p_max_hp
	hp = p_max_hp
	has_acted = false
	was_in_combat = false


func unit_type_label() -> String:
	match unit_type:
		UnitType.SOLDIER:
			return "Soldier"
		UnitType.ARCHER:
			return "Archer"
		UnitType.RAIDER:
			return "Raider"
	return "Unit"


func unit_type_short() -> String:
	match unit_type:
		UnitType.SOLDIER:
			return "S"
		UnitType.ARCHER:
			return "A"
		UnitType.RAIDER:
			return "R"
	return "?"
