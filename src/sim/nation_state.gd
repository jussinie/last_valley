class_name NationState
extends RefCounted

var id: int = 0
var name: String = ""
var is_ai: bool = false
var capital_coord: Vector2i = Vector2i.ZERO
var production: int = 0
var food: int = 0
var population: int = 2
var econ_actions_used: int = 0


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
	production = p_starting_production
	food = p_starting_food
	population = p_starting_population
	econ_actions_used = 0
