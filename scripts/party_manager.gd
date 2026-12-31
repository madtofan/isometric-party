class_name PartyManager
extends Node3D
## Owns party selection (keys 1-4) and click-to-move orders for the active unit.

const UNIT_ACTION_PREFIX: String = "select_unit_"
## Physics layer of the ground StaticBody3D that click raycasts may hit.
const GROUND_COLLISION_MASK: int = 1
const CLICK_RAY_LENGTH: float = 200.0

var _units: Array[Unit] = []
var _active_index: int = -1

@onready var _camera: Camera3D = %Camera3D
@onready var _units_root: Node3D = %Units


func _ready() -> void:
	_units = _collect_units()
	if _units.is_empty():
		push_error("PartyManager: expected at least one Unit under %Units.")
		return
	select_unit(0)


func _unhandled_input(event: InputEvent) -> void:
	for index in _units.size():
		var action: StringName = StringName("%s%d" % [UNIT_ACTION_PREFIX, index + 1])
		if event.is_action_pressed(action):
			select_unit(index)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if _command_active_unit(mouse_event.position):
				get_viewport().set_input_as_handled()


## Makes the unit at [param index] the only selected party member.
func select_unit(index: int) -> void:
	if index < 0 or index >= _units.size():
		return
	for unit_index in _units.size():
		_units[unit_index].set_selected(unit_index == index)
	_active_index = index


## Returns the currently selected unit, or null when the party is empty.
func get_active_unit() -> Unit:
	if _active_index < 0 or _active_index >= _units.size():
		return null
	return _units[_active_index]


## Returns the index of the currently selected unit, or -1 when none is selected.
func get_active_index() -> int:
	return _active_index


func _collect_units() -> Array[Unit]:
	var units: Array[Unit] = []
	for child in _units_root.get_children():
		if child is Unit:
			var unit: Unit = child as Unit
			units.append(unit)
	units.sort_custom(_sort_units_by_name)
	return units


func _sort_units_by_name(first: Unit, second: Unit) -> bool:
	return first.name.naturalnocasecmp_to(second.name) < 0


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
