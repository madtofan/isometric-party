extends GutTest
## Tests the schema-driven TuningDashboard UI and its input blocking.

const DASHBOARD_SCENE: PackedScene = preload("res://scenes/ui/TuningDashboard.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const OVERRIDES_PATH: String = "user://tuning_overrides.json"
const TOGGLE_ACTION: StringName = &"toggle_tuning_dashboard"
const EXPECTED_CATEGORIES: Array[String] = [
	"Movement", "AI / Gambits", "Combat", "Debug"
]

var _dashboard: TuningDashboard = null


func before_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()
	_dashboard = DASHBOARD_SCENE.instantiate() as TuningDashboard
	add_child_autofree(_dashboard)


func after_each() -> void:
	_remove_overrides_file()
	TuningRegistry.reset_to_defaults()


func test_dashboard_generates_grouped_controls_from_schema() -> void:
	var drawer: PanelContainer = _dashboard.get_node("%Drawer") as PanelContainer
	assert_not_null(drawer)
	var sliders: Array[HSlider] = []
	var checks: Array[CheckButton] = []
	_collect_controls(drawer, sliders, checks)
	var expected_sliders: int = 0
	var expected_checks: int = 0
	for entry: Dictionary in TuningRegistry.get_entries():
		if str(entry.get("type", "")) == "bool":
			expected_checks += 1
		else:
			expected_sliders += 1
	assert_eq(sliders.size(), expected_sliders, "one slider for each numeric entry")
	assert_eq(checks.size(), expected_checks, "one check button for each bool entry")

	var categories: Dictionary = {}
	var controls_root: VBoxContainer = _dashboard.get_node("%ControlsRoot") as VBoxContainer
	for section: Node in controls_root.get_children():
		if section.has_meta("tuning_category"):
			categories[str(section.get_meta("tuning_category"))] = true
	for category: String in EXPECTED_CATEGORIES:
		assert_true(categories.has(category), "category '%s' should be grouped" % category)

	for key: String in TuningRegistry.get_keys():
		var control: Control = _dashboard.get_control_for_key(key)
		assert_not_null(control, "control should exist for '%s'" % key)
		if control == null:
			continue
		var entry: Dictionary = TuningRegistry.get_entry(key)
		if str(entry.get("type", "")) == "bool":
			assert_true(control is CheckButton, "'%s' should use CheckButton" % key)
		else:
			assert_true(control is HSlider, "'%s' should use HSlider" % key)
			var slider: HSlider = control as HSlider
			assert_almost_eq(slider.min_value, float(entry["min"]), 0.0001)
			assert_almost_eq(slider.max_value, float(entry["max"]), 0.0001)
			assert_almost_eq(slider.step, float(entry["step"]), 0.0001)
	assert_eq(_dashboard.get_value_text("unit.move_speed"), "6.0 m/s")
	assert_eq(_dashboard.get_value_text("unit.attack_range"), "1.8 m")
	assert_eq(_dashboard.get_value_text("debug.show_detection_rings"), "On")


func test_toggle_button_and_f1_action_toggle_drawer() -> void:
	assert_false(_dashboard.is_drawer_open(), "drawer should start collapsed")
	var toggle_button: Button = _dashboard.get_node("%ToggleButton") as Button
	assert_not_null(toggle_button)
	assert_eq(toggle_button.text, "Tuning")
	assert_true(toggle_button.custom_minimum_size.y >= 44.0, "button is touch-friendly")
	toggle_button.pressed.emit()
	assert_true(_dashboard.is_drawer_open(), "Tuning button opens the drawer")

	assert_true(InputMap.has_action(TOGGLE_ACTION), "toggle action is registered")
	var f1_event: InputEventKey = InputEventKey.new()
	f1_event.physical_keycode = KEY_F1
	f1_event.pressed = true
	assert_true(
		InputMap.event_is_action(f1_event, TOGGLE_ACTION),
		"F1 should trigger the toggle action"
	)
	var action_event: InputEventAction = InputEventAction.new()
	action_event.action = TOGGLE_ACTION
	action_event.pressed = true
	_dashboard._unhandled_input(action_event)
	assert_false(_dashboard.is_drawer_open(), "F1 action collapses the drawer")
	_dashboard._unhandled_input(action_event)
	assert_true(_dashboard.is_drawer_open(), "F1 action opens the drawer")
	var close_button: Button = _dashboard.get_node("%CloseButton") as Button
	close_button.pressed.emit()
	assert_false(_dashboard.is_drawer_open(), "Close button collapses the drawer")


func test_slider_and_toggle_update_registry_live() -> void:
	_dashboard.set_drawer_open(true)
	var slider: HSlider = _dashboard.get_control_for_key("unit.move_speed") as HSlider
	slider.value = 9.5
	assert_almost_eq(TuningRegistry.get_float("unit.move_speed"), 9.5, 0.0001)
	assert_eq(_dashboard.get_value_text("unit.move_speed"), "9.5 m/s")

	var check: CheckButton = (
		_dashboard.get_control_for_key("debug.show_detection_rings") as CheckButton
	)
	check.button_pressed = false
	assert_false(TuningRegistry.get_bool("debug.show_detection_rings"))
	assert_eq(_dashboard.get_value_text("debug.show_detection_rings"), "Off")


func test_registry_changes_sync_controls_and_labels() -> void:
	_dashboard.set_drawer_open(true)
	TuningRegistry.set_value("unit.detection_range", 22.5)
	var slider: HSlider = _dashboard.get_control_for_key("unit.detection_range") as HSlider
	assert_almost_eq(slider.value, 22.5, 0.0001)
	assert_eq(_dashboard.get_value_text("unit.detection_range"), "22.5 m")
	TuningRegistry.set_value("debug.show_detection_rings", false)
	var check: CheckButton = (
		_dashboard.get_control_for_key("debug.show_detection_rings") as CheckButton
	)
	assert_false(check.button_pressed)


func test_save_and_reset_buttons_persist_and_restore() -> void:
	_dashboard.set_drawer_open(true)
	var slider: HSlider = _dashboard.get_control_for_key("unit.move_speed") as HSlider
	slider.value = 11.0
	var save_button: Button = _dashboard.get_node("%SaveButton") as Button
	save_button.pressed.emit()
	assert_true(FileAccess.file_exists(OVERRIDES_PATH), "Save writes overrides file")
	var saved: Dictionary = _read_json(OVERRIDES_PATH) as Dictionary
	assert_almost_eq(float(saved.get("unit.move_speed", 0.0)), 11.0, 0.001)

	var reset_button: Button = _dashboard.get_node("%ResetButton") as Button
	reset_button.pressed.emit()
	assert_almost_eq(TuningRegistry.get_float("unit.move_speed"), 6.0, 0.0001)
	assert_almost_eq(slider.value, 6.0, 0.0001)
	assert_eq(_dashboard.get_value_text("unit.move_speed"), "6.0 m/s")
	var saved_after_reset: Dictionary = _read_json(OVERRIDES_PATH) as Dictionary
	assert_almost_eq(float(saved_after_reset.get("unit.move_speed", 0.0)), 6.0, 0.001)


func test_dashboard_consumes_mouse_and_touch_input() -> void:
	var drawer: PanelContainer = _dashboard.get_node("%Drawer") as PanelContainer
	assert_eq(drawer.mouse_filter, Control.MOUSE_FILTER_STOP)
	var stop_paths: Array[String] = [
		"%ToggleButton", "%CloseButton", "%SaveButton", "%ResetButton",
		"%Scroll", "%ControlsRoot",
	]
	for node_path: String in stop_paths:
		var control: Control = _dashboard.get_node(node_path) as Control
		assert_eq(
			control.mouse_filter,
			Control.MOUSE_FILTER_STOP,
			"'%s' should consume pointer input" % node_path
		)
	for key: String in TuningRegistry.get_keys():
		var control: Control = _dashboard.get_control_for_key(key)
		assert_eq(
			control.mouse_filter,
			Control.MOUSE_FILTER_STOP,
			"control for '%s' should consume pointer input" % key
		)
		var row: Control = control.get_parent() as Control
		assert_eq(row.mouse_filter, Control.MOUSE_FILTER_STOP)
		var value_label: Node = control.get_parent().find_child("ValueLabel", true, false)
		if value_label is Label:
			assert_eq((value_label as Label).mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_clicks_on_open_drawer_do_not_move_active_unit() -> void:
	var main: PartyManager = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(main)
	var dashboard: TuningDashboard = main.get_node("TuningDashboard") as TuningDashboard
	dashboard.set_drawer_open(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var drawer: PanelContainer = dashboard.get_node("%Drawer") as PanelContainer
	var click_position: Vector2 = drawer.get_global_rect().get_center()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = click_position
	click.global_position = click_position
	get_viewport().push_input(click)
	await get_tree().process_frame
	var active_unit: Unit = main.get_active_unit()
	assert_not_null(active_unit)
	assert_false(active_unit.is_moving(), "click inside drawer must not reach the 3D world")


func _collect_controls(
	node: Node, sliders: Array[HSlider], checks: Array[CheckButton]
) -> void:
	if node is HSlider:
		sliders.append(node as HSlider)
	elif node is CheckButton:
		checks.append(node as CheckButton)
	for child: Node in node.get_children():
		_collect_controls(child, sliders, checks)


func _read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		assert_not_null(file, "could not read '%s'" % path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


func _remove_overrides_file() -> void:
	if FileAccess.file_exists(OVERRIDES_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDES_PATH))
