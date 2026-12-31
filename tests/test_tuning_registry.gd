extends GutTest
## Validates data/tuning_schema.json and the TuningRegistry autoload behavior.

const SCHEMA_PATH: String = "res://data/tuning_schema.json"
const REGISTRY_SCRIPT_PATH: String = "res://autoloads/tuning_registry.gd"
const OVERRIDES_PATH: String = "user://tuning_overrides.json"
const REQUIRED_FIELDS: Array[String] = [
	"label", "category", "type", "default", "min", "max", "step", "unit"
]
const EXPECTED_STARTER_VALUES: Dictionary = {
	"unit.move_speed": 6.0,
	"unit.detection_range": 10.0,
	"unit.attack_range": 1.8,
	"ai.gambit_tick_interval": 0.2,
	"party.follow_distance": 2.5,
	"party.formation_spacing": 1.8,
	"combat.disengage_delay": 2.0,
	"party.leash_range": 14.0,
	"party.regroup_cooldown": 2.5,
}


func before_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()


func after_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()


func test_schema_entries_have_min_le_default_le_max_and_step_gt_zero() -> void:
	var schema: Dictionary = _load_schema()
	assert_gt(schema.size(), 0, "schema should contain at least one entry")
	for raw_key: Variant in schema.keys():
		var key: String = str(raw_key)
		var entry: Dictionary = schema[raw_key] as Dictionary
		for field: String in REQUIRED_FIELDS:
			assert_true(entry.has(field), "%s should define '%s'" % [key, field])
		var type_name: String = str(entry.get("type", ""))
		assert_true(
			["float", "int", "bool"].has(type_name),
			"%s should use a supported type" % key
		)
		var min_value: float = float(entry.get("min", 0.0))
		var max_value: float = float(entry.get("max", 0.0))
		var step_value: float = float(entry.get("step", 0.0))
		var default_value: Variant = entry.get("default")
		var default_number: float = 1.0 if bool(default_value) else 0.0
		if type_name == "bool":
			assert_true(default_value is bool, "%s default should be a bool" % key)
		else:
			assert_true(
				typeof(default_value) == TYPE_FLOAT or typeof(default_value) == TYPE_INT,
				"%s default should be numeric" % key
			)
			default_number = float(default_value)
		assert_true(min_value <= default_number, "%s min <= default" % key)
		assert_true(default_number <= max_value, "%s default <= max" % key)
		assert_gt(step_value, 0.0, "%s step should be > 0" % key)


func test_schema_contains_expected_starter_entries() -> void:
	var schema: Dictionary = _load_schema()
	for key: String in EXPECTED_STARTER_VALUES.keys():
		assert_true(schema.has(key), "schema should contain '%s'" % key)
		var entry: Dictionary = schema[key] as Dictionary
		assert_almost_eq(
			float(entry.get("default", 0.0)),
			float(EXPECTED_STARTER_VALUES[key]),
			0.0001,
			"%s default" % key
		)
	assert_true(schema.has("debug.show_detection_rings"), "schema has debug toggle")
	var debug_entry: Dictionary = schema["debug.show_detection_rings"] as Dictionary
	assert_eq(str(debug_entry.get("type", "")), "bool")
	assert_true(bool(debug_entry.get("default", false)))
	assert_eq(str(debug_entry.get("category", "")), "Debug")


func test_registry_loads_schema_defaults() -> void:
	for key: String in EXPECTED_STARTER_VALUES.keys():
		assert_almost_eq(
			TuningRegistry.get_float(key),
			float(EXPECTED_STARTER_VALUES[key]),
			0.0001,
			"%s default loaded" % key
		)
	assert_true(TuningRegistry.get_bool("debug.show_detection_rings"))
	assert_true(TuningRegistry.has_key("unit.move_speed"))
	assert_false(TuningRegistry.has_key("unknown.key"))


func test_set_value_clamps_numeric_values_to_schema_bounds() -> void:
	TuningRegistry.set_value("unit.move_speed", -50.0)
	assert_almost_eq(TuningRegistry.get_float("unit.move_speed"), 1.0, 0.0001)
	TuningRegistry.set_value("unit.move_speed", 999.0)
	assert_almost_eq(TuningRegistry.get_float("unit.move_speed"), 20.0, 0.0001)
	TuningRegistry.set_value("unit.attack_range", 0.01)
	assert_almost_eq(TuningRegistry.get_float("unit.attack_range"), 0.5, 0.0001)
	TuningRegistry.set_value("unit.attack_range", 50.0)
	assert_almost_eq(TuningRegistry.get_float("unit.attack_range"), 10.0, 0.0001)
	TuningRegistry.set_value("ai.gambit_tick_interval", 0.0)
	assert_almost_eq(TuningRegistry.get_float("ai.gambit_tick_interval"), 0.05, 0.0001)
	TuningRegistry.set_value("ai.gambit_tick_interval", 10.0)
	assert_almost_eq(TuningRegistry.get_float("ai.gambit_tick_interval"), 1.0, 0.0001)
	TuningRegistry.set_value("party.follow_distance", 0.0)
	assert_almost_eq(TuningRegistry.get_float("party.follow_distance"), 1.0, 0.0001)
	TuningRegistry.set_value("party.follow_distance", 99.0)
	assert_almost_eq(TuningRegistry.get_float("party.follow_distance"), 8.0, 0.0001)
	TuningRegistry.set_value("party.formation_spacing", 0.0)
	assert_almost_eq(TuningRegistry.get_float("party.formation_spacing"), 0.8, 0.0001)
	TuningRegistry.set_value("party.formation_spacing", 99.0)
	assert_almost_eq(TuningRegistry.get_float("party.formation_spacing"), 5.0, 0.0001)
	TuningRegistry.set_value("combat.disengage_delay", 0.0)
	assert_almost_eq(TuningRegistry.get_float("combat.disengage_delay"), 0.5, 0.0001)
	TuningRegistry.set_value("combat.disengage_delay", 99.0)
	assert_almost_eq(TuningRegistry.get_float("combat.disengage_delay"), 10.0, 0.0001)
	TuningRegistry.set_value("party.leash_range", 0.0)
	assert_almost_eq(TuningRegistry.get_float("party.leash_range"), 6.0, 0.0001)
	TuningRegistry.set_value("party.leash_range", 99.0)
	assert_almost_eq(TuningRegistry.get_float("party.leash_range"), 35.0, 0.0001)
	TuningRegistry.set_value("party.regroup_cooldown", 0.0)
	assert_almost_eq(TuningRegistry.get_float("party.regroup_cooldown"), 0.5, 0.0001)
	TuningRegistry.set_value("party.regroup_cooldown", 99.0)
	assert_almost_eq(TuningRegistry.get_float("party.regroup_cooldown"), 8.0, 0.0001)


func test_value_changed_signal_reports_key_and_clamped_value() -> void:
	watch_signals(TuningRegistry)
	TuningRegistry.set_value("unit.move_speed", 123.0)
	assert_signal_emitted_with_parameters(
		TuningRegistry,
		"value_changed",
		["unit.move_speed", 20.0],
		0
	)
	TuningRegistry.set_value("debug.show_detection_rings", false)
	assert_signal_emitted_with_parameters(
		TuningRegistry,
		"value_changed",
		["debug.show_detection_rings", false],
		1
	)


func test_bool_values_toggle_through_registry() -> void:
	TuningRegistry.set_value("debug.show_detection_rings", false)
	assert_false(TuningRegistry.get_bool("debug.show_detection_rings"))
	TuningRegistry.set_value("debug.show_detection_rings", true)
	assert_true(TuningRegistry.get_bool("debug.show_detection_rings"))


func test_save_overrides_writes_file_and_new_registry_loads_it() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.5)
	TuningRegistry.set_value("debug.show_detection_rings", false)
	TuningRegistry.save_overrides()
	assert_true(FileAccess.file_exists(OVERRIDES_PATH), "overrides file should exist")
	var saved: Dictionary = _read_json(OVERRIDES_PATH)
	assert_almost_eq(float(saved.get("unit.move_speed", 0.0)), 12.5, 0.001)
	assert_false(bool(saved.get("debug.show_detection_rings", true)))
	var reloaded: Variant = load(REGISTRY_SCRIPT_PATH).new()
	add_child_autofree(reloaded)
	assert_almost_eq(float(reloaded.call("get_float", "unit.move_speed")), 12.5, 0.001)
	assert_false(bool(reloaded.call("get_bool", "debug.show_detection_rings")))
	assert_almost_eq(float(reloaded.call("get_float", "unit.attack_range")), 1.8, 0.001)


func test_saved_overrides_are_clamped_when_loaded() -> void:
	_write_overrides({"unit.move_speed": 500.0, "unit.detection_range": -10.0})
	var reloaded: Variant = load(REGISTRY_SCRIPT_PATH).new()
	add_child_autofree(reloaded)
	assert_almost_eq(float(reloaded.call("get_float", "unit.move_speed")), 20.0, 0.001)
	assert_almost_eq(float(reloaded.call("get_float", "unit.detection_range")), 1.0, 0.001)


func test_reset_to_defaults_restores_values_and_emits_changes() -> void:
	TuningRegistry.set_value("unit.move_speed", 15.0)
	TuningRegistry.set_value("debug.show_detection_rings", false)
	watch_signals(TuningRegistry)
	TuningRegistry.reset_to_defaults()
	assert_almost_eq(TuningRegistry.get_float("unit.move_speed"), 6.0, 0.0001)
	assert_true(TuningRegistry.get_bool("debug.show_detection_rings"))
	assert_signal_emitted_with_parameters(
		TuningRegistry, "value_changed", ["unit.move_speed", 6.0], 0
	)
	assert_signal_emitted_with_parameters(
		TuningRegistry, "value_changed", ["debug.show_detection_rings", true], 1
	)


func _load_schema() -> Dictionary:
	var parsed: Variant = _read_json(SCHEMA_PATH)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		assert_not_null(file, "could not read '%s'" % path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_not_null(parsed, "'%s' should contain valid JSON" % path)
	return parsed


func _write_overrides(values: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(OVERRIDES_PATH, FileAccess.WRITE)
	assert_not_null(file, "could not write test overrides")
	if file == null:
		return
	file.store_string(JSON.stringify(values, "\t"))
	file.close()


func _remove_overrides_file() -> void:
	if FileAccess.file_exists(OVERRIDES_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDES_PATH))
