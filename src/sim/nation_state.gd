class_name NationState
extends RefCounted

var id: int = 0
var name: String = ""
var is_ai: bool = false
var capital_coord: Vector2i = Vector2i.ZERO
var capital_tier: int = 1
var capital_upgrade_turns_remaining: int = 0
var production: int = 0
var food: int = 0
var population: int = 2


func _init(
	p_id: int = 0,
	p_name: String = "",
	p_is_ai: bool = false,
	p_capital_coord: Vector2i = Vector2i.ZERO,
	p_starting_production: int = 0,
	p_starting_food: int = 0,
	p_starting_population: int = 2
) -> void:
	id = p_id
	name = p_name
	is_ai = p_is_ai
	capital_coord = p_capital_coord
	capital_tier = 1
	capital_upgrade_turns_remaining = 0
	production = p_starting_production
	food = p_starting_food
	population = p_starting_population


func is_capital_upgrading() -> bool:
	return capital_upgrade_turns_remaining > 0
