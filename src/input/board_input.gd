class_name BoardInput
extends Node

## Translates mouse/keyboard input on the board into high-level hex intents.
## Uses _unhandled_input so HUD controls consume clicks before the board.

signal hex_clicked(coord: Vector2i)
signal deselect_requested()

var layout: HexLayout = null
var state: MatchState = null


func configure(p_layout: HexLayout, p_state: MatchState) -> void:
	layout = p_layout
	state = p_state


func set_state(p_state: MatchState) -> void:
	state = p_state


func _unhandled_input(event: InputEvent) -> void:
	if layout == null or state == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			deselect_requested.emit()
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var axial: Vector2i = layout.pixel_to_axial(mb.position)
			if state.tiles.has(axial):
				hex_clicked.emit(axial)
				get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			deselect_requested.emit()
			get_viewport().set_input_as_handled()
