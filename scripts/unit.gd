class_name Unit
extends CharacterBody3D
## One party member. Walks to a target on the navigation mesh and shows a
## selection ring while it is the active unit.

const MIN_MOVE_DISTANCE_SQUARED: float = 0.0001

## Maximum horizontal speed in meters per second.
@export var move_speed: float = 6.0
## Color applied to the body capsule material at runtime.
@export var body_color: Color = Color(0.24, 0.55, 0.95)

var _selected: bool = false
var _has_move_target: bool = false

@onready var _body_mesh: MeshInstance3D = %BodyMesh
@onready var _selection_ring: MeshInstance3D = %SelectionRing
@onready var _navigation_agent: NavigationAgent3D = %NavigationAgent3D


func _ready() -> void:
	_apply_body_color()
	_selection_ring.visible = _selected


func _physics_process(_delta: float) -> void:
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
	velocity = direction.normalized() * move_speed
	move_and_slide()


## Shows or hides the ground ring that marks this unit as the active party member.
func set_selected(selected: bool) -> void:
	_selected = selected
	if _selection_ring != null:
		_selection_ring.visible = selected


## Returns true while this unit is the active party member.
func is_selected() -> bool:
	return _selected


## Returns true while the unit is travelling toward a move target.
func is_moving() -> bool:
	return _has_move_target


## Commands the unit to walk to [param target_position] using its NavigationAgent3D.
func move_to(target_position: Vector3) -> void:
	var flat_target := Vector3(target_position.x, global_position.y, target_position.z)
	_navigation_agent.target_position = flat_target
	_has_move_target = true


func _stop_moving() -> void:
	_has_move_target = false
	velocity = Vector3.ZERO


func _apply_body_color() -> void:
	var material: StandardMaterial3D = null
	var current_material: Material = _body_mesh.get_active_material(0)
	if current_material is StandardMaterial3D:
		material = (current_material as StandardMaterial3D).duplicate() as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
	material.albedo_color = body_color
	_body_mesh.material_override = material
