# gdlint: ignore=max-public-methods
class_name Unit
extends CharacterBody3D
## One party member. Walks to targets on the navigation mesh, shows a
## selection ring while it is the active unit, follows the active unit in
## formation during EXPLORATION, and runs its [GambitProfile] against the
## party's detected enemies during COMBAT.
##
## Manual move orders (click/tap destinations and direct stick steering) pause
## the Gambit runner until the unit arrives.

signal combat_gambit_activated(target: Node3D)
signal died

const MIN_MOVE_DISTANCE_SQUARED: float = 0.0001
const MIN_GAMBIT_TICK_INTERVAL: float = 0.01
const ENEMIES_GROUP: StringName = &"enemies"
const PARTY_MANAGER_GROUP: StringName = &"party_manager"
## Physics layer 3 ("enemies") bitmask, matched by the DetectionArea sphere.
const ENEMIES_COLLISION_MASK: int = 4
const ATTACK_PULSE_DURATION: float = 0.18
const ATTACK_PULSE_SCALE: Vector3 = Vector3(1.28, 0.82, 1.28)
const DEFAULT_FACING_DIRECTION: Vector3 = Vector3(0.0, 0.0, -1.0)
const FORMATION_TARGET_UPDATE_DISTANCE: float = 0.05
const PARTY_MODE_EXPLORATION: int = 0
const PARTY_MODE_COMBAT: int = 1
const DEFAULT_GAMBIT_PROFILE: GambitProfile = preload(
	"res://resources/gambits/default_profile.tres"
)
const MOVE_SPEED_KEY: String = "unit.move_speed"
const DETECTION_RANGE_KEY: String = "unit.detection_range"
const ATTACK_RANGE_KEY: String = "unit.attack_range"
const GAMBIT_TICK_INTERVAL_KEY: String = "ai.gambit_tick_interval"
const FOLLOW_DISTANCE_KEY: String = "party.follow_distance"
const FORMATION_SPACING_KEY: String = "party.formation_spacing"
const LEASH_RANGE_KEY: String = "party.leash_range"
const SHOW_DETECTION_RINGS_KEY: String = "debug.show_detection_rings"
const ATTACK_COOLDOWN_KEY: String = "combat.attack_cooldown"
const HEAL_AMOUNT_KEY: String = "combat.heal_amount"

## Color applied to the body capsule material at runtime.
@export var body_color: Color = Color(0.24, 0.55, 0.95)
## Ordered rules this unit evaluates whenever it is not under manual control.
@export var gambit_profile: GambitProfile = DEFAULT_GAMBIT_PROFILE

var _move_speed: float = 0.0
var _detection_range: float = 0.0
var _attack_range: float = 0.0
var _gambit_tick_interval: float = 0.0
var _follow_distance: float = 0.0
var _formation_spacing: float = 0.0
var _leash_range: float = 0.0
var _show_detection_rings: bool = false
var _selected: bool = false
var _party_mode: int = PARTY_MODE_EXPLORATION
var _has_move_target: bool = false
var _has_direct_input: bool = false
var _direct_direction: Vector3 = Vector3.ZERO
var _manual_override: bool = false
var _gambit_move_active: bool = false
var _gambit_target: Node3D = null
var _formation_active: bool = false
var _formation_leader: Unit = null
var _formation_slot_index: int = 0
var _formation_has_command: bool = false
var _formation_command_position: Vector3 = Vector3.ZERO
var _formation_move_active: bool = false
var _facing_direction: Vector3 = DEFAULT_FACING_DIRECTION
var _unit_id: String = ""
var _display_name: String = ""
var _attack_power: int = 0
var _attack_cooldown: float = 0.0
var _attack_cooldown_remaining: float = 0.0
var _heal_amount: int = 0
var _is_dead: bool = false
var _gambit_evaluator: GambitEvaluator = GambitEvaluator.new()
var _attack_pulse_count: int = 0
var _heal_pulse_count: int = 0
var _attack_tween: Tween = null
var _detection_sphere: SphereShape3D = null

@onready var _health_component: HealthComponent = %HealthComponent

@onready var _body_mesh: MeshInstance3D = %BodyMesh
@onready var _selection_ring: MeshInstance3D = %SelectionRing
@onready var _detection_ring: MeshInstance3D = %DetectionRing
@onready var _leash_ring: MeshInstance3D = %LeashRing
@onready var _detection_area: Area3D = %DetectionArea
@onready var _detection_shape: CollisionShape3D = %DetectionShape
@onready var _gambit_timer: Timer = %GambitTimer
@onready var _navigation_agent: NavigationAgent3D = %NavigationAgent3D


func _ready() -> void:
	_move_speed = TuningRegistry.get_float(MOVE_SPEED_KEY)
	_detection_range = TuningRegistry.get_float(DETECTION_RANGE_KEY)
	_attack_range = TuningRegistry.get_float(ATTACK_RANGE_KEY)
	_gambit_tick_interval = TuningRegistry.get_float(GAMBIT_TICK_INTERVAL_KEY)
	_follow_distance = TuningRegistry.get_float(FOLLOW_DISTANCE_KEY)
	_formation_spacing = TuningRegistry.get_float(FORMATION_SPACING_KEY)
	_leash_range = TuningRegistry.get_float(LEASH_RANGE_KEY)
	_show_detection_rings = TuningRegistry.get_bool(SHOW_DETECTION_RINGS_KEY)
	_attack_cooldown = TuningRegistry.get_float(ATTACK_COOLDOWN_KEY)
	_heal_amount = TuningRegistry.get_int(HEAL_AMOUNT_KEY)
	TuningRegistry.value_changed.connect(_on_tuning_value_changed)
	if _health_component != null:
		_health_component.died.connect(_on_health_died)
	_apply_body_color()
	_prepare_detection_sphere()
	_apply_detection_ring()
	_apply_leash_ring()
	_apply_detection_area()
	_start_gambit_timer()
	_selection_ring.visible = _selected


func _physics_process(delta: float) -> void:
	if _attack_cooldown_remaining > 0.0:
		_attack_cooldown_remaining = maxf(0.0, _attack_cooldown_remaining - delta)
	if _is_dead or not is_alive():
		velocity = Vector3.ZERO
		return
	if _has_direct_input:
		velocity = _direct_direction * _move_speed
		if velocity.length_squared() > 0.0:
			_update_facing(_direct_direction)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		return
	if _formation_active:
		_update_formation_following()
	if not _has_move_target:
		velocity = Vector3.ZERO
		return
	_process_navigation_movement()


func _process_navigation_movement() -> void:
	if _gambit_move_active and _should_stop_gambit_chase():
		_stop_gambit_movement()
		return
	if _formation_move_active:
		if not _is_formation_leader_moving():
			if _navigation_agent.is_navigation_finished() or (
				_flat_distance_to(_formation_command_position)
				<= _navigation_agent.target_desired_distance
			):
				_stop_formation_movement()
				return
	elif _navigation_agent.is_navigation_finished():
		_stop_moving()
		return
	var next_position: Vector3 = _navigation_agent.get_next_path_position()
	var direction: Vector3 = next_position - global_position
	direction.y = 0.0
	if direction.length_squared() < MIN_MOVE_DISTANCE_SQUARED:
		velocity = Vector3.ZERO
		return
	velocity = direction.normalized() * _move_speed
	_update_facing(direction)
	move_and_slide()


## Applies a locked [UnitLoadout], updating identity, stats, and Gambit rules.
func apply_loadout(loadout: UnitLoadout) -> void:
	if loadout == null:
		return
	_unit_id = loadout.unit_id
	_display_name = loadout.display_name
	_attack_power = loadout.attack_power
	gambit_profile = loadout.gambit_profile
	if _health_component == null:
		_health_component = get_node_or_null("%HealthComponent") as HealthComponent
	if _health_component != null:
		_health_component.configure(loadout.max_hp)


## Returns the stable loadout identifier applied to this unit.
func get_unit_id() -> String:
	return _unit_id


## Returns the display name applied to this unit.
func get_display_name() -> String:
	return _display_name


## Returns the shared HealthComponent attached to this unit.
func get_health_component() -> HealthComponent:
	return _health_component


## Returns the maximum HP applied to this unit.
func get_max_hp() -> int:
	if _health_component == null:
		return 0
	return _health_component.max_hp


## Returns the current HP used by ally condition evaluators.
func get_current_hp() -> int:
	if _health_component == null:
		return 0
	return _health_component.current_hp


## Updates the current HP for condition evaluation and combat state.
func set_current_hp(value: int) -> void:
	if _health_component != null:
		_health_component.set_current_hp(value)


## Returns the current HP as a fraction of maximum HP in the range 0..1.
func get_hp_ratio() -> float:
	if _health_component == null:
		return 0.0
	return _health_component.get_hp_ratio()


## Returns the attack power applied to this unit.
func get_attack_power() -> int:
	return _attack_power


## Returns true while this unit has HP remaining.
func is_alive() -> bool:
	if _is_dead:
		return false
	if _health_component == null:
		return true
	return _health_component.is_alive()


## Applies [param amount] damage to this unit and returns HP removed.
func take_damage(amount: int) -> int:
	if _is_dead or _health_component == null:
		return 0
	return _health_component.take_damage(amount)


## Restores up to [param amount] HP and returns HP restored.
func heal(amount: int) -> int:
	if _is_dead or _health_component == null:
		return 0
	return _health_component.heal(amount)


## Returns the current attack cooldown duration in seconds.
func get_attack_cooldown() -> float:
	return _attack_cooldown


## Returns how many heal pulses this unit has performed.
func get_heal_pulse_count() -> int:
	return _heal_pulse_count


## Shows or hides the ground ring that marks this unit as the active party member.
func set_selected(selected: bool) -> void:
	_selected = selected and not _is_dead
	if _selection_ring != null:
		_selection_ring.visible = _selected
	_apply_leash_ring()
	if _selected:
		_clear_formation_following()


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


## Returns the current formation follow distance in meters.
## Returns the current formation lateral spacing in meters.
## Returns true while the debug detection ring is visible.
func is_detection_ring_visible() -> bool:
	return _detection_ring != null and _detection_ring.visible


## Returns true while the active unit's debug leash ring is visible.
func is_leash_ring_visible() -> bool:
	return _leash_ring != null and _leash_ring.visible


## Returns the current party leash radius in meters.
func get_leash_range() -> float:
	return _leash_range


## Returns true while a manual click/tap move order or direct steering is active.
func is_manual_override_active() -> bool:
	return _manual_override or _has_direct_input


## Returns true while the unit is walking to an enemy under Gambit control.
func is_gambit_move_active() -> bool:
	return _gambit_move_active


## Returns true while the unit is assigned to a formation slot in EXPLORATION.
func is_following_formation() -> bool:
	return (
		_formation_active
		and _formation_leader != null
		and is_instance_valid(_formation_leader)
		and _party_mode == PARTY_MODE_EXPLORATION
		and not _selected
	)


## Returns the distinct formation slot index assigned to this unit.
func get_formation_slot_index() -> int:
	return _formation_slot_index


## Returns the world position of this unit's formation slot while following.
func get_formation_target_position() -> Vector3:
	if not is_following_formation():
		return global_position
	return _get_formation_slot_world_position()


## Returns the horizontal facing direction used to orient formation slots.
func _get_facing_direction() -> Vector3:
	return _facing_direction


## Returns the enemy currently pursued or attacked by the Gambit runner, if any.
func get_gambit_target() -> Node3D:
	if _gambit_target == null or not is_instance_valid(_gambit_target):
		return null
	return _gambit_target


## Returns how many attack pulses this unit has performed.
func get_attack_pulse_count() -> int:
	return _attack_pulse_count


## Returns living enemies currently inside this unit's own detection range.
func get_detected_enemies() -> Array[Node3D]:
	var detected: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(ENEMIES_GROUP):
		if not (node is Node3D):
			continue
		var body: Node3D = node as Node3D
		if not _is_living_enemy(body):
			continue
		if _flat_distance_to(body.global_position) > _detection_range:
			continue
		detected.append(body)
	return detected


## Commands the unit to walk to [param target_position] as a manual move order.
## Gambits stay paused until the unit reaches the destination.
func move_to(target_position: Vector3) -> void:
	var flat_target: Vector3 = Vector3(target_position.x, global_position.y, target_position.z)
	_has_direct_input = false
	_direct_direction = Vector3.ZERO
	_manual_override = true
	_gambit_move_active = false
	_formation_move_active = false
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
	_formation_move_active = false
	_manual_override = false
	_gambit_target = null
	_navigation_agent.target_position = global_position
	velocity = Vector3.ZERO


## Cancels any pending manual move order and direct steering on this unit.
func _cancel_manual_order() -> void:
	_has_direct_input = false
	_direct_direction = Vector3.ZERO
	_manual_override = false
	if _has_move_target and not _gambit_move_active and not _formation_move_active:
		_has_move_target = false
		velocity = Vector3.ZERO
		_navigation_agent.target_position = global_position


## Applies the party-wide mode without directly referencing PartyManager.
func set_party_mode(mode: int) -> void:
	if _party_mode == mode:
		return
	_party_mode = mode
	if _party_mode == PARTY_MODE_COMBAT:
		_clear_formation_following()
		if not _selected:
			_evaluate_gambits()
		elif not is_manual_override_active() and not is_moving():
			_evaluate_gambits()
	else:
		_clear_formation_following()
		_release_gambit_control()
		_gambit_target = null


## Assigns this unselected unit a follow slot behind [param leader].
func _assign_formation_follower(leader: Unit, slot_index: int) -> void:
	if _selected or _party_mode != PARTY_MODE_EXPLORATION or leader == null:
		_clear_formation_following()
		return
	_formation_active = true
	_formation_leader = leader
	_formation_slot_index = slot_index
	_formation_has_command = false


## Clears any active formation-following assignment and movement.
func _clear_formation_following() -> void:
	_formation_active = false
	_formation_leader = null
	_formation_has_command = false
	if _formation_move_active:
		_stop_formation_movement()


func _on_gambit_timer_timeout() -> void:
	_evaluate_gambits()


func _evaluate_gambits() -> void:
	if _party_mode != PARTY_MODE_COMBAT or _is_dead or not is_alive():
		return
	if _formation_active or is_manual_override_active():
		return
	var detected_enemies: Array[Node3D] = _get_combat_enemies()
	var context: Dictionary = {
		"detected_enemies": detected_enemies,
		"allies": _get_party_allies(),
		"is_idle": not is_moving(),
	}
	var matched_rule: GambitRule = null
	if gambit_profile != null:
		matched_rule = gambit_profile.select_rule(_gambit_evaluator, self, context)
	if matched_rule == null:
		_release_gambit_control()
		return
	var condition: Dictionary = GambitCatalog.get_condition(matched_rule.condition_id)
	var target: GambitTarget = null
	if not condition.is_empty():
		target = _gambit_evaluator.evaluate(
			str(condition.get("evaluator", "")), condition, self, context
		)
	_execute_gambit_action(matched_rule, target)


func _execute_gambit_action(rule: GambitRule, target: GambitTarget) -> void:
	match rule.action_id:
		"act_attack":
			if target == null or target.target_node == null:
				_hold_position()
				return
			_run_engage_and_attack(target.target_node)
		"act_heal", "HEAL_TARGET", "heal_target":
			if target == null or target.target_node == null:
				_hold_position()
				return
			_run_heal_target(target.target_node)
		"act_hold", "act_evade":
			_hold_position()
		_:
			_hold_position()


func _run_engage_and_attack(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		_hold_position()
		return
	var target_changed: bool = _gambit_target != target
	_gambit_target = target
	combat_gambit_activated.emit(target)
	if _flat_distance_to(target.global_position) <= _attack_range:
		if _gambit_move_active:
			_stop_gambit_movement()
		_perform_attack_pulse(target)
		return
	if not _gambit_move_active or target_changed:
		_start_gambit_move(target.global_position)


func _run_heal_target(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		_hold_position()
		return
	if target.has_method("is_alive") and not bool(target.call("is_alive")):
		_hold_position()
		return
	var target_changed: bool = _gambit_target != target
	_gambit_target = target
	if _flat_distance_to(target.global_position) <= _attack_range:
		if _gambit_move_active:
			_stop_gambit_movement()
		_perform_heal_pulse(target)
		return
	if not _gambit_move_active or target_changed:
		_start_gambit_move(target.global_position)


func _get_combat_enemies() -> Array[Node3D]:
	var party_node: Node = get_tree().get_first_node_in_group(PARTY_MANAGER_GROUP)
	if party_node != null and party_node.has_method("get_party_mode"):
		var party_mode: int = int(party_node.call("get_party_mode"))
		if party_mode == PARTY_MODE_COMBAT and party_node.has_method("get_detected_enemies"):
			var shared_enemies: Array[Node3D] = []
			var raw: Variant = party_node.call("get_detected_enemies")
			if raw is Array:
				var items: Array = raw as Array
				for item: Variant in items:
					if item is Node3D:
						var enemy: Node3D = item as Node3D
						if _is_living_enemy(enemy):
							shared_enemies.append(enemy)
			if _selected:
				return _filter_enemies_to_own_detection(shared_enemies)
			return shared_enemies
	return get_detected_enemies()


func _filter_enemies_to_own_detection(enemies: Array[Node3D]) -> Array[Node3D]:
	var filtered: Array[Node3D] = []
	for enemy: Node3D in enemies:
		if _flat_distance_to(enemy.global_position) <= _detection_range:
			filtered.append(enemy)
	return filtered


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


func _get_party_allies() -> Array[Node3D]:
	var allies: Array[Node3D] = []
	var party_node: Node = get_tree().get_first_node_in_group(PARTY_MANAGER_GROUP)
	if party_node == null or not party_node.has_method("get_units"):
		return allies
	var raw: Variant = party_node.call("get_units")
	if not (raw is Array):
		return allies
	for item: Variant in raw as Array:
		if not (item is Node3D):
			continue
		var ally: Node3D = item as Node3D
		if ally == self or not is_instance_valid(ally):
			continue
		allies.append(ally)
	return allies


func _is_living_enemy(body: Node3D) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	if not body.is_inside_tree() or body.is_queued_for_deletion():
		return false
	if not body.is_in_group(ENEMIES_GROUP):
		return false
	if body.has_method("is_alive"):
		return bool(body.call("is_alive"))
	return true


func _update_formation_following() -> void:
	if not is_following_formation():
		return
	var target_position: Vector3 = _get_formation_slot_world_position()
	var leader_moving: bool = _is_formation_leader_moving()
	var arrival_distance: float = _navigation_agent.target_desired_distance
	if not leader_moving and _flat_distance_to(target_position) <= arrival_distance:
		if _formation_move_active:
			_stop_formation_movement()
		_formation_has_command = false
		return
	var should_update: bool = not _formation_has_command
	if leader_moving:
		should_update = true
	elif (
		_formation_command_position.distance_squared_to(target_position)
		> FORMATION_TARGET_UPDATE_DISTANCE * FORMATION_TARGET_UPDATE_DISTANCE
	):
		should_update = true
	if not should_update:
		return
	_formation_command_position = target_position
	_formation_has_command = true
	_navigation_agent.target_position = target_position
	_has_move_target = true
	_gambit_move_active = false
	_manual_override = false
	_formation_move_active = true


func _get_formation_slot_world_position() -> Vector3:
	if _formation_leader == null or not is_instance_valid(_formation_leader):
		return global_position
	var forward: Vector3 = _formation_leader._get_facing_direction()
	forward.y = 0.0
	if forward.length_squared() <= MIN_MOVE_DISTANCE_SQUARED:
		forward = DEFAULT_FACING_DIRECTION
	forward = forward.normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var lateral_multiplier: float = _formation_lateral_multiplier(_formation_slot_index)
	var leader_position: Vector3 = _formation_leader.global_position
	var slot_position: Vector3 = (
		leader_position
		- forward * _follow_distance
		+ right * (_formation_spacing * lateral_multiplier)
	)
	slot_position.y = leader_position.y
	return slot_position


func _formation_lateral_multiplier(slot_index: int) -> float:
	if slot_index <= 0:
		return 0.0
	var offset_index: int = (slot_index + 1) >> 1
	if slot_index % 2 == 1:
		return -float(offset_index)
	return float(offset_index)


func _is_formation_leader_moving() -> bool:
	if _formation_leader == null or not is_instance_valid(_formation_leader):
		return false
	return _formation_leader.is_moving()


func _update_facing(direction: Vector3) -> void:
	var flat_direction: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if flat_direction.length_squared() > MIN_MOVE_DISTANCE_SQUARED:
		_facing_direction = flat_direction.normalized()


func _should_stop_gambit_chase() -> bool:
	if _gambit_target == null or not is_instance_valid(_gambit_target):
		return true
	return _flat_distance_to(_gambit_target.global_position) <= _attack_range


func _perform_attack_pulse(target: Node3D) -> void:
	if _attack_cooldown_remaining > 0.0:
		return
	if not _is_living_enemy(target):
		_hold_position()
		return
	_attack_pulse_count += 1
	_attack_cooldown_remaining = _attack_cooldown
	_play_attack_pulse()
	if target.has_method("take_damage"):
		target.call("take_damage", _attack_power)
	print("%s: Gambit ENGAGE_AND_ATTACK -> attacking %s" % [name, target.name])


func _perform_heal_pulse(target: Node3D) -> void:
	if _attack_cooldown_remaining > 0.0:
		return
	if target.has_method("is_alive") and not bool(target.call("is_alive")):
		return
	if target.has_method("get_hp_ratio") and float(target.call("get_hp_ratio")) >= 1.0:
		return
	_attack_cooldown_remaining = _attack_cooldown
	_heal_pulse_count += 1
	_play_attack_pulse()
	if target.has_method("heal"):
		target.call("heal", _heal_amount)
	print("%s: Gambit HEAL_TARGET -> healing %s" % [name, target.name])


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
	_formation_move_active = false
	_manual_override = false
	velocity = Vector3.ZERO


func _stop_gambit_movement() -> void:
	_has_move_target = false
	_gambit_move_active = false
	velocity = Vector3.ZERO
	_navigation_agent.target_position = global_position


func _stop_formation_movement() -> void:
	_has_move_target = false
	_formation_move_active = false
	_formation_has_command = false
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
		FOLLOW_DISTANCE_KEY:
			_follow_distance = TuningRegistry.get_float(FOLLOW_DISTANCE_KEY)
		FORMATION_SPACING_KEY:
			_formation_spacing = TuningRegistry.get_float(FORMATION_SPACING_KEY)
		LEASH_RANGE_KEY:
			_leash_range = TuningRegistry.get_float(LEASH_RANGE_KEY)
			_apply_leash_ring()
		SHOW_DETECTION_RINGS_KEY:
			_show_detection_rings = TuningRegistry.get_bool(SHOW_DETECTION_RINGS_KEY)
			_apply_detection_ring()
			_apply_leash_ring()
		ATTACK_COOLDOWN_KEY:
			_attack_cooldown = TuningRegistry.get_float(ATTACK_COOLDOWN_KEY)
			_attack_cooldown_remaining = minf(_attack_cooldown_remaining, _attack_cooldown)
		HEAL_AMOUNT_KEY:
			_heal_amount = TuningRegistry.get_int(HEAL_AMOUNT_KEY)


func _apply_detection_ring() -> void:
	if _detection_ring == null:
		return
	_detection_ring.visible = _show_detection_rings and not _is_dead
	_detection_ring.scale = Vector3(_detection_range, 1.0, _detection_range)


func _apply_leash_ring() -> void:
	if _leash_ring == null:
		return
	_leash_ring.visible = _show_detection_rings and _selected and not _is_dead
	_leash_ring.scale = Vector3(_leash_range, 1.0, _leash_range)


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


func _on_health_died() -> void:
	if _is_dead:
		return
	_is_dead = true
	_release_gambit_control()
	_has_move_target = false
	_has_direct_input = false
	_manual_override = false
	_formation_active = false
	_formation_move_active = false
	velocity = Vector3.ZERO
	_selected = false
	if _selection_ring != null:
		_selection_ring.visible = false
	if _detection_ring != null:
		_detection_ring.visible = false
	if _leash_ring != null:
		_leash_ring.visible = false
	if _body_mesh != null:
		_body_mesh.visible = false
	if _health_component != null:
		var bar: Node3D = _health_component.get_hp_bar()
		if bar != null:
			bar.visible = false
	collision_layer = 0
	died.emit()
