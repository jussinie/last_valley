class_name GameTuning
extends Resource

## Centralized gameplay tuning parameters for The Last Valley MVP.
## Edit values in res://src/config/default_tuning.tres via the Godot Inspector.

@export_group("Economy")
@export var starting_production: int = 5
@export var capital_prod_per_turn: int = 3
@export var mine_prod_per_turn: int = 2
@export var claim_tile_cost_prod: int = 2
@export var build_mine_cost_prod: int = 4
@export var build_farm_cost_prod: int = 3
@export var build_watchtower_cost_prod: int = 3
@export var recruit_soldier_cost_prod: int = 5
@export var recruit_archer_cost_prod: int = 5
@export var recruit_raider_cost_prod: int = 4
@export var econ_actions_per_turn: int = 1

@export_group("Food & Population")
@export var starting_food: int = 0
@export var capital_food_per_turn: int = 2
@export var farm_food_per_turn: int = 2
@export var starting_population: int = 2
@export var food_per_pop_growth: int = 6
@export var army_cap_per_population: int = 1

@export_group("Combat & Units")
@export var soldier_max_hp: int = 10
@export var soldier_attack_damage: int = 4
@export var soldier_retaliation_damage: int = 2
@export var soldier_move_range_hexes: int = 1
@export var soldier_attack_range_hexes: int = 1
@export var archer_max_hp: int = 7
@export var archer_attack_damage: int = 4
@export var archer_retaliation_damage: int = 1
@export var archer_move_range_hexes: int = 1
@export var archer_attack_range_hexes: int = 2
@export var raider_max_hp: int = 7
@export var raider_attack_damage: int = 3
@export var raider_retaliation_damage: int = 2
@export var raider_move_range_hexes: int = 2
@export var raider_attack_range_hexes: int = 1
@export var min_combat_damage: int = 1
@export var plains_defense_bonus: int = 0
@export var forest_defense_bonus: int = 1
@export var hills_defense_bonus: int = 2
@export var watchtower_defense_bonus: int = 1

@export_group("Victory")
@export var landmark_hold_rounds: int = 5
