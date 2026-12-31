extends GutTest
## Integration tests for party selection and click-to-move commands.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const UNIT_COUNT: int = 4
const SELECT_KEYS: Array = [KEY_1, KEY_2, KEY_3, KEY_4]
const CLICK_WORLD_POINT: Vector3 = Vector3(6.0, 0.0, -4.0)

var _main: PartyManager = null
var _units: Array[Unit] = []


func before_each() -> void:
	TuningRegistry.reset_to_defaults()
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	_units.clear()
	for index in UNIT_COUNT:
		var unit: Unit = _main.get_node("Units/Unit%d" % (index + 1)) as Unit
		_units.append(unit)
	await _wait_physics_frames(5)


func test_default_selection_is_unit_one() -> void:
	assert_eq(_main.get_active_index(), 0)
	assert_eq(_main.get_active_unit(), _units[0])
	for index in UNIT_COUNT:
		var ring: MeshInstance3D = _units[index].get_node("%SelectionRing") as MeshInstance3D
		assert_eq(_units[index].is_selected(), index == 0, "unit %d selected" % (index + 1))
		assert_eq(ring.visible, index == 0, "unit %d ring visible" % (index + 1))


func test_key_actions_switch_active_unit_and_ring() -> void:
	for index in UNIT_COUNT:
		var action: StringName = StringName("select_unit_%d" % (index + 1))
		var key_event := InputEventKey.new()
		key_event.physical_keycode = SELECT_KEYS[index]
		key_event.pressed = true
		assert_true(
			InputMap.event_is_action(key_event, action),
			"%s is bound to key %d" % [action, index + 1]
		)
		_main._unhandled_input(key_event)
		assert_eq(_main.get_active_index(), index)
		for other in UNIT_COUNT:
			var ring: MeshInstance3D = _units[other].get_node("%SelectionRing") as MeshInstance3D
			assert_eq(_units[other].is_selected(), other == index, "unit %d selected" % (other + 1))
			assert_eq(ring.visible, other == index, "unit %d ring visible" % (other + 1))


func test_click_moves_selected_unit_and_followers_form_up() -> void:
	_main.select_unit(2)
	var start_positions: Array[Vector3] = []
	for unit in _units:
		start_positions.append(unit.global_position)
	assert_true(_click_ground(CLICK_WORLD_POINT), "click raycast should hit the ground")
	await _wait_physics_frames(30)
	assert_gt(
		_units[2].global_position.distance_to(start_positions[2]),
		1.0,
		"selected unit should have moved"
	)
	for index in [0, 1, 3]:
		assert_gt(
			_units[index].global_position.distance_to(start_positions[index]),
			0.25,
			"unselected unit %d should follow the active unit" % (index + 1)
		)
		assert_true(
			_units[index].is_following_formation(),
			"unselected unit %d uses a formation slot in EXPLORATION" % (index + 1)
		)
	assert_false(_units[2].is_following_formation(), "active unit does not follow formation")


func test_selected_unit_walks_to_clicked_point_and_stops() -> void:
	_main.select_unit(2)
	assert_true(_click_ground(CLICK_WORLD_POINT), "click raycast should hit the ground")
	await _wait_physics_frames(150)
	var unit: Unit = _units[2]
	assert_false(unit.is_moving(), "unit should stop on arrival")
	var offset := unit.global_position - CLICK_WORLD_POINT
	var flat_distance: float = Vector2(offset.x, offset.z).length()
	assert_lt(flat_distance, 0.25, "unit should arrive near the clicked point")
	assert_almost_eq(unit.global_position.y, 0.0, 0.001, "unit should stay on the ground plane")
	assert_almost_eq(unit.velocity.length(), 0.0, 0.001, "unit should have zero velocity")


func test_deselected_unit_cancels_order_and_follows_new_active() -> void:
	_main.select_unit(0)
	var target: Vector3 = Vector3(-8.0, 0.0, -4.0)
	assert_true(_click_ground(target), "click raycast should hit the ground")
	_main.select_unit(1)
	var new_active_position: Vector3 = _units[1].global_position
	await _wait_physics_frames(150)
	var first_unit: Unit = _units[0]
	var formation_target: Vector3 = first_unit.get_formation_target_position()
	assert_false(first_unit.is_selected(), "unit 1 is no longer selected")
	assert_true(first_unit.is_following_formation(), "unit 1 follows the new active unit")
	assert_lt(
		_flat_distance(first_unit.global_position, formation_target),
		0.3,
		"unit 1 settles into its formation slot"
	)
	assert_gt(
		_flat_distance(first_unit.global_position, target),
		2.0,
		"unit 1 does not continue its cancelled manual order"
	)
	assert_almost_eq(
		_units[1].global_position.distance_to(new_active_position),
		0.0,
		0.001,
		"newly selected unit 2 should not inherit the move order"
	)


func _flat_distance(from: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	return Vector2(offset.x, offset.z).length()


func _click_ground(world_point: Vector3) -> bool:
	var camera: Camera3D = _main.get_node("%Camera3D") as Camera3D
	var screen_position: Vector2 = camera.unproject_position(world_point)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen_position
	click.global_position = screen_position
	_main._unhandled_input(click)
	var active_unit: Unit = _main.get_active_unit()
	return active_unit != null and active_unit.is_moving()


func _wait_physics_frames(count: int) -> void:
	for _frame in count:
		await get_tree().physics_frame
