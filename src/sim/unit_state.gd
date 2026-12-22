class_name UnitState
extends RefCounted

var id: int = -1
var owner_id: int = 0
var coord: Vector2i = Vector2i.ZERO
var hp: int = 1
var max_hp: int = 1
var has_acted: bool = false


func _init(
	p_id: int = -1,
	p_owner_id: int = 0,
	p_coord: Vector2i = Vector2i.ZERO,
	p_max_hp: int = 10
) -> void:
	id = p_id
	owner_id = p_owner_id
	coord = p_coord
	max_hp = p_max_hp
	hp = p_max_hp
	has_acted = false
