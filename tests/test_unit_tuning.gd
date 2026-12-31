extends GutTest
## Ensures live tuning values reach gameplay units through TuningRegistry.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const OVERRIDES_PATH: String = "user://tuning_overrides.json"

var _main: PartyManager = null
var _unit: Unit = null


func before_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	_unit = _main.get_active_unit()


func after_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()


func test_unit_move_speed_reads_registry_default() -> void:
	assert_not_null(_unit)
	assert_almost_eq(
		_unit.get_move_speed(),
		TuningRegistry.get_float("unit.move_speed"),
		0.0001
	)


func test_unit_move_speed_updates_live_when_registry_changes() -> void:
	assert_not_null(_unit)
	TuningRegistry.set_value("unit.move_speed", 12.0)
	assert_almost_eq(_unit.get_move_speed(), 12.0, 0.0001)
	TuningRegistry.set_value("unit.move_speed", 3.0)
	assert_almost_eq(_unit.get_move_speed(), 3.0, 0.0001)
	TuningRegistry.reset_to_defaults()
	assert_almost_eq(_unit.get_move_speed(), 6.0, 0.0001)


func test_detection_ring_follows_tuning_range_and_visibility() -> void:
	assert_not_null(_unit)
	var ring: MeshInstance3D = _unit.get_node("%DetectionRing") as MeshInstance3D
	assert_not_null(ring, "Unit should have a DetectionRing node")
	if ring == null:
		return
	assert_true(_unit.is_detection_ring_visible(), "detection ring shown by default")
	assert_almost_eq(_unit.get_detection_range(), 10.0, 0.0001)
	assert_almost_eq(ring.scale.x, 10.0, 0.0001)
	assert_almost_eq(ring.scale.z, 10.0, 0.0001)

	TuningRegistry.set_value("unit.detection_range", 4.5)
	assert_almost_eq(_unit.get_detection_range(), 4.5, 0.0001)
	assert_almost_eq(ring.scale.x, 4.5, 0.0001)
	assert_almost_eq(ring.scale.z, 4.5, 0.0001)

	TuningRegistry.set_value("debug.show_detection_rings", false)
	assert_false(_unit.is_detection_ring_visible(), "toggle hides the ring")
	TuningRegistry.set_value("debug.show_detection_rings", true)
	assert_true(_unit.is_detection_ring_visible(), "toggle shows the ring")

	TuningRegistry.reset_to_defaults()
	assert_almost_eq(ring.scale.x, 10.0, 0.0001)
	assert_true(_unit.is_detection_ring_visible())


func _remove_overrides_file() -> void:
	if FileAccess.file_exists(OVERRIDES_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDES_PATH))
