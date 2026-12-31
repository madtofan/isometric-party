class_name Unit
extends CharacterBody3D
## One party member. Walks to targets on the navigation mesh, shows a
## selection ring while it is the active unit, and runs its [GambitProfile] on
## a tunable timer so idle and unselected units act on their own.
##
## Manual move orders (click/tap destinations and direct stick steering) pause
## the Gambit runner until the unit arrives.

const MIN_MOVE_DISTANCE_SQUARED: float = 0.0001
const MIN_GAMBIT_TICK_INTERVAL: float = 0.01
const ENEMIES_GROUP: StringName = &"enemies"
## Physics layer 3 ("enemies") bitmask, matched by the DetectionArea sphere.
const ENEMIES_COLLISION_MASK: int = 4
const ATTACK_PULSE_DURATION: float = 0.18
const ATTACK_PULSE_SCALE: Vector3 = Vector3(1.28, 0.82, 1.28)
const DEFAULT_GAMBIT_PROFILE: GambitProfile = preload(
	"res://resources/gambits/default_profile.tres"
)
const MOVE_SPEED_KEY: String = "unit.move_speed"
const DETECTION_RANGE_KEY: String = "unit.detection_range"
const ATTACK_RANGE_KEY: String = "unit.attack_range"
const GAMBIT_TICK_INTERVAL_KEY: String = "ai.gambit_tick_interval"
const SHOW_DETECTION_RINGS_KEY: String = "debug.show_detection_rings"

## Color applied to the body capsule material at runtime.
@export var body_color: Color = Color(0.24, 0.55, 0.95)
## Ordered rules this unit evaluates whenever it is not under manual control.
@export var gambit_profile: GambitProfile = DEFAULT_GAMBIT_PROFILE

var _move_speed: float = 0.0
var _detection_range: float = 0.0
var _attack_range: float = 0.0
var _gambit_tick_interval: float = 0.0
var _show_detection_rings: bool = false
var _selected: bool = false
var _has_move_target: bool = false
var _has_direct_input: bool = false
var _direct_direction: Vector3 = Vector3.ZERO
var _manual_override: bool = false
var _gambit_move_active: bool = false
var _gambit_target: Node3D = null
var _attack_pulse_count: int = 0
var _attack_tween: Tween = null
var _detection_sphere: SphereShape3D = null

@onready var _body_mesh: MeshInstance3D = %BodyMesh
@onready var _selection_ring: MeshInstance3D = %SelectionRing
@onready var _detection_ring: MeshInstance3D = %DetectionRing
@onready var _detection_area: Area3D = %DetectionArea
@onready var _detection_shape: CollisionShape3D = %DetectionShape
@onready var _gambit_timer: Timer = %GambitTimer
@onready var _navigation_agent: NavigationAgent3D = %NavigationAgent3D


func _ready() -> void:
	_move_speed = TuningRegistry.get_float(MOVE_SPEED_KEY)
	_detection_range = TuningRegistry.get_float(DETECTION_RANGE_KEY)
	_attack_range = TuningRegistry.get_float(ATTACK_RANGE_KEY)
	_gambit_tick_interval = TuningRegistry.get_float(GAMBIT_TICK_INTERVAL_KEY)
	_show_detection_rings = TuningRegistry.get_bool(SHOW_DETECTION_RINGS_KEY)
	TuningRegistry.value_changed.connect(_on_tuning_value_changed)
	_apply_body_color()
	_prepare_detection_sphere()
	_apply_detection_ring()
	_apply_detection_area()
	_start_gambit_timer()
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
	if _gambit_move_active and _should_stop_gambit_chase():
		_stop_gambit_movement()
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


## Returns the radius currently assigned to the DetectionArea sphere shape.
func get_detection_area_radius() -> float:
	if _detection_sphere == null:
		return 0.0
	return _detection_sphere.radius


## Returns the current attack range in meters.
func get_attack_range() -> float:
	return _attack_range


## Returns the current Gambit timer interval in seconds.
func get_gambit_tick_interval() -> float:
	return _gambit_tick_interval


## Returns true while the debug detection ring is visible.
func is_detection_ring_visible() -> bool:
	return _detection_ring != null and _detection_ring.visible


## Returns true while a manual click/tap move order or direct steering is active.
func is_manual_override_active() -> bool:
	return _manual_override or _has_direct_input


## Returns true while the unit is walking to an enemy under Gambit control.
func is_gambit_move_active() -> bool:
	return _gambit_move_active


## Returns the enemy currently pursued or attacked by the Gambit runner, if any.
func get_gambit_target() -> Node3D:
	if _gambit_target == null or not is_instance_valid(_gambit_target):
		return null
	return _gambit_target


## Returns how many attack pulses this unit has performed.
func get_attack_pulse_count() -> int:
	return _attack_pulse_count


## Commands the unit to walk to [param target_position] as a manual move order.
## Gambits stay paused until the unit reaches the destination.
func move_to(target_position: Vector3) -> void:
	var flat_target: Vector3 = Vector3(target_position.x, global_position.y, target_position.z)
	_has_direct_input = false
	_direct_direction = Vector3.ZERO
	_manual_override = true
	_gambit_move_active = false
	_gambit_target = null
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
	_gambit_move_active = false
	_manual_override = false
	_gambit_target = null
	_navigation_agent.target_position = global_position
	velocity = Vector3.ZERO


func _on_gambit_timer_timeout() -> void:
	_evaluate_gambits()


func _evaluate_gambits() -> void:
	if is_manual_override_active():
		return
	var detected_enemies: Array[Node3D] = _get_detected_enemies()
	var has_enemy_in_range: bool = not detected_enemies.is_empty()
	var is_idle: bool = not is_moving()
	var matched_rule: GambitRule = null
	if gambit_profile != null:
		matched_rule = gambit_profile.select_rule(has_enemy_in_range, is_idle)
	if matched_rule == null:
		_release_gambit_control()
		return
	match matched_rule.action:
		GambitRule.ActionType.ENGAGE_AND_ATTACK:
			_run_engage_and_attack(matched_rule, detected_enemies)
		GambitRule.ActionType.HOLD_POSITION:
			_hold_position()


func _run_engage_and_attack(rule: GambitRule, detected_enemies: Array[Node3D]) -> void:
	var target: Node3D = _select_enemy_target(detected_enemies, rule.target_priority)
	if target == null:
		_hold_position()
		return
	var target_changed: bool = _gambit_target != target
	_gambit_target = target
	if _flat_distance_to(target.global_position) <= _attack_range:
		if _gambit_move_active:
			_stop_gambit_movement()
		_perform_attack_pulse(target)
		return
	if not _gambit_move_active or target_changed:
		_start_gambit_move(target.global_position)


func _hold_position() -> void:
	_gambit_target = null
	if _gambit_move_active:
		_stop_gambit_movement()
	if not _has_move_target:
		velocity = Vector3.ZERO


func _release_gambit_control() -> void:
	_gambit_target = null
	if _gambit_move_active:
		_stop_gambit_movement()


func _start_gambit_move(target_position: Vector3) -> void:
	var flat_target: Vector3 = Vector3(target_position.x, global_position.y, target_position.z)
	_navigation_agent.target_position = flat_target
	_has_move_target = true
	_gambit_move_active = true


func _select_enemy_target(
	detected_enemies: Array[Node3D], priority: GambitRule.TargetPriority
) -> Node3D:
	match priority:
		GambitRule.TargetPriority.NEAREST:
			var nearest_enemy: Node3D = null
			var nearest_distance: float = INF
			for enemy: Node3D in detected_enemies:
				var distance: float = _flat_distance_to(enemy.global_position)
				if distance < nearest_distance:
					nearest_distance = distance
					nearest_enemy = enemy
			return nearest_enemy
	return null


func _get_detected_enemies() -> Array[Node3D]:
	var detected: Array[Node3D] = []
	if _detection_area == null:
		return detected
	for body: Node3D in _detection_area.get_overlapping_bodies():
		if not body.is_in_group(ENEMIES_GROUP):
			continue
		if _flat_distance_to(body.global_position) > _detection_range:
			continue
		detected.append(body)
	return detected


func _should_stop_gambit_chase() -> bool:
	if _gambit_target == null or not is_instance_valid(_gambit_target):
		return true
	return _flat_distance_to(_gambit_target.global_position) <= _attack_range


func _perform_attack_pulse(target: Node3D) -> void:
	_attack_pulse_count += 1
	_play_attack_pulse()
	print("%s: Gambit ENGAGE_AND_ATTACK -> attacking %s" % [name, target.name])


func _play_attack_pulse() -> void:
	if _attack_tween != null and _attack_tween.is_valid():
		_attack_tween.kill()
	_body_mesh.scale = Vector3.ONE
	_attack_tween = create_tween()
	_attack_tween.tween_property(
		_body_mesh, "scale", ATTACK_PULSE_SCALE, ATTACK_PULSE_DURATION * 0.35
	)
	_attack_tween.tween_property(
		_body_mesh, "scale", Vector3.ONE, ATTACK_PULSE_DURATION * 0.65
	)


func _stop_moving() -> void:
	_has_move_target = false
	_gambit_move_active = false
	_manual_override = false
	velocity = Vector3.ZERO


func _stop_gambit_movement() -> void:
	_has_move_target = false
	_gambit_move_active = false
	velocity = Vector3.ZERO
	_navigation_agent.target_position = global_position


func _flat_distance_to(world_position: Vector3) -> float:
	var offset: Vector3 = world_position - global_position
	return Vector2(offset.x, offset.z).length()


func _on_tuning_value_changed(key: String, _new_value: Variant) -> void:
	match key:
		MOVE_SPEED_KEY:
			_move_speed = TuningRegistry.get_float(MOVE_SPEED_KEY)
		DETECTION_RANGE_KEY:
			_detection_range = TuningRegistry.get_float(DETECTION_RANGE_KEY)
			_apply_detection_ring()
			_apply_detection_area()
		ATTACK_RANGE_KEY:
			_attack_range = TuningRegistry.get_float(ATTACK_RANGE_KEY)
		GAMBIT_TICK_INTERVAL_KEY:
			_gambit_tick_interval = TuningRegistry.get_float(GAMBIT_TICK_INTERVAL_KEY)
			_start_gambit_timer()
		SHOW_DETECTION_RINGS_KEY:
			_show_detection_rings = TuningRegistry.get_bool(SHOW_DETECTION_RINGS_KEY)
			_apply_detection_ring()


func _apply_detection_ring() -> void:
	if _detection_ring == null:
		return
	_detection_ring.visible = _show_detection_rings
	_detection_ring.scale = Vector3(_detection_range, 1.0, _detection_range)


func _prepare_detection_sphere() -> void:
	if _detection_shape == null:
		return
	var shape: Shape3D = _detection_shape.shape
	if shape is SphereShape3D:
		_detection_sphere = (shape as SphereShape3D).duplicate() as SphereShape3D
		_detection_shape.shape = _detection_sphere


func _apply_detection_area() -> void:
	if _detection_sphere != null:
		_detection_sphere.radius = _detection_range
	if _detection_area != null:
		_detection_area.collision_mask = ENEMIES_COLLISION_MASK


func _start_gambit_timer() -> void:
	if _gambit_timer == null:
		return
	if not _gambit_timer.timeout.is_connected(_on_gambit_timer_timeout):
		_gambit_timer.timeout.connect(_on_gambit_timer_timeout)
	var interval: float = maxf(_gambit_tick_interval, MIN_GAMBIT_TICK_INTERVAL)
	_gambit_timer.wait_time = interval
	_gambit_timer.start(interval)


func _apply_body_color() -> void:
	var material: StandardMaterial3D = null
	var current_material: Material = _body_mesh.get_active_material(0)
	if current_material is StandardMaterial3D:
		material = (current_material as StandardMaterial3D).duplicate() as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
	material.albedo_color = body_color
	_body_mesh.material_override = material
