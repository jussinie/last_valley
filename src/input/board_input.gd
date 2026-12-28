class_name BoardInput
extends Node

## Translates mouse/keyboard input on the board into high-level hex intents
## and handles 2D camera pan/zoom controls.
## Uses _unhandled_input so HUD controls consume clicks before the board.

signal hex_clicked(coord: Vector2i)
signal hex_hovered(coord: Vector2i)
signal hex_hover_cleared()
signal deselect_requested()
signal focus_capital_requested()
signal focus_landmark_requested()

const CAMERA_PAN_SPEED: float = 520.0
const CAMERA_MIN_ZOOM: float = 0.65
const CAMERA_MAX_ZOOM: float = 1.45
const CAMERA_ZOOM_STEP: float = 0.12
const DRAG_THRESHOLD_PX: float = 6.0
const HUD_RIGHT_MARGIN_PX: float = 360.0
const HUD_BOTTOM_MARGIN_PX: float = 136.0

var layout: HexLayout = null
var state: MatchState = null
var camera: Camera2D = null
var board_bounds: Rect2 = Rect2()
var input_locked: bool = false

var _has_hover: bool = false
var _hovered_coord: Vector2i = Vector2i.ZERO
var _pan_button_down: bool = false
var _pan_button_index: MouseButton = MOUSE_BUTTON_NONE
var _pan_start_screen: Vector2 = Vector2.ZERO
var _pan_last_screen: Vector2 = Vector2.ZERO
var _pan_dragged: bool = false


func configure(
	p_layout: HexLayout,
	p_state: MatchState,
	p_camera: Camera2D = null,
	p_bounds: Rect2 = Rect2()
) -> void:
	layout = p_layout
	state = p_state
	camera = p_camera
	board_bounds = p_bounds
	_has_hover = false
	_pan_button_down = false
	_pan_dragged = false


func set_state(p_state: MatchState) -> void:
	state = p_state


func set_input_locked(locked: bool) -> void:
	input_locked = locked


func clamp_camera() -> void:
	if camera == null or board_bounds.size == Vector2.ZERO:
		return
	var extra_right: float = HUD_RIGHT_MARGIN_PX / maxf(camera.zoom.x, 0.25)
	var extra_bottom: float = HUD_BOTTOM_MARGIN_PX / maxf(camera.zoom.y, 0.25)
	var min_x: float = board_bounds.position.x
	var max_x: float = board_bounds.end.x + extra_right * 0.65
	var min_y: float = board_bounds.position.y
	var max_y: float = board_bounds.end.y + extra_bottom * 0.65
	camera.position.x = clampf(camera.position.x, min_x, max_x)
	camera.position.y = clampf(camera.position.y, min_y, max_y)


func _process(delta: float) -> void:
	if camera == null:
		return
	var dir: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if dir != Vector2.ZERO:
		var inv_zoom: float = 1.0 / maxf(camera.zoom.x, 0.25)
		camera.position += dir.normalized() * CAMERA_PAN_SPEED * inv_zoom * delta
		clamp_camera()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return screen_pos
	return vp.get_canvas_transform().affine_inverse() * screen_pos


func _unhandled_input(event: InputEvent) -> void:
	if layout == null or state == null:
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _pan_button_down and camera != null:
			var delta_screen: Vector2 = mm.position - _pan_last_screen
			_pan_last_screen = mm.position
			if not _pan_dragged and mm.position.distance_to(_pan_start_screen) >= DRAG_THRESHOLD_PX:
				_pan_dragged = true
			if _pan_dragged:
				camera.position -= delta_screen / maxf(camera.zoom.x, 0.25)
				clamp_camera()
				get_viewport().set_input_as_handled()
				return

		var world_pos: Vector2 = _screen_to_world(mm.position)
		var axial: Vector2i = layout.pixel_to_axial(world_pos)
		if state.tiles.has(axial):
			if not _has_hover or _hovered_coord != axial:
				_has_hover = true
				_hovered_coord = axial
				hex_hovered.emit(axial)
		elif _has_hover:
			_has_hover = false
			hex_hover_cleared.emit()
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton

		# Mouse wheel zoom works even during brief action lock.
		if mb.pressed and camera != null:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				var next_z: float = clampf(camera.zoom.x + CAMERA_ZOOM_STEP, CAMERA_MIN_ZOOM, CAMERA_MAX_ZOOM)
				camera.zoom = Vector2(next_z, next_z)
				clamp_camera()
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				var next_z_out: float = clampf(camera.zoom.x - CAMERA_ZOOM_STEP, CAMERA_MIN_ZOOM, CAMERA_MAX_ZOOM)
				camera.zoom = Vector2(next_z_out, next_z_out)
				clamp_camera()
				get_viewport().set_input_as_handled()
				return

		# Middle-drag or right-drag pans the camera; short right-click deselects.
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_pan_button_down = true
				_pan_button_index = mb.button_index
				_pan_start_screen = mb.position
				_pan_last_screen = mb.position
				_pan_dragged = false
				get_viewport().set_input_as_handled()
				return
			elif _pan_button_down and mb.button_index == _pan_button_index:
				var was_drag: bool = _pan_dragged
				_pan_button_down = false
				_pan_button_index = MOUSE_BUTTON_NONE
				_pan_dragged = false
				if not was_drag and mb.button_index == MOUSE_BUTTON_RIGHT and not input_locked:
					deselect_requested.emit()
				get_viewport().set_input_as_handled()
				return

		if input_locked or not mb.pressed:
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			var world_pos: Vector2 = _screen_to_world(mb.position)
			var axial: Vector2i = layout.pixel_to_axial(world_pos)
			if state.tiles.has(axial):
				hex_clicked.emit(axial)
				get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_ESCAPE and not input_locked:
				deselect_requested.emit()
				get_viewport().set_input_as_handled()
			elif key_ev.keycode == KEY_HOME or key_ev.keycode == KEY_C:
				focus_capital_requested.emit()
				get_viewport().set_input_as_handled()
			elif key_ev.keycode == KEY_L:
				focus_landmark_requested.emit()
				get_viewport().set_input_as_handled()
