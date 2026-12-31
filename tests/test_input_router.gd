extends GutTest
## Unit tests for the adaptive InputRouter autoload.

const SELECT_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4]


func before_each() -> void:
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	InputRouter.configure_party(4, 0)
	InputRouter._set_input_mode(InputRouter.InputMode.DESKTOP)


func after_each() -> void:
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	InputRouter.configure_party(4, 0)
	InputRouter._set_input_mode(InputRouter.InputMode.DESKTOP)


func test_required_input_actions_and_bindings_exist() -> void:
	for index: int in SELECT_KEYS.size():
		var action: StringName = StringName("select_unit_%d" % (index + 1))
		assert_true(InputMap.has_action(action), "%s exists" % action)
		var key_event: InputEventKey = InputEventKey.new()
		key_event.physical_keycode = SELECT_KEYS[index]
		key_event.pressed = true
		assert_true(InputMap.event_is_action(key_event, action), "%s bound to key" % action)

	assert_true(InputMap.has_action(&"cycle_unit_next"))
	assert_true(InputMap.has_action(&"cycle_unit_prev"))
	assert_true(InputMap.has_action(&"move_x"))
	assert_true(InputMap.has_action(&"move_y"))

	var e_event: InputEventKey = InputEventKey.new()
	e_event.physical_keycode = KEY_E
	e_event.pressed = true
	assert_true(InputMap.event_is_action(e_event, &"cycle_unit_next"))
	var q_event: InputEventKey = InputEventKey.new()
	q_event.physical_keycode = KEY_Q
	q_event.pressed = true
	assert_true(InputMap.event_is_action(q_event, &"cycle_unit_prev"))

	var rb_event: InputEventJoypadButton = InputEventJoypadButton.new()
	rb_event.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb_event.pressed = true
	assert_true(InputMap.event_is_action(rb_event, &"cycle_unit_next"))
	var lb_event: InputEventJoypadButton = InputEventJoypadButton.new()
	lb_event.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb_event.pressed = true
	assert_true(InputMap.event_is_action(lb_event, &"cycle_unit_prev"))

	for axis_value: float in [1.0, -1.0]:
		var motion_x: InputEventJoypadMotion = InputEventJoypadMotion.new()
		motion_x.axis = JOY_AXIS_LEFT_X
		motion_x.axis_value = axis_value
		assert_true(InputMap.event_is_action(motion_x, &"move_x"), "move_x axis")
		var motion_y: InputEventJoypadMotion = InputEventJoypadMotion.new()
		motion_y.axis = JOY_AXIS_LEFT_Y
		motion_y.axis_value = axis_value
		assert_true(InputMap.event_is_action(motion_y, &"move_y"), "move_y axis")


func test_input_mode_changes_on_keyboard_gamepad_and_touch() -> void:
	watch_signals(InputRouter)
	assert_eq(InputRouter.get_input_mode(), InputRouter.InputMode.DESKTOP)

	var key_event: InputEventKey = InputEventKey.new()
	key_event.physical_keycode = KEY_F2
	key_event.pressed = true
	InputRouter.handle_event(key_event)
	assert_signal_not_emitted(InputRouter, "input_mode_changed", "desktop is already active")

	var gamepad_event: InputEventJoypadButton = InputEventJoypadButton.new()
	gamepad_event.button_index = JOY_BUTTON_START
	gamepad_event.pressed = true
	InputRouter.handle_event(gamepad_event)
	assert_eq(InputRouter.get_input_mode(), InputRouter.InputMode.GAMEPAD)
	assert_signal_emitted_with_parameters(
		InputRouter, "input_mode_changed", [InputRouter.InputMode.GAMEPAD], 0
	)

	InputRouter.handle_event(key_event)
	assert_eq(InputRouter.get_input_mode(), InputRouter.InputMode.DESKTOP)
	assert_signal_emitted_with_parameters(
		InputRouter, "input_mode_changed", [InputRouter.InputMode.DESKTOP], 1
	)

	var touch_event: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_event.position = Vector2(40.0, 40.0)
	touch_event.pressed = true
	InputRouter.handle_event(touch_event)
	assert_eq(InputRouter.get_input_mode(), InputRouter.InputMode.TOUCH)
	assert_eq(InputRouter.current_mode, InputRouter.InputMode.TOUCH)
	assert_signal_emitted_with_parameters(
		InputRouter, "input_mode_changed", [InputRouter.InputMode.TOUCH], 2
	)


func test_select_unit_keys_and_cycle_actions_emit_unit_selected() -> void:
	watch_signals(InputRouter)
	var key_2: InputEventKey = InputEventKey.new()
	key_2.physical_keycode = KEY_2
	key_2.pressed = true
	assert_true(InputRouter.handle_event(key_2), "select key is consumed")
	assert_signal_emitted_with_parameters(InputRouter, "unit_selected", [1], 0)

	var e_event: InputEventKey = InputEventKey.new()
	e_event.physical_keycode = KEY_E
	e_event.pressed = true
	assert_true(InputRouter.handle_event(e_event))
	assert_signal_emitted_with_parameters(InputRouter, "unit_selected", [2], 1)

	var rb_event: InputEventJoypadButton = InputEventJoypadButton.new()
	rb_event.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb_event.pressed = true
	assert_true(InputRouter.handle_event(rb_event))
	assert_signal_emitted_with_parameters(InputRouter, "unit_selected", [3], 2)

	assert_true(InputRouter.handle_event(e_event), "cycle wraps forward")
	assert_signal_emitted_with_parameters(InputRouter, "unit_selected", [0], 3)

	var lb_event: InputEventJoypadButton = InputEventJoypadButton.new()
	lb_event.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb_event.pressed = true
	assert_true(InputRouter.handle_event(lb_event), "cycle wraps backward")
	assert_signal_emitted_with_parameters(InputRouter, "unit_selected", [3], 4)
	assert_eq(InputRouter.get_active_index(), 3)


func test_pointer_click_and_touch_emit_world_point_commanded() -> void:
	watch_signals(InputRouter)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(60.0, 70.0)
	assert_true(InputRouter.handle_event(click))
	assert_signal_emitted_with_parameters(
		InputRouter, "world_point_commanded", [Vector2(60.0, 70.0)], 0
	)

	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(80.0, 90.0)
	assert_true(InputRouter.handle_event(touch))
	assert_signal_emitted_with_parameters(
		InputRouter, "world_point_commanded", [Vector2(80.0, 90.0)], 1
	)

	var emulated_click: InputEventMouseButton = InputEventMouseButton.new()
	emulated_click.device = InputEvent.DEVICE_ID_EMULATION
	emulated_click.button_index = MOUSE_BUTTON_LEFT
	emulated_click.pressed = true
	emulated_click.position = Vector2(80.0, 90.0)
	assert_false(InputRouter.handle_event(emulated_click), "emulated mouse click is ignored")
	assert_signal_emit_count(InputRouter, "world_point_commanded", 2)

	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(10.0, 10.0)
	assert_false(InputRouter.handle_event(release))
	assert_signal_emit_count(InputRouter, "world_point_commanded", 2)


func test_ui_controls_block_world_point_commanded() -> void:
	var blocker: Control = Control.new()
	blocker.position = Vector2(100.0, 100.0)
	blocker.size = Vector2(120.0, 120.0)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child_autofree(blocker)
	await get_tree().process_frame
	watch_signals(InputRouter)

	var blocked_click: InputEventMouseButton = InputEventMouseButton.new()
	blocked_click.button_index = MOUSE_BUTTON_LEFT
	blocked_click.pressed = true
	blocked_click.position = Vector2(150.0, 150.0)
	assert_false(InputRouter.handle_event(blocked_click), "UI blocks the world click")
	assert_signal_not_emitted(InputRouter, "world_point_commanded")

	blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	assert_true(InputRouter.handle_event(blocked_click), "ignored control lets click pass")
	assert_signal_emitted_with_parameters(
		InputRouter, "world_point_commanded", [Vector2(150.0, 150.0)]
	)


func test_joypad_left_stick_emits_directional_move_with_deadzone() -> void:
	watch_signals(InputRouter)
	var motion_x: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion_x.axis = JOY_AXIS_LEFT_X
	motion_x.axis_value = 1.0
	InputRouter.handle_event(motion_x)
	assert_signal_emitted_with_parameters(
		InputRouter, "directional_move", [Vector2(1.0, 0.0)], 0
	)

	motion_x.axis_value = 0.1
	InputRouter.handle_event(motion_x)
	assert_signal_emitted_with_parameters(
		InputRouter, "directional_move", [Vector2.ZERO], 1
	)

	motion_x.axis_value = 0.0
	InputRouter.handle_event(motion_x)

	var motion_y: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion_y.axis = JOY_AXIS_LEFT_Y
	motion_y.axis_value = -1.0
	InputRouter.handle_event(motion_y)
	assert_signal_emitted_with_parameters(
		InputRouter, "directional_move", [Vector2(0.0, -1.0)], 2
	)

	motion_y.axis_value = 0.0
	InputRouter.handle_event(motion_y)
	assert_signal_emitted_with_parameters(
		InputRouter, "directional_move", [Vector2.ZERO], 3
	)
