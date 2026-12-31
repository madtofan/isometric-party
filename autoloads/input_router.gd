extends Node
## Adaptive Input Router: turns keyboard, mouse, gamepad, and touch events into
## high-level signals and tracks which input mode is currently active.
##
## Gameplay scripts never inspect raw hardware events; they connect to the
## signals exposed here instead.

signal input_mode_changed(mode: InputMode)
signal unit_selected(index: int)
signal world_point_commanded(screen_pos: Vector2)
signal directional_move(dir: Vector2)
signal party_regroup_requested

enum InputMode { DESKTOP, GAMEPAD, TOUCH }

const DEFAULT_PARTY_SIZE: int = 4
const SELECT_ACTION_PREFIX: String = "select_unit_"
const CYCLE_NEXT_ACTION: StringName = &"cycle_unit_next"
const CYCLE_PREV_ACTION: StringName = &"cycle_unit_prev"
const PARTY_REGROUP_ACTION: StringName = &"party_regroup"
const MOVE_X_ACTION: StringName = &"move_x"
const MOVE_Y_ACTION: StringName = &"move_y"
const DIRECTION_EPSILON_SQUARED: float = 0.0001
## CanvasLayers at or above this layer are treated as debug/test overlays that
## must not steal world commands from the gameplay view.
const DEBUG_OVERLAY_LAYER_THRESHOLD: int = 100

var input_mode: InputMode = InputMode.DESKTOP
## Read-only alias for [member input_mode].
var current_mode: InputMode:
	get:
		return input_mode

var _party_size: int = DEFAULT_PARTY_SIZE
var _active_index: int = 0
var _stick_x: float = 0.0
var _stick_y: float = 0.0
var _last_direction: Vector2 = Vector2.ZERO


func _input(event: InputEvent) -> void:
	if handle_event(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# Fallback for events dispatched directly to _unhandled_input (e.g. by tests).
	# Real gameplay events are already consumed in _input().
	handle_event(event)


## Processes one input event, emitting the matching high-level signals.
## Returns true when the event was consumed as a gameplay command.
func handle_event(event: InputEvent) -> bool:
	_update_mode_from_event(event)
	_handle_stick_motion(event)
	if _handle_regroup_event(event):
		return true
	if _handle_selection_event(event):
		return true
	return _handle_pointer_command(event)


## Updates the party size used when cycling units.
func set_party_size(size: int) -> void:
	_party_size = maxi(size, 0)
	if _party_size == 0:
		_active_index = 0
	else:
		_active_index = clampi(_active_index, 0, _party_size - 1)


## Configures both the party size and the currently selected index.
func configure_party(size: int, active_index: int = 0) -> void:
	_party_size = maxi(size, 0)
	if _party_size == 0:
		_active_index = 0
	else:
		_active_index = clampi(active_index, 0, _party_size - 1)


## Syncs the router with the active unit without emitting [signal unit_selected].
func set_active_index(index: int) -> void:
	if _party_size <= 0:
		_active_index = 0
		return
	_active_index = clampi(index, 0, _party_size - 1)


## Returns the index the router will cycle from.
func get_active_index() -> int:
	return _active_index


## Returns the current input mode.
func get_input_mode() -> InputMode:
	return input_mode


## Requests selection of [param index] and emits [signal unit_selected].
func request_unit_selection(index: int) -> void:
	if _party_size <= 0 or index < 0 or index >= _party_size:
		return
	_active_index = index
	unit_selected.emit(index)


## Alias for [method request_unit_selection].
func select_unit(index: int) -> void:
	request_unit_selection(index)


## Requests an explicit party regroup/disengage and emits [signal party_regroup_requested].
func request_party_regroup() -> void:
	party_regroup_requested.emit()


func _handle_regroup_event(event: InputEvent) -> bool:
	if event is InputEventKey and (event as InputEventKey).echo:
		return false
	if event.is_action_pressed(PARTY_REGROUP_ACTION):
		request_party_regroup()
		return true
	return false


func _handle_selection_event(event: InputEvent) -> bool:
	if event is InputEventKey and (event as InputEventKey).echo:
		return false
	for index: int in _party_size:
		var action: StringName = StringName("%s%d" % [SELECT_ACTION_PREFIX, index + 1])
		if event.is_action_pressed(action):
			request_unit_selection(index)
			return true
	if event.is_action_pressed(CYCLE_NEXT_ACTION):
		_cycle_selection(1)
		return true
	if event.is_action_pressed(CYCLE_PREV_ACTION):
		_cycle_selection(-1)
		return true
	return false


func _cycle_selection(step: int) -> void:
	if _party_size <= 0:
		return
	var next_index: int = wrapi(_active_index + step, 0, _party_size)
	request_unit_selection(next_index)


func _handle_stick_motion(event: InputEvent) -> void:
	if not (event is InputEventJoypadMotion):
		return
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	match motion.axis:
		JOY_AXIS_LEFT_X:
			_stick_x = clampf(motion.axis_value, -1.0, 1.0)
		JOY_AXIS_LEFT_Y:
			_stick_y = clampf(motion.axis_value, -1.0, 1.0)
		_:
			return
	_emit_directional_if_changed()


func _emit_directional_if_changed() -> void:
	var raw: Vector2 = Vector2(_stick_x, _stick_y)
	var deadzone: float = InputMap.action_get_deadzone(MOVE_X_ACTION)
	var direction: Vector2 = Vector2.ZERO
	if raw.length() > deadzone:
		direction = raw.limit_length(1.0)
	if direction.distance_squared_to(_last_direction) <= DIRECTION_EPSILON_SQUARED:
		return
	_last_direction = direction
	directional_move.emit(direction)


func _handle_pointer_command(event: InputEvent) -> bool:
	var pointer_position: Vector2 = Vector2.ZERO
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.device == InputEvent.DEVICE_ID_EMULATION:
			return false
		if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
			return false
		pointer_position = mouse_event.position
	elif event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if not touch_event.pressed:
			return false
		pointer_position = touch_event.position
	else:
		return false
	if _is_pointer_over_ui(pointer_position):
		return false
	world_point_commanded.emit(pointer_position)
	return true


func _update_mode_from_event(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_set_input_mode(InputMode.TOUCH)
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_set_input_mode(InputMode.GAMEPAD)
	elif event is InputEventKey:
		_set_input_mode(InputMode.DESKTOP)
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			_set_input_mode(InputMode.TOUCH)
		else:
			_set_input_mode(InputMode.DESKTOP)


func _set_input_mode(mode: InputMode) -> void:
	if mode == input_mode:
		return
	input_mode = mode
	input_mode_changed.emit(mode)


func _is_pointer_over_ui(screen_position: Vector2) -> bool:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return false
	return _subtree_has_blocking_control(viewport, screen_position, 0)


func _subtree_has_blocking_control(
	node: Node, screen_position: Vector2, canvas_layer: int
) -> bool:
	var layer: int = canvas_layer
	if node is CanvasLayer:
		layer = (node as CanvasLayer).layer
		if layer >= DEBUG_OVERLAY_LAYER_THRESHOLD:
			return false
	if node is Control:
		var control: Control = node as Control
		if not control.is_visible_in_tree():
			return false
		if control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			if control.get_global_rect().has_point(screen_position):
				return true
	for child: Node in node.get_children():
		if _subtree_has_blocking_control(child, screen_position, layer):
			return true
	return false
