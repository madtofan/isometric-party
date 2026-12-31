extends GutTest
## Stage 4.5 integration tests for the leader leash, active-unit detection
## filter, explicit Regroup command, regroup grace timer, and debug ring.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const OVERRIDES_PATH: String = "user://tuning_overrides.json"

var _main: PartyManager = null
var _units: Array[Unit] = []
var _enemy: EnemyDummy = null
var _hud: PartyHUD = null


func before_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	_units = _main.get_units()
	_enemy = _main.get_node_or_null("Enemies/EnemyDummy") as EnemyDummy
	_hud = _main.get_node("PartyHUD") as PartyHUD
	_keep_single_training_dummy()
	await _wait_physics_frames(3)


func after_each() -> void:
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	TuningRegistry.reset_to_defaults()
	_remove_overrides_file()


func test_schema_defines_leash_range_and_regroup_cooldown() -> void:
	var leash: Dictionary = TuningRegistry.get_entry("party.leash_range")
	assert_eq(str(leash.get("category", "")), "AI / Gambits")
	assert_eq(str(leash.get("type", "")), "float")
	assert_almost_eq(float(leash.get("default", 0.0)), 14.0, 0.0001)
	assert_almost_eq(float(leash.get("min", 0.0)), 6.0, 0.0001)
	assert_almost_eq(float(leash.get("max", 0.0)), 35.0, 0.0001)
	assert_almost_eq(float(leash.get("step", 0.0)), 0.5, 0.0001)
	assert_eq(str(leash.get("unit", "")), "m")

	var cooldown: Dictionary = TuningRegistry.get_entry("party.regroup_cooldown")
	assert_eq(str(cooldown.get("category", "")), "AI / Gambits")
	assert_eq(str(cooldown.get("type", "")), "float")
	assert_almost_eq(float(cooldown.get("default", 0.0)), 2.5, 0.0001)
	assert_almost_eq(float(cooldown.get("min", 0.0)), 0.5, 0.0001)
	assert_almost_eq(float(cooldown.get("max", 0.0)), 8.0, 0.0001)
	assert_almost_eq(float(cooldown.get("step", 0.0)), 0.5, 0.0001)
	assert_eq(str(cooldown.get("unit", "")), "s")


func test_party_regroup_action_is_bound_to_key_and_gamepad() -> void:
	assert_true(InputMap.has_action("party_regroup"), "party_regroup action exists")
	var r_event: InputEventKey = InputEventKey.new()
	r_event.physical_keycode = KEY_R
	r_event.pressed = true
	assert_true(
		InputMap.event_is_action(r_event, &"party_regroup"), "R bound to party_regroup"
	)
	var dpad_down: InputEventJoypadButton = InputEventJoypadButton.new()
	dpad_down.button_index = JOY_BUTTON_DPAD_DOWN
	dpad_down.pressed = true
	assert_true(
		InputMap.event_is_action(dpad_down, &"party_regroup"),
		"Gamepad D-pad Down bound to party_regroup"
	)
	var y_button: InputEventJoypadButton = InputEventJoypadButton.new()
	y_button.button_index = JOY_BUTTON_Y
	y_button.pressed = true
	assert_true(
		InputMap.event_is_action(y_button, &"party_regroup"),
		"Gamepad Y bound to party_regroup"
	)

	watch_signals(InputRouter)
	assert_true(InputRouter.handle_event(r_event), "R is consumed as regroup")
	assert_signal_emitted(InputRouter, "party_regroup_requested")
	assert_true(InputRouter.handle_event(dpad_down), "D-pad Down is consumed as regroup")
	assert_signal_emit_count(InputRouter, "party_regroup_requested", 2)
	assert_true(InputRouter.handle_event(y_button), "Y is consumed as regroup")
	assert_signal_emit_count(InputRouter, "party_regroup_requested", 3)
	assert_signal_not_emitted(InputRouter, "unit_selected")


func test_hud_regroup_button_is_touch_friendly_and_blocks_world_clicks() -> void:
	var button: Button = _hud.get_regroup_button()
	assert_not_null(button)
	if button == null:
		return
	assert_eq(button.text, "Regroup")
	assert_true(button.custom_minimum_size.x >= 48.0, "Regroup width is touch-friendly")
	assert_true(button.custom_minimum_size.y >= 48.0, "Regroup height is touch-friendly")
	assert_eq(button.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(button.focus_mode, Control.FOCUS_NONE)

	watch_signals(InputRouter)
	var click_position: Vector2 = button.get_global_rect().get_center()
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = click_position
	assert_false(InputRouter.handle_event(click), "Regroup button blocks world clicks")
	assert_signal_not_emitted(InputRouter, "world_point_commanded")

	_enemy.global_position = Vector3(0.0, 0.0, 0.0)
	await _wait_physics_frames(3)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	button.pressed.emit()
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.EXPLORATION)
	assert_true(_main.is_regroup_grace_active())
	assert_eq(_hud.get_mode_badge_text(), "EXPLORATION")


func test_leash_ring_follows_active_unit_and_debug_toggle() -> void:
	var active: Unit = _main.get_active_unit()
	var ring: MeshInstance3D = active.get_node_or_null("%LeashRing") as MeshInstance3D
	assert_not_null(ring, "Unit should have a LeashRing node")
	if ring == null:
		return
	assert_true(active.is_leash_ring_visible(), "active unit shows leash ring by default")
	assert_almost_eq(active.get_leash_range(), 14.0, 0.0001)
	assert_almost_eq(ring.scale.x, 14.0, 0.0001)
	assert_almost_eq(ring.scale.z, 14.0, 0.0001)
	assert_false(_units[1].is_leash_ring_visible(), "inactive unit hides leash ring")

	TuningRegistry.set_value("party.leash_range", 21.5)
	assert_almost_eq(active.get_leash_range(), 21.5, 0.0001)
	assert_almost_eq(ring.scale.x, 21.5, 0.0001)
	assert_almost_eq(ring.scale.z, 21.5, 0.0001)

	TuningRegistry.set_value("debug.show_detection_rings", false)
	assert_false(active.is_leash_ring_visible(), "debug toggle hides leash ring")
	TuningRegistry.set_value("debug.show_detection_rings", true)
	assert_true(active.is_leash_ring_visible(), "debug toggle shows leash ring")

	_main.select_unit(2)
	assert_false(active.is_leash_ring_visible(), "deselected unit hides its leash ring")
	assert_true(_units[2].is_leash_ring_visible(), "new active unit shows its leash ring")


func test_ally_leash_disengages_and_grace_blocks_immediate_reaggro() -> void:
	TuningRegistry.set_value("party.regroup_cooldown", 1.0)
	TuningRegistry.set_value("unit.move_speed", 1.0)
	_enemy.global_position = Vector3(0.0, 0.0, 0.0)
	await _wait_physics_frames(3)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	var active: Unit = _main.get_active_unit()
	await _wait_physics_frames(2)
	assert_eq(_units[1].get_gambit_target(), _enemy, "ally engages before leash breaks")

	watch_signals(_main)
	_units[1].global_position = active.global_position + Vector3(0.0, 0.0, -14.5)
	await _wait_physics_frames(1)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.EXPLORATION)
	assert_signal_emitted_with_parameters(
		_main, "party_mode_changed", [PartyManager.PartyMode.EXPLORATION], 0
	)
	assert_true(_main.get_detected_enemies().is_empty(), "shared threat list cleared")
	assert_true(_main.is_regroup_grace_active(), "regroup grace timer started")
	assert_almost_eq(_main.get_regroup_cooldown_remaining(), 1.0, 0.25)
	for index: int in [1, 2, 3]:
		assert_null(_units[index].get_gambit_target(), "%s cancels combat target" % _units[index].name)
		assert_false(_units[index].is_gambit_move_active())
		assert_true(
			_units[index].is_following_formation(),
			"%s returns to formation" % _units[index].name
		)

	await _wait_physics_frames(20)
	assert_true(_main.is_regroup_grace_active())
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.EXPLORATION,
		"units ignore nearby enemies during grace"
	)
	assert_true(_main.get_detected_enemies().is_empty())
	for index: int in [1, 2, 3]:
		assert_null(_units[index].get_gambit_target())

	await _wait_physics_frames(55)
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.COMBAT,
		"party re-engages after regroup cooldown once back within leash"
	)


func test_active_far_from_all_enemies_disengages_and_allies_return_to_leader() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	var active: Unit = _main.get_active_unit()
	active.global_position = Vector3(0.0, 0.0, -8.0)
	await _wait_physics_frames(4)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	_units[3].global_position = Vector3(2.0, 0.0, -9.0)
	await _wait_physics_frames(2)
	assert_eq(_units[3].get_gambit_target(), _enemy, "ally still detects enemy")

	active.global_position = Vector3(-4.5, 0.0, 2.0)
	await _wait_physics_frames(1)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.EXPLORATION)
	assert_true(_main.get_detected_enemies().is_empty())
	assert_true(_main.is_regroup_grace_active())
	var far_ally: Unit = _units[3]
	var initial_distance: float = _flat_distance(
		far_ally.global_position, active.global_position
	)
	assert_gt(initial_distance, 10.0)
	for index: int in [1, 2, 3]:
		assert_null(_units[index].get_gambit_target())
		assert_true(_units[index].is_following_formation())
	await _wait_physics_frames(30)
	var later_distance: float = _flat_distance(far_ally.global_position, active.global_position)
	assert_lt(
		later_distance,
		initial_distance - 1.0,
		"unselected ally sprints back toward its formation slot"
	)


func test_regroup_command_forces_exploration_and_pauses_gambits_during_cooldown() -> void:
	TuningRegistry.set_value("party.regroup_cooldown", 0.5)
	TuningRegistry.set_value("unit.move_speed", 1.0)
	_enemy.global_position = Vector3(0.0, 0.0, 0.0)
	await _wait_physics_frames(3)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	await _wait_physics_frames(2)
	assert_eq(_units[1].get_gambit_target(), _enemy)

	watch_signals(_main)
	var r_event: InputEventKey = InputEventKey.new()
	r_event.physical_keycode = KEY_R
	r_event.pressed = true
	assert_true(InputRouter.handle_event(r_event))
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.EXPLORATION)
	assert_signal_emitted_with_parameters(
		_main, "party_mode_changed", [PartyManager.PartyMode.EXPLORATION], 0
	)
	assert_true(_main.is_regroup_grace_active())
	assert_gt(_main.get_regroup_cooldown_remaining(), 0.0)
	assert_eq(_hud.get_mode_badge_text(), "EXPLORATION")
	for index: int in [1, 2, 3]:
		assert_null(_units[index].get_gambit_target())
		assert_true(_units[index].is_following_formation())

	await _wait_physics_frames(15)
	assert_true(_main.is_regroup_grace_active())
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.EXPLORATION,
		"combat gambits stay paused during regroup cooldown"
	)
	assert_true(_main.get_detected_enemies().is_empty())
	for index: int in [1, 2, 3]:
		assert_null(_units[index].get_gambit_target())

	await _wait_physics_frames(30)
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.COMBAT,
		"party resumes combat after regroup cooldown elapses"
	)


func test_active_unit_finished_manual_move_ignores_shared_enemy_outside_own_detection() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	var active: Unit = _units[3]
	_main.select_unit(3)
	var approach_point: Vector3 = Vector3(3.0, 0.0, -7.0)
	active.move_to(approach_point)
	assert_true(await _wait_for_manual_arrival(active, 240), "approach move completes")
	await _wait_physics_frames(3)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	await _wait_physics_frames(90)
	assert_gt(active.get_attack_pulse_count(), 0, "active unit attacks inside its range")

	var retreat_point: Vector3 = Vector3(7.5, 0.0, -5.6)
	active.move_to(retreat_point)
	assert_true(active.is_manual_override_active())
	assert_true(await _wait_for_manual_arrival(active, 240), "retreat move completes")
	await _wait_physics_frames(90)
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.COMBAT,
		"party stays in combat while allies fight inside the leash"
	)
	assert_null(
		active.get_gambit_target(),
		"active unit ignores shared threat outside its own detection range"
	)
	assert_false(active.is_gambit_move_active(), "active unit does not walk back into combat")
	assert_lt(
		_flat_distance(active.global_position, retreat_point),
		0.6,
		"active unit remains at its manual destination"
	)
	assert_gt(
		_flat_distance(active.global_position, _enemy.global_position),
		active.get_detection_range(),
		"active unit stays outside its own detection range"
	)
	var ally_engaged: bool = false
	for index: int in [0, 1, 2]:
		if _units[index].get_gambit_target() == _enemy:
			ally_engaged = true
	assert_true(ally_engaged, "unselected allies keep using the shared threat list")


func _keep_single_training_dummy() -> void:
	var extra_enemy: Node = _main.get_node_or_null("Enemies/EnemyDummy2")
	if extra_enemy != null:
		extra_enemy.queue_free()
	if _enemy != null and _enemy.get_health_component() != null:
		_enemy.get_health_component().configure(10000)


func _wait_for_manual_arrival(unit: Unit, max_frames: int) -> bool:
	var frames_waited: int = 0
	while unit.is_manual_override_active() and frames_waited < max_frames:
		frames_waited += 1
		await get_tree().physics_frame
	return not unit.is_manual_override_active()


func _flat_distance(from: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	return Vector2(offset.x, offset.z).length()


func _wait_physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _remove_overrides_file() -> void:
	if FileAccess.file_exists(OVERRIDES_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDES_PATH))
