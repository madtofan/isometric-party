class_name Unit
extends CharacterBody3D
## One party member. Walks to a target on the navigation mesh, shows a
## selection ring while it is the active unit, and can show a debug ring
## matching the unit's detection range.

const MIN_MOVE_DISTANCE_SQUARED: float = 0.0001
const MOVE_SPEED_KEY: String = "unit.move_speed"
const DETECTION_RANGE_KEY: String = "unit.detection_range"
const SHOW_DETECTION_RINGS_KEY: String = "debug.show_detection_rings"

## Color applied to the body capsule material at runtime.
@export var body_color: Color = Color(0.24, 0.55, 0.95)

var _move_speed: float = 0.0
var _detection_range: float = 0.0
var _show_detection_rings: bool = false
var _selected: bool = false
var _has_move_target: bool = false
var _has_direct_input: bool = false
var _direct_direction: Vector3 = Vector3.ZERO

@onready var _body_mesh: MeshInstance3D = %BodyMesh
@onready var _selection_ring: MeshInstance3D = %SelectionRing
@onready var _detection_ring: MeshInstance3D = %DetectionRing
@onready var _navigation_agent: NavigationAgent3D = %NavigationAgent3D


func _ready() -> void:
	_move_speed = TuningRegistry.get_float(MOVE_SPEED_KEY)
	_detection_range = TuningRegistry.get_float(DETECTION_RANGE_KEY)
	_show_detection_rings = TuningRegistry.get_bool(SHOW_DETECTION_RINGS_KEY)
	TuningRegistry.value_changed.connect(_on_tuning_value_changed)
	_apply_body_color()
	_apply_detection_ring()
	_selection_ring.visible = _selected


func _physics_process(_delta: float) -> void:
	if _has_direct_input:
		velocity = _direct_direction * _move_speed
		if velocity.length_squared() > 0.0:
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		return
	if not _has_move_target:
		velocity = Vector3.ZERO
		return
	if _navigation_agent.is_navigation_finished():
		_stop_moving()
		return
	var next_position: Vector3 = _navigation_agent.get_next_path_position()
	var direction: Vector3 = next_position - global_position
	direction.y = 0.0
	if direction.length_squared() < MIN_MOVE_DISTANCE_SQUARED:
		velocity = Vector3.ZERO
		return
	velocity = direction.normalized() * _move_speed
	move_and_slide()


## Shows or hides the ground ring that marks this unit as the active party member.
func set_selected(selected: bool) -> void:
	_selected = selected
	if _selection_ring != null:
		_selection_ring.visible = selected


## Returns true while this unit is the active party member.
func is_selected() -> bool:
	return _selected


## Returns true while the unit is travelling toward a target or following direct input.
func is_moving() -> bool:
	return _has_move_target or _has_direct_input


## Returns the current horizontal move speed in meters per second.
func get_move_speed() -> float:
	return _move_speed


## Returns the current detection ring radius in meters.
func get_detection_range() -> float:
	return _detection_range


## Returns true while the debug detection ring is visible.
func is_detection_ring_visible() -> bool:
	return _detection_ring != null and _detection_ring.visible


## Commands the unit to walk to [param target_position] using its NavigationAgent3D.
func move_to(target_position: Vector3) -> void:
	var flat_target := Vector3(target_position.x, global_position.y, target_position.z)
	_has_direct_input = false
	_direct_direction = Vector3.ZERO
	_navigation_agent.target_position = flat_target
	_has_move_target = true


## Drives the unit directly in world space for this frame's stick direction.
## A zero vector stops direct movement without cancelling a navigation order.
func set_move_direction(direction: Vector3) -> void:
	var flat_direction: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if flat_direction.length_squared() <= MIN_MOVE_DISTANCE_SQUARED:
		_has_direct_input = false
		_direct_direction = Vector3.ZERO
		if not _has_move_target:
			velocity = Vector3.ZERO
		return
	_direct_direction = flat_direction.limit_length(1.0)
	_has_direct_input = true
	_has_move_target = false
	velocity = Vector3.ZERO


func _stop_moving() -> void:
	_has_move_target = false
	velocity = Vector3.ZERO


func _on_tuning_value_changed(key: String, _new_value: Variant) -> void:
	match key:
		MOVE_SPEED_KEY:
			_move_speed = TuningRegistry.get_float(MOVE_SPEED_KEY)
		DETECTION_RANGE_KEY:
			_detection_range = TuningRegistry.get_float(DETECTION_RANGE_KEY)
			_apply_detection_ring()
		SHOW_DETECTION_RINGS_KEY:
			_show_detection_rings = TuningRegistry.get_bool(SHOW_DETECTION_RINGS_KEY)
			_apply_detection_ring()


func _apply_detection_ring() -> void:
	if _detection_ring == null:
		return
	_detection_ring.visible = _show_detection_rings
	_detection_ring.scale = Vector3(_detection_range, 1.0, _detection_range)


func _apply_body_color() -> void:
	var material: StandardMaterial3D = null
	var current_material: Material = _body_mesh.get_active_material(0)
	if current_material is StandardMaterial3D:
		material = (current_material as StandardMaterial3D).duplicate() as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
	material.albedo_color = body_color
	_body_mesh.material_override = material
