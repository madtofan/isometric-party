extends GutTest
## Integration tests for the party Exploration/Combat state machine, formation
## following, shared enemy detection, and the HUD mode badge.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const ENEMY_DUMMY_SCENE: PackedScene = preload("res://scenes/units/EnemyDummy.tscn")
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
	var extra_enemy: Node = _main.get_node_or_null("Enemies/EnemyDummy2")
	if extra_enemy != null:
		extra_enemy.queue_free()
	if _enemy != null and _enemy.get_health_component() != null:
		_enemy.get_health_component().configure(10000)
	await _wait_physics_frames(5)


func after_each() -> void:
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	TuningRegistry.reset_to_defaults()
	_remove_overrides_file()


func test_party_starts_in_exploration_with_distinct_formation_slots() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.EXPLORATION)
	assert_eq(_hud.get_mode_badge_text(), "EXPLORATION")
	await _wait_physics_frames(150)

	var leader: Unit = _units[0]
	var seen_slots: Array[int] = []
	var followers: Array[Unit] = []
	for index: int in range(1, _units.size()):
		var follower: Unit = _units[index]
		followers.append(follower)
		assert_true(follower.is_following_formation(), "%s follows formation" % follower.name)
		assert_false(follower.is_selected())
		seen_slots.append(follower.get_formation_slot_index())
		var target: Vector3 = follower.get_formation_target_position()
		assert_lt(
			_flat_distance(follower.global_position, target),
			0.35,
			"%s reached its formation slot" % follower.name
		)
		assert_gt(
			_flat_distance(follower.global_position, leader.global_position),
			1.5,
			"%s does not overlap the leader" % follower.name
		)
	seen_slots.sort()
	assert_eq(seen_slots, [0, 1, 2], "followers occupy distinct formation slots")
	for first_index: int in followers.size():
		for second_index: int in range(first_index + 1, followers.size()):
			assert_gt(
				_flat_distance(
					followers[first_index].global_position,
					followers[second_index].global_position
				),
				1.0,
				"formation slots keep followers from overlapping"
			)
	assert_false(leader.is_following_formation(), "active unit never follows its own formation")

	var slot_zero_follower: Unit = null
	var slot_one_follower: Unit = null
	for follower: Unit in followers:
		if follower.get_formation_slot_index() == 0:
			slot_zero_follower = follower
		elif follower.get_formation_slot_index() == 1:
			slot_one_follower = follower
	assert_not_null(slot_zero_follower)
	assert_not_null(slot_one_follower)
	if slot_zero_follower == null or slot_one_follower == null:
		return
	assert_almost_eq(
		_flat_distance(slot_zero_follower.get_formation_target_position(), leader.global_position),
		2.5,
		0.1,
		"slot 0 sits behind the leader at party.follow_distance"
	)

	TuningRegistry.set_value("party.follow_distance", 4.0)
	TuningRegistry.set_value("party.formation_spacing", 3.0)
	assert_almost_eq(
		_flat_distance(slot_zero_follower.get_formation_target_position(), leader.global_position),
		4.0,
		0.1,
		"follow distance tuning moves the formation slot live"
	)
	assert_almost_eq(
		_flat_distance(slot_one_follower.get_formation_target_position(), leader.global_position),
		5.0,
		0.1,
		"formation spacing tuning widens lateral slots live"
	)


func test_any_unit_detection_switches_party_and_hud_to_combat() -> void:
	watch_signals(_main)
	TuningRegistry.set_value("unit.move_speed", 12.0)
	TuningRegistry.set_value("party.leash_range", 35.0)
	TuningRegistry.set_value("unit.detection_range", 17.0)
	await _wait_physics_frames(3)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	assert_signal_emitted_with_parameters(
		_main, "party_mode_changed", [PartyManager.PartyMode.COMBAT], 0
	)
	assert_eq(_hud.get_mode_badge_text(), "COMBAT")
	for unit: Unit in _units:
		assert_false(unit.is_following_formation(), "%s ignores formation in COMBAT" % unit.name)
	await _wait_physics_frames(240)
	for unit: Unit in _units:
		assert_eq(unit.get_gambit_target(), _enemy, "%s targets the detected enemy" % unit.name)
		assert_gt(unit.get_attack_pulse_count(), 0, "%s attacks in COMBAT" % unit.name)


func test_disengage_returns_to_exploration_after_tunable_delay() -> void:
	TuningRegistry.set_value("combat.disengage_delay", 0.5)
	TuningRegistry.set_value("unit.move_speed", 12.0)
	TuningRegistry.set_value("party.leash_range", 35.0)
	TuningRegistry.set_value("unit.detection_range", 17.0)
	await _wait_physics_frames(5)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	assert_eq(_hud.get_mode_badge_text(), "COMBAT")
	watch_signals(_main)
	_enemy.queue_free()
	await _wait_physics_frames(5)
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.COMBAT,
		"party stays engaged before the disengage delay elapses"
	)
	await _wait_physics_frames(15)
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.COMBAT,
		"party still engaged while delay is counting down"
	)
	await _wait_physics_frames(45)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.EXPLORATION)
	assert_signal_emitted_with_parameters(
		_main, "party_mode_changed", [PartyManager.PartyMode.EXPLORATION], 0
	)
	assert_eq(_hud.get_mode_badge_text(), "EXPLORATION")
	for index: int in range(1, _units.size()):
		assert_true(
			_units[index].is_following_formation(),
			"%s resumes formation following" % _units[index].name
		)
	assert_null(_units[0].get_gambit_target(), "active unit stops engaging after disengage")


func test_combat_gambit_activation_switches_party_immediately() -> void:
	watch_signals(_main)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.EXPLORATION)
	_units[1].combat_gambit_activated.emit(_enemy)
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	assert_signal_emitted_with_parameters(
		_main, "party_mode_changed", [PartyManager.PartyMode.COMBAT], 0
	)
	assert_true(_main.get_detected_enemies().has(_enemy))
	assert_eq(_hud.get_mode_badge_text(), "COMBAT")
	assert_null(
		_units[0].get_gambit_target(),
		"active unit does not engage enemies outside its own detection range"
	)


func test_party_engages_enemy_detected_by_another_unit_outside_own_range() -> void:
	TuningRegistry.set_value("party.leash_range", 25.0)
	var near_dummy: EnemyDummy = ENEMY_DUMMY_SCENE.instantiate() as EnemyDummy
	add_child_autofree(near_dummy)
	near_dummy.global_position = Vector3(12.0, 0.0, 5.0)
	near_dummy.get_health_component().configure(10000)
	var waited_frames: int = 0
	while (
		_main.get_party_mode() != PartyManager.PartyMode.COMBAT
		and waited_frames < 30
	):
		waited_frames += 1
		await get_tree().physics_frame
	assert_eq(_main.get_party_mode(), PartyManager.PartyMode.COMBAT)
	assert_true(_main.get_detected_enemies().has(near_dummy))
	assert_false(
		_units[0].get_detected_enemies().has(near_dummy),
		"unit 1 cannot see the dummy with its own detection area"
	)
	assert_eq(
		_units[3].get_gambit_target(),
		near_dummy,
		"unselected ally uses the party-wide detected enemy list"
	)
	assert_null(
		_units[0].get_gambit_target(),
		"active unit only engages enemies inside its own detection range"
	)


func _flat_distance(from: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	return Vector2(offset.x, offset.z).length()


func _wait_physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _remove_overrides_file() -> void:
	if FileAccess.file_exists(OVERRIDES_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDES_PATH))
