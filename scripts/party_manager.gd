class_name PartyManager
extends Node3D
## Owns party selection, click/touch move orders, direct gamepad movement,
## the party-wide Exploration/Combat state machine, and formation assignments.
## All input arrives through the InputRouter autoload.

signal active_unit_changed(index: int)
signal party_mode_changed(mode: PartyMode)

enum PartyMode { EXPLORATION, COMBAT }

## Physics layer of the ground StaticBody3D that click raycasts may hit.
const GROUND_COLLISION_MASK: int = 1
const CLICK_RAY_LENGTH: float = 200.0
const PARTY_GROUP: StringName = &"party_manager"
const DISENGAGE_DELAY_KEY: String = "combat.disengage_delay"
const LEASH_RANGE_KEY: String = "party.leash_range"
const REGROUP_COOLDOWN_KEY: String = "party.regroup_cooldown"

var _units: Array[Unit] = []
var _active_index: int = -1
var _direct_input: Vector2 = Vector2.ZERO
var _party_mode: PartyMode = PartyMode.EXPLORATION
var _detected_enemies: Array[Node3D] = []
var _time_without_enemies: float = 0.0
var _disengage_delay: float = 0.0
var _leash_range: float = 0.0
var _regroup_cooldown: float = 0.0
var _regroup_cooldown_remaining: float = 0.0

@onready var _camera: Camera3D = %Camera3D
@onready var _units_root: Node3D = %Units


func _enter_tree() -> void:
	add_to_group(PARTY_GROUP)


func _ready() -> void:
	_units = _collect_units()
	if _units.is_empty():
		push_error("PartyManager: expected at least one Unit under %Units.")
		return
	_disengage_delay = TuningRegistry.get_float(DISENGAGE_DELAY_KEY)
	_leash_range = TuningRegistry.get_float(LEASH_RANGE_KEY)
	_regroup_cooldown = TuningRegistry.get_float(REGROUP_COOLDOWN_KEY)
	if not TuningRegistry.value_changed.is_connected(_on_tuning_value_changed):
		TuningRegistry.value_changed.connect(_on_tuning_value_changed)
	_apply_party_loadouts()
	_connect_units()
	_connect_input_router()
	InputRouter.configure_party(_units.size(), 0)
	select_unit(0)


func _physics_process(delta: float) -> void:
	if _units.is_empty():
		return
	if _regroup_cooldown_remaining > 0.0:
		_tick_regroup_cooldown(delta)
		return
	_refresh_detected_enemies()
	if _party_mode == PartyMode.COMBAT:
		_update_combat_mode(delta)
	else:
		_update_exploration_mode()


func _tick_regroup_cooldown(delta: float) -> void:
	_regroup_cooldown_remaining = maxf(0.0, _regroup_cooldown_remaining - delta)
	_detected_enemies.clear()
	_time_without_enemies = 0.0


func _update_combat_mode(delta: float) -> void:
	if _should_leash_disengage():
		_force_disengage()
		return
	if not _detected_enemies.is_empty():
		_time_without_enemies = 0.0
		return
	_time_without_enemies += delta
	if _time_without_enemies >= _disengage_delay:
		_force_disengage()


func _update_exploration_mode() -> void:
	if _detected_enemies.is_empty():
		return
	if _should_leash_disengage():
		return
	_time_without_enemies = 0.0
	_set_party_mode(PartyMode.COMBAT)


func _unhandled_input(event: InputEvent) -> void:
	# InputRouter also listens in _input(); this keeps direct event dispatch
	# (and tests calling _unhandled_input) on the same routing path.
	InputRouter.handle_event(event)


## Returns the current party-wide mode.
func get_party_mode() -> PartyMode:
	return _party_mode


## Returns true while the party is in COMBAT mode.
func is_in_combat() -> bool:
	return _party_mode == PartyMode.COMBAT


## Returns true while the disengage/regroup grace timer ignores enemies.
func is_regroup_grace_active() -> bool:
	return _regroup_cooldown_remaining > 0.0


## Returns the seconds remaining on the disengage/regroup grace timer.
func get_regroup_cooldown_remaining() -> float:
	return _regroup_cooldown_remaining


## Returns the current leader leash radius in meters.
func get_leash_range() -> float:
	return _leash_range


## Immediately disengages combat, clears threats, and regroups followers.
func regroup_party() -> void:
	_force_disengage()


## Returns a copy of the enemies currently detected across all party members.
func get_detected_enemies() -> Array[Node3D]:
	var detected_copy: Array[Node3D] = []
	detected_copy.append_array(_detected_enemies)
	return detected_copy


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
			unit._cancel_manual_order()
	_update_formation_assignments()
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
	if not InputRouter.party_regroup_requested.is_connected(_on_party_regroup_requested):
		InputRouter.party_regroup_requested.connect(_on_party_regroup_requested)


func _apply_party_loadouts() -> void:
	var loadouts: Array[UnitLoadout] = GameSession.get_locked_loadouts()
	for index: int in _units.size():
		if index >= loadouts.size():
			break
		var loadout: UnitLoadout = loadouts[index]
		if loadout == null:
			continue
		_units[index].apply_loadout(loadout)


func _connect_units() -> void:
	for unit: Unit in _units:
		if not unit.combat_gambit_activated.is_connected(_on_unit_combat_gambit_activated):
			unit.combat_gambit_activated.connect(_on_unit_combat_gambit_activated)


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


func _on_party_regroup_requested() -> void:
	regroup_party()


func _on_tuning_value_changed(key: String, _new_value: Variant) -> void:
	match key:
		DISENGAGE_DELAY_KEY:
			_disengage_delay = TuningRegistry.get_float(DISENGAGE_DELAY_KEY)
		LEASH_RANGE_KEY:
			_leash_range = TuningRegistry.get_float(LEASH_RANGE_KEY)
		REGROUP_COOLDOWN_KEY:
			_regroup_cooldown = TuningRegistry.get_float(REGROUP_COOLDOWN_KEY)


func _on_unit_combat_gambit_activated(target: Node3D) -> void:
	if _regroup_cooldown_remaining > 0.0:
		return
	if not _is_living_enemy(target):
		return
	if not _detected_enemies.has(target):
		_detected_enemies.append(target)
	_time_without_enemies = 0.0
	if _party_mode != PartyMode.COMBAT:
		_set_party_mode(PartyMode.COMBAT)


func _refresh_detected_enemies() -> void:
	var detected: Array[Node3D] = []
	for unit: Unit in _units:
		if unit == null or not is_instance_valid(unit):
			continue
		for enemy: Node3D in unit.get_detected_enemies():
			if not _is_living_enemy(enemy):
				continue
			if detected.has(enemy):
				continue
			detected.append(enemy)
	_detected_enemies = detected


func _is_living_enemy(enemy: Node3D) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if not enemy.is_inside_tree() or enemy.is_queued_for_deletion():
		return false
	if not enemy.is_in_group(Unit.ENEMIES_GROUP):
		return false
	if enemy.has_method("is_alive"):
		return bool(enemy.call("is_alive"))
	return true


func _set_party_mode(mode: PartyMode) -> void:
	if _party_mode == mode:
		return
	_party_mode = mode
	_time_without_enemies = 0.0
	for unit: Unit in _units:
		unit.set_party_mode(mode)
	if mode == PartyMode.EXPLORATION:
		_update_formation_assignments()
	else:
		_clear_formation_assignments()
	party_mode_changed.emit(mode)


func _should_leash_disengage() -> bool:
	var active: Unit = get_active_unit()
	if active == null:
		return false
	for index: int in _units.size():
		if index == _active_index:
			continue
		var ally: Unit = _units[index]
		if ally == null or not is_instance_valid(ally):
			continue
		if (
			_flat_distance(ally.global_position, active.global_position)
			> _leash_range
		):
			return true
	if _detected_enemies.is_empty():
		return false
	var has_living_enemy: bool = false
	for enemy: Node3D in _detected_enemies:
		if not _is_living_enemy(enemy):
			continue
		has_living_enemy = true
		if (
			_flat_distance(active.global_position, enemy.global_position)
			<= _leash_range
		):
			return false
	return has_living_enemy


func _force_disengage() -> void:
	_detected_enemies.clear()
	_time_without_enemies = 0.0
	_regroup_cooldown_remaining = _regroup_cooldown
	if _party_mode == PartyMode.COMBAT:
		_set_party_mode(PartyMode.EXPLORATION)
		return
	for unit: Unit in _units:
		if unit == null or not is_instance_valid(unit):
			continue
		unit._release_gambit_control()
	_update_formation_assignments()


func _flat_distance(from: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	return Vector2(offset.x, offset.z).length()


func _update_formation_assignments() -> void:
	var leader: Unit = get_active_unit()
	var slot_index: int = 0
	for index: int in _units.size():
		var unit: Unit = _units[index]
		if index == _active_index or _party_mode != PartyMode.EXPLORATION or leader == null:
			unit._clear_formation_following()
			continue
		unit._assign_formation_follower(leader, slot_index)
		slot_index += 1


func _clear_formation_assignments() -> void:
	for unit: Unit in _units:
		unit._clear_formation_following()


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
