extends GutTest
## Integration tests for Gambit resources, detection spheres, manual override,
## and autonomous engagement of the dummy enemy.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const ENEMY_DUMMY_SCENE: PackedScene = preload("res://scenes/units/EnemyDummy.tscn")
const OVERRIDES_PATH: String = "user://tuning_overrides.json"
const ENEMY_LAYER_MASK: int = 4
const PARTY_LAYER_MASK: int = 2
const UNIT_COUNT: int = 4

var _main: PartyManager = null
var _units: Array[Unit] = []
var _enemy: EnemyDummy = null


func before_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	_units.clear()
	for index: int in UNIT_COUNT:
		_units.append(_main.get_node("Units/Unit%d" % (index + 1)) as Unit)
	_enemy = _main.get_node_or_null("Enemies/EnemyDummy") as EnemyDummy
	var extra_enemy: Node = _main.get_node_or_null("Enemies/EnemyDummy2")
	if extra_enemy != null:
		extra_enemy.queue_free()
	if _enemy != null and _enemy.get_health_component() != null:
		_enemy.get_health_component().configure(10000)
	await _wait_physics_frames(5)


func after_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()


func test_gambit_rule_defaults_and_profile_evaluates_top_to_bottom() -> void:
	var default_rule: GambitRule = GambitRule.new()
	assert_true(default_rule.enabled)
	assert_eq(default_rule.condition_id, "cond_enemy_nearest")
	assert_eq(default_rule.action_id, "act_attack")

	var engage: GambitRule = GambitRule.new()
	var hold: GambitRule = GambitRule.new()
	hold.condition_id = "cond_self_idle"
	hold.action_id = "act_hold"
	var profile: GambitProfile = GambitProfile.new()
	profile.rules = [engage, hold]
	assert_eq(profile.rules.size(), 2)
	var evaluator: GambitEvaluator = GambitEvaluator.new()
	var actor: Node3D = Node3D.new()
	add_child_autofree(actor)
	var enemy: Node3D = Node3D.new()
	add_child_autofree(enemy)
	enemy.global_position = Vector3(0.0, 0.0, -3.0)
	var enemy_context: Dictionary = {
		"detected_enemies": [enemy],
		"is_idle": true,
	}
	var no_enemy_idle_context: Dictionary = {
		"detected_enemies": [],
		"is_idle": true,
	}
	var no_enemy_busy_context: Dictionary = {
		"detected_enemies": [],
		"is_idle": false,
	}

	assert_eq(
		profile.select_rule(evaluator, actor, enemy_context),
		engage,
		"first matching rule wins"
	)
	assert_eq(
		profile.select_rule(evaluator, actor, no_enemy_idle_context),
		hold,
		"idle fallback rule matches next"
	)
	assert_null(
		profile.select_rule(evaluator, actor, no_enemy_busy_context),
		"no match when busy without enemies"
	)

	engage.enabled = false
	assert_eq(
		profile.select_rule(evaluator, actor, enemy_context),
		hold,
		"disabled rules are skipped"
	)
	engage.enabled = true
	assert_eq(
		profile.select_rule(evaluator, actor, enemy_context),
		engage,
		"re-enabled rule wins again"
	)


func test_unit_uses_default_profile_preset() -> void:
	var profile: GambitProfile = _units[0].gambit_profile
	assert_not_null(profile, "Unit should carry a GambitProfile")
	if profile == null:
		return
	assert_eq(profile.rules.size(), 2)
	var engage_rule: GambitRule = profile.rules[0]
	assert_true(engage_rule.enabled)
	assert_eq(engage_rule.condition_id, "cond_enemy_nearest")
	assert_eq(engage_rule.action_id, "act_attack")
	var hold_rule: GambitRule = profile.rules[1]
	assert_true(hold_rule.enabled)
	assert_eq(hold_rule.condition_id, "cond_self_idle")
	assert_eq(hold_rule.action_id, "act_hold")


func test_detection_area_sphere_tracks_detection_range_and_enemy_layer() -> void:
	var unit: Unit = _units[0]
	var area: Area3D = unit.get_node_or_null("%DetectionArea") as Area3D
	assert_not_null(area, "Unit should have a DetectionArea node")
	var shape_node: CollisionShape3D = unit.get_node_or_null("%DetectionShape") as CollisionShape3D
	assert_not_null(shape_node, "DetectionArea should contain a DetectionShape")
	if area == null or shape_node == null:
		return
	assert_true(shape_node.shape is SphereShape3D, "DetectionArea uses a SphereShape3D")
	assert_eq(area.collision_mask, ENEMY_LAYER_MASK, "DetectionArea scans the enemies layer")
	assert_true(area.monitoring, "DetectionArea must monitor overlapping bodies")
	assert_almost_eq(unit.get_detection_area_radius(), 10.0, 0.0001)

	TuningRegistry.set_value("unit.detection_range", 15.5)
	assert_almost_eq(unit.get_detection_area_radius(), 15.5, 0.0001)
	assert_almost_eq((shape_node.shape as SphereShape3D).radius, 15.5, 0.0001)
	TuningRegistry.set_value("unit.detection_range", 4.0)
	assert_almost_eq(unit.get_detection_area_radius(), 4.0, 0.0001)


func test_gambit_timer_follows_tick_interval_tuning() -> void:
	var unit: Unit = _units[0]
	var timer: Timer = unit.get_node_or_null("%GambitTimer") as Timer
	assert_not_null(timer, "Unit should have a GambitTimer node")
	if timer == null:
		return
	assert_false(timer.one_shot, "Gambit timer repeats")
	assert_false(timer.is_stopped(), "Gambit timer is running")
	assert_almost_eq(unit.get_gambit_tick_interval(), 0.2, 0.0001)
	assert_almost_eq(timer.wait_time, 0.2, 0.0001)

	TuningRegistry.set_value("ai.gambit_tick_interval", 0.05)
	assert_almost_eq(unit.get_gambit_tick_interval(), 0.05, 0.0001)
	assert_almost_eq(timer.wait_time, 0.05, 0.0001)
	assert_lte(timer.time_left, 0.0501, "timer restarts with the new interval")

	TuningRegistry.set_value("ai.gambit_tick_interval", 0.5)
	assert_almost_eq(timer.wait_time, 0.5, 0.0001)
	assert_lte(timer.time_left, 0.5001)


func test_enemy_dummy_is_distinct_red_on_enemies_layer_and_out_of_range() -> void:
	assert_not_null(_enemy, "Main should place an EnemyDummy under Enemies")
	if _enemy == null:
		return
	assert_true(_enemy.is_in_group("enemies"), "dummy belongs to the enemies group")
	assert_eq(_enemy.collision_layer, ENEMY_LAYER_MASK, "dummy sits on the enemies layer")
	assert_eq(_enemy.collision_layer & PARTY_LAYER_MASK, 0, "dummy is not on the party layer")
	var body_mesh: MeshInstance3D = _enemy.get_node_or_null("BodyMesh") as MeshInstance3D
	assert_not_null(body_mesh)
	if body_mesh != null:
		var material: StandardMaterial3D = body_mesh.material_override as StandardMaterial3D
		assert_not_null(material)
		if material != null:
			var color: Color = material.albedo_color
			assert_gt(color.r, color.g + 0.3, "dummy body is distinctly red")
			assert_gt(color.r, color.b + 0.3, "dummy body is distinctly red")
	var detection_range: float = TuningRegistry.get_float("unit.detection_range")
	for unit: Unit in _units:
		var flat_distance: float = _flat_distance(unit.global_position, _enemy.global_position)
		assert_gt(
			flat_distance,
			detection_range,
			"%s starts outside the dummy's 10m detection range" % unit.name
		)


func test_party_stays_in_exploration_and_holds_gambits_while_enemy_is_outside_range() -> void:
	var start_position: Vector3 = _units[0].global_position
	await _wait_physics_frames(30)
	assert_eq(
		_main.get_party_mode(),
		PartyManager.PartyMode.EXPLORATION,
		"no detection keeps the party in EXPLORATION"
	)
	for index: int in _units.size():
		var unit: Unit = _units[index]
		assert_false(unit.is_gambit_move_active(), "unit %d should not chase" % (index + 1))
		assert_null(unit.get_gambit_target())
		assert_eq(unit.get_attack_pulse_count(), 0)
		if index == 0:
			assert_almost_eq(
				unit.global_position.distance_to(start_position),
				0.0,
				0.001,
				"active unit holds position"
			)
		else:
			assert_true(
				unit.is_following_formation(),
				"unselected unit %d follows formation" % (index + 1)
			)


func test_raising_detection_range_triggers_autonomous_engage_and_attack() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	await _wait_physics_frames(20)
	for unit: Unit in _units:
		assert_null(unit.get_gambit_target(), "no aggro before range is raised")

	TuningRegistry.set_value("party.leash_range", 35.0)
	TuningRegistry.set_value("unit.detection_range", 17.0)
	await _wait_physics_frames(240)
	var attack_range: float = TuningRegistry.get_float("unit.attack_range")
	for unit: Unit in _units:
		assert_eq(unit.get_gambit_target(), _enemy, "%s should target the dummy" % unit.name)
		assert_gt(unit.get_attack_pulse_count(), 0, "%s should attack the dummy" % unit.name)
		assert_false(unit.is_gambit_move_active(), "%s stops chasing in attack range" % unit.name)
		var flat_distance: float = _flat_distance(unit.global_position, _enemy.global_position)
		assert_almost_eq(
			flat_distance,
			attack_range,
			0.25,
			"%s stops at attack range" % unit.name
		)


func test_walking_into_default_range_triggers_gambits_after_manual_arrival() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	var active: Unit = _units[3]
	_main.select_unit(3)
	var approach_point: Vector3 = Vector3(3.0, 0.0, -7.0)
	assert_true(_click_ground(approach_point), "click should issue a manual move order")
	assert_true(active.is_manual_override_active(), "manual move pauses gambits")
	var arrived: bool = await _wait_for_manual_arrival(active, 240)
	assert_true(arrived, "manual move should finish")
	assert_lt(
		_flat_distance(active.global_position, approach_point),
		0.25,
		"unit reached the clicked point"
	)
	await _wait_physics_frames(180)
	assert_eq(active.get_gambit_target(), _enemy, "gambit aggro after walking into range")
	assert_gt(active.get_attack_pulse_count(), 0, "resumed gambit attacks the dummy")
	assert_almost_eq(
		_flat_distance(active.global_position, _enemy.global_position),
		TuningRegistry.get_float("unit.attack_range"),
		0.25,
		"unit closes to attack range"
	)


func test_manual_move_pauses_gambits_until_destination_while_allies_engage() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	var active: Unit = _units[0]
	_main.select_unit(0)
	var manual_destination: Vector3 = Vector3(-4.5, 0.0, -6.0)
	assert_true(_click_ground(manual_destination), "click should issue a manual move order")
	assert_true(active.is_manual_override_active())
	TuningRegistry.set_value("unit.detection_range", 20.0)
	await _wait_physics_frames(24)
	assert_true(active.is_manual_override_active(), "manual override persists while walking")
	assert_null(active.get_gambit_target(), "paused gambits hold no target during manual move")
	assert_eq(active.get_attack_pulse_count(), 0, "paused gambits do not attack")
	assert_gt(
		_flat_distance(active.global_position, manual_destination),
		0.25,
		"manual move should not have reached the destination yet"
	)
	var arrived: bool = await _wait_for_manual_arrival(active, 120)
	assert_true(arrived, "manual move should finish")
	assert_lt(
		_flat_distance(active.global_position, manual_destination),
		0.25,
		"unit arrived at the manual destination before resuming gambits"
	)
	var unselected_engaged: bool = false
	for index: int in [1, 2, 3]:
		if _units[index].get_gambit_target() == _enemy:
			unselected_engaged = true
	assert_true(unselected_engaged, "unselected units continue running their gambits")
	await _wait_physics_frames(240)
	assert_eq(active.get_gambit_target(), _enemy, "gambits resume after arrival")
	assert_gt(active.get_attack_pulse_count(), 0, "resumed gambit attacks after arrival")


func test_nearest_enemy_condition_prefers_closest_enemy() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	TuningRegistry.set_value("unit.detection_range", 30.0)
	var near_dummy: EnemyDummy = ENEMY_DUMMY_SCENE.instantiate() as EnemyDummy
	add_child_autofree(near_dummy)
	near_dummy.global_position = Vector3(4.5, 0.0, -4.0)
	near_dummy.get_health_component().configure(10000)
	var unit: Unit = _units[3]
	await _wait_physics_frames(180)
	assert_eq(
		unit.get_gambit_target(), near_dummy, "enemy_nearest condition picks the closer dummy"
	)
	assert_gt(unit.get_attack_pulse_count(), 0, "unit attacks the closer dummy")
	assert_almost_eq(
		_flat_distance(unit.global_position, near_dummy.global_position),
		TuningRegistry.get_float("unit.attack_range"),
		0.25
	)


func _wait_for_manual_arrival(unit: Unit, max_frames: int) -> bool:
	var frames_waited: int = 0
	while unit.is_manual_override_active() and frames_waited < max_frames:
		frames_waited += 1
		await get_tree().physics_frame
	return not unit.is_manual_override_active()


func _flat_distance(from: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	return Vector2(offset.x, offset.z).length()


func _click_ground(world_point: Vector3) -> bool:
	var camera: Camera3D = _main.get_node("%Camera3D") as Camera3D
	var screen_position: Vector2 = camera.unproject_position(world_point)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen_position
	click.global_position = screen_position
	_main._unhandled_input(click)
	var active_unit: Unit = _main.get_active_unit()
	return active_unit != null and active_unit.is_moving()


func _wait_physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _remove_overrides_file() -> void:
	if FileAccess.file_exists(OVERRIDES_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDES_PATH))
