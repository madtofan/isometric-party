extends GutTest
## Integration tests for the isometric world, camera, navigation, and gamepad movement.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const EXPECTED_OBSTACLES: int = 4

var _main: PartyManager = null
var _units: Array[Unit] = []


func before_each() -> void:
	TuningRegistry.reset_to_defaults()
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	InputRouter._set_input_mode(InputRouter.InputMode.DESKTOP)
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	_units.clear()
	for index: int in 4:
		_units.append(_main.get_node("Units/Unit%d" % (index + 1)) as Unit)
	await _wait_physics_frames(5)


func after_each() -> void:
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	InputRouter._set_input_mode(InputRouter.InputMode.DESKTOP)


func test_world_has_ground_obstacles_baked_navmesh_and_isometric_camera() -> void:
	var region: NavigationRegion3D = _main.get_node("NavigationRegion3D") as NavigationRegion3D
	assert_not_null(region)
	var ground: StaticBody3D = region.get_node("Ground") as StaticBody3D
	assert_not_null(ground)
	var ground_mesh: MeshInstance3D = ground.get_node("GroundMesh") as MeshInstance3D
	assert_true(ground_mesh.mesh is PlaneMesh)
	if ground_mesh.mesh is PlaneMesh:
		var plane: PlaneMesh = ground_mesh.mesh as PlaneMesh
		assert_almost_eq(plane.size.x, 30.0, 0.001)
		assert_almost_eq(plane.size.y, 30.0, 0.001)
	assert_not_null(ground.get_node_or_null("GroundCollision"))

	var obstacles: Array[Node] = []
	for child: Node in region.get_children():
		if child is StaticBody3D and child != ground:
			obstacles.append(child)
	assert_eq(obstacles.size(), EXPECTED_OBSTACLES, "four box obstacles inside nav region")
	for obstacle: Node in obstacles:
		assert_not_null(obstacle.get_node_or_null("CollisionShape3D"))
		assert_not_null(obstacle.get_node_or_null("Mesh"))

	var nav_mesh: NavigationMesh = region.navigation_mesh
	assert_not_null(nav_mesh)
	assert_gt(nav_mesh.get_vertices().size(), 8, "navigation mesh is baked with obstacles")
	assert_gt(nav_mesh.get_polygon_count(), 8, "baked navmesh has obstacle cutouts")

	var camera: Camera3D = _main.get_node("%Camera3D") as Camera3D
	assert_eq(camera.projection, Camera3D.PROJECTION_ORTHOGONAL)
	assert_true(camera.current)
	assert_almost_eq(camera.rotation_degrees.x, -35.0, 0.5)
	assert_almost_eq(camera.rotation_degrees.y, 45.0, 0.5)
	assert_not_null(_main.get_node_or_null("DirectionalLight3D"))
	assert_not_null(_main.get_node_or_null("PartyHUD"))
	assert_not_null(_main.get_node_or_null("TuningDashboard"))


func test_gamepad_stick_moves_active_unit_and_followers_track() -> void:
	_main.select_unit(0)
	var start_positions: Array[Vector3] = []
	for unit: Unit in _units:
		start_positions.append(unit.global_position)
	_send_stick(Vector2(1.0, 0.0))
	await _wait_physics_frames(20)
	assert_gt(
		_units[0].global_position.distance_to(start_positions[0]),
		0.5,
		"active unit should move with the left stick"
	)
	for index: int in [1, 2, 3]:
		assert_gt(
			_units[index].global_position.distance_to(start_positions[index]),
			0.2,
			"unselected unit %d follows the active unit" % (index + 1)
		)
		assert_true(
			_units[index].is_following_formation(),
			"unselected unit %d is in formation" % (index + 1)
		)

	_send_stick(Vector2.ZERO)
	await _wait_physics_frames(2)
	var stopped_position: Vector3 = _units[0].global_position
	assert_false(_units[0].is_moving(), "unit stops when stick is released")
	await _wait_physics_frames(10)
	assert_almost_eq(
		_units[0].global_position.distance_to(stopped_position),
		0.0,
		0.001,
		"released stick leaves active unit stationary"
	)


func test_switching_units_with_cycle_actions_keeps_direct_move_on_new_active() -> void:
	_main.select_unit(0)
	_send_stick(Vector2(0.0, -1.0))
	await _wait_physics_frames(10)
	assert_true(_units[0].is_moving(), "active unit walks with stick")

	var e_event: InputEventKey = InputEventKey.new()
	e_event.physical_keycode = KEY_E
	e_event.pressed = true
	_main._unhandled_input(e_event)
	assert_eq(_main.get_active_index(), 1, "E cycles to the next unit")
	await _wait_physics_frames(2)
	assert_false(_units[0].is_manual_override_active(), "deselected unit stops taking direct input")
	assert_true(_units[0].is_following_formation(), "deselected unit falls into formation")
	var new_active_start: Vector3 = _units[1].global_position
	await _wait_physics_frames(15)
	assert_gt(
		_units[1].global_position.distance_to(new_active_start),
		0.3,
		"newly active unit responds to held stick"
	)
	_send_stick(Vector2.ZERO)
	await _wait_physics_frames(2)

	var q_event: InputEventKey = InputEventKey.new()
	q_event.physical_keycode = KEY_Q
	q_event.pressed = true
	_main._unhandled_input(q_event)
	assert_eq(_main.get_active_index(), 0, "Q cycles back to the previous unit")


func test_select_and_cycle_ring_highlight_follows_active_unit() -> void:
	var key_3: InputEventKey = InputEventKey.new()
	key_3.physical_keycode = KEY_3
	key_3.pressed = true
	_main._unhandled_input(key_3)
	assert_eq(_main.get_active_index(), 2)
	for index: int in 4:
		assert_eq(_units[index].is_selected(), index == 2)
		var ring: MeshInstance3D = _units[index].get_node("%SelectionRing") as MeshInstance3D
		assert_eq(ring.visible, index == 2, "selection ring for unit %d" % (index + 1))


func _send_stick(direction: Vector2) -> void:
	var motion_x: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion_x.axis = JOY_AXIS_LEFT_X
	motion_x.axis_value = direction.x
	InputRouter.handle_event(motion_x)
	var motion_y: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion_y.axis = JOY_AXIS_LEFT_Y
	motion_y.axis_value = direction.y
	InputRouter.handle_event(motion_y)


func _wait_physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame
