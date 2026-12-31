class_name PartyManager
extends Node3D
## Owns party selection, click/touch move orders, and direct gamepad movement
## for the active unit. All input arrives through the InputRouter autoload.

signal active_unit_changed(index: int)

## Physics layer of the ground StaticBody3D that click raycasts may hit.
const GROUND_COLLISION_MASK: int = 1
const CLICK_RAY_LENGTH: float = 200.0
const PARTY_GROUP: StringName = &"party_manager"

var _units: Array[Unit] = []
var _active_index: int = -1
var _direct_input: Vector2 = Vector2.ZERO

@onready var _camera: Camera3D = %Camera3D
@onready var _units_root: Node3D = %Units


func _enter_tree() -> void:
	add_to_group(PARTY_GROUP)


func _ready() -> void:
	_units = _collect_units()
	if _units.is_empty():
		push_error("PartyManager: expected at least one Unit under %Units.")
		return
	_connect_input_router()
	InputRouter.configure_party(_units.size(), 0)
	select_unit(0)


func _unhandled_input(event: InputEvent) -> void:
	# InputRouter also listens in _input(); this keeps direct event dispatch
	# (and tests calling _unhandled_input) on the same routing path.
	InputRouter.handle_event(event)


## Makes the unit at [param index] the only selected party member.
func select_unit(index: int) -> void:
	if index < 0 or index >= _units.size():
		return
	_active_index = index
	for unit_index: int in _units.size():
		var unit: Unit = _units[unit_index]
		var is_active: bool = unit_index == index
		unit.set_selected(is_active)
		if not is_active:
			unit.set_move_direction(Vector3.ZERO)
	InputRouter.set_active_index(index)
	_apply_direct_input_to_active()
	active_unit_changed.emit(index)


## Returns the currently selected unit, or null when the party is empty.
func get_active_unit() -> Unit:
	if _active_index < 0 or _active_index >= _units.size():
		return null
	return _units[_active_index]


## Returns the index of the currently selected unit, or -1 when none is selected.
func get_active_index() -> int:
	return _active_index


## Returns every party member in slot order.
func get_units() -> Array[Unit]:
	var units_copy: Array[Unit] = []
	units_copy.append_array(_units)
	return units_copy


func _connect_input_router() -> void:
	if not InputRouter.unit_selected.is_connected(_on_unit_selected):
		InputRouter.unit_selected.connect(_on_unit_selected)
	if not InputRouter.world_point_commanded.is_connected(_on_world_point_commanded):
		InputRouter.world_point_commanded.connect(_on_world_point_commanded)
	if not InputRouter.directional_move.is_connected(_on_directional_move):
		InputRouter.directional_move.connect(_on_directional_move)


func _collect_units() -> Array[Unit]:
	var units: Array[Unit] = []
	for child: Node in _units_root.get_children():
		if child is Unit:
			var unit: Unit = child as Unit
			units.append(unit)
	units.sort_custom(_sort_units_by_name)
	return units


func _sort_units_by_name(first: Unit, second: Unit) -> bool:
	return first.name.naturalnocasecmp_to(second.name) < 0


func _on_unit_selected(index: int) -> void:
	select_unit(index)


func _on_world_point_commanded(screen_position: Vector2) -> void:
	_command_active_unit(screen_position)


func _on_directional_move(dir: Vector2) -> void:
	_direct_input = dir
	_apply_direct_input_to_active()


func _apply_direct_input_to_active() -> void:
	var active_unit: Unit = get_active_unit()
	if active_unit == null:
		return
	var world_direction: Vector3 = _screen_to_world_direction(_direct_input)
	active_unit.set_move_direction(world_direction)


func _screen_to_world_direction(screen_direction: Vector2) -> Vector3:
	if screen_direction.length_squared() <= 0.0001:
		return Vector3.ZERO
	var camera_basis: Basis = _camera.global_transform.basis
	var screen_right: Vector3 = Vector3(camera_basis.x.x, 0.0, camera_basis.x.z)
	var screen_up: Vector3 = Vector3(-camera_basis.z.x, 0.0, -camera_basis.z.z)
	if screen_right.length_squared() <= 0.0001 or screen_up.length_squared() <= 0.0001:
		return Vector3(screen_direction.x, 0.0, screen_direction.y)
	screen_right = screen_right.normalized()
	screen_up = screen_up.normalized()
	return screen_right * screen_direction.x - screen_up * screen_direction.y


func _command_active_unit(screen_position: Vector2) -> bool:
	var active_unit: Unit = get_active_unit()
	if active_unit == null:
		return false
	var ray_origin: Vector3 = _camera.project_ray_origin(screen_position)
	var ray_direction: Vector3 = _camera.project_ray_normal(screen_position)
	var ray_end: Vector3 = ray_origin + ray_direction * CLICK_RAY_LENGTH
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		ray_origin, ray_end, GROUND_COLLISION_MASK
	)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var target: Vector3 = hit.position
	active_unit.move_to(target)
	return true
