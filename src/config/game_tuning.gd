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
@export var recruit_soldier_cost_prod: int = 5
@export var econ_actions_per_turn: int = 1

@export_group("Combat & Units")
@export var soldier_max_hp: int = 10
@export var soldier_attack_damage: int = 4
@export var soldier_move_range_hexes: int = 1

@export_group("Victory")
@export var landmark_hold_rounds: int = 5
