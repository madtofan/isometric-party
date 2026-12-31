extends GutTest
## Tests the touch-friendly PartyHUD slots, highlighting, and adaptive badges.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")

var _main: PartyManager = null
var _hud: PartyHUD = null


func before_each() -> void:
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	InputRouter._set_input_mode(InputRouter.InputMode.DESKTOP)
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	_hud = _main.get_node("PartyHUD") as PartyHUD


func after_each() -> void:
	InputRouter._stick_x = 0.0
	InputRouter._stick_y = 0.0
	InputRouter._last_direction = Vector2.ZERO
	InputRouter._set_input_mode(InputRouter.InputMode.DESKTOP)


func test_hud_has_four_touch_friendly_slots_and_highlights_active_unit() -> void:
	assert_not_null(_hud)
	for index: int in 4:
		var button: Button = _hud.get_slot_button(index)
		assert_not_null(button, "slot %d exists" % (index + 1))
		if button == null:
			continue
		assert_true(button.custom_minimum_size.x >= 48.0, "slot width is touch-friendly")
		assert_true(button.custom_minimum_size.y >= 48.0, "slot height is touch-friendly")
		assert_eq(button.mouse_filter, Control.MOUSE_FILTER_STOP)
		assert_eq(button.focus_mode, Control.FOCUS_NONE)
	assert_true(_hud.is_slot_active(0), "first unit starts active")
	for index: int in [1, 2, 3]:
		assert_false(_hud.is_slot_active(index))

	_main.select_unit(2)
	assert_eq(_hud.get_active_index(), 2)
	for index: int in 4:
		var button: Button = _hud.get_slot_button(index)
		assert_eq(_hud.is_slot_active(index), index == 2)
		assert_eq(button.button_pressed, index == 2)


func test_pressing_slot_switches_active_unit() -> void:
	var slot_button: Button = _hud.get_slot_button(1)
	assert_not_null(slot_button)
	slot_button.pressed.emit()
	assert_eq(_main.get_active_index(), 1, "slot press selects that party member")
	assert_true(_hud.is_slot_active(1))
	assert_true(_main.get_active_unit().is_selected())
	assert_false((_main.get_node("Units/Unit1") as Unit).is_selected())


func test_badges_adapt_to_input_mode_changed() -> void:
	assert_eq(_hud.get_badge_text(0), "1")
	assert_eq(_hud.get_badge_text(3), "4")
	assert_eq(_hud.get_prev_badge_text(), "Q")
	assert_eq(_hud.get_next_badge_text(), "E")

	var right_stick: InputEventJoypadMotion = InputEventJoypadMotion.new()
	right_stick.axis = JOY_AXIS_RIGHT_X
	right_stick.axis_value = 1.0
	InputRouter.handle_event(right_stick)
	assert_eq(InputRouter.get_input_mode(), InputRouter.InputMode.GAMEPAD)
	assert_eq(_hud.get_badge_text(0), "A")
	assert_eq(_hud.get_badge_text(1), "B")
	assert_eq(_hud.get_badge_text(2), "X")
	assert_eq(_hud.get_badge_text(3), "Y")
	assert_eq(_hud.get_prev_badge_text(), "LB")
	assert_eq(_hud.get_next_badge_text(), "RB")

	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(30.0, 30.0)
	InputRouter.handle_event(touch)
	assert_eq(InputRouter.get_input_mode(), InputRouter.InputMode.TOUCH)
	assert_eq(_hud.get_badge_text(0), "")
	var badge: Label = _hud.get_slot_button(0).get_node("Badge") as Label
	assert_false(badge.visible, "key badges hide in touch mode")
	assert_eq(_hud.get_prev_badge_text(), "◀")
	assert_eq(_hud.get_next_badge_text(), "▶")

	var key_event: InputEventKey = InputEventKey.new()
	key_event.physical_keycode = KEY_F2
	key_event.pressed = true
	InputRouter.handle_event(key_event)
	assert_eq(InputRouter.get_input_mode(), InputRouter.InputMode.DESKTOP)
	assert_eq(_hud.get_badge_text(0), "1")
	assert_true(badge.visible)


func test_hud_consumes_pointer_input_and_blocks_world_commands() -> void:
	var root_control: Control = _hud.get_node("%HUDRoot") as Control
	var bottom_bar: PanelContainer = _hud.get_node("%BottomBar") as PanelContainer
	assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(bottom_bar.mouse_filter, Control.MOUSE_FILTER_STOP)

	var slot_button: Button = _hud.get_slot_button(2)
	var click_position: Vector2 = slot_button.get_global_rect().get_center()
	watch_signals(InputRouter)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = click_position
	assert_false(InputRouter.handle_event(click), "HUD slot blocks world clicks")
	assert_signal_not_emitted(InputRouter, "world_point_commanded")
	assert_false(_main.get_active_unit().is_moving(), "unit stays put after HUD click")


func test_slot_switching_uses_input_router_unit_selected_signal() -> void:
	watch_signals(InputRouter)
	var slot_button: Button = _hud.get_slot_button(3)
	slot_button.pressed.emit()
	assert_signal_emitted_with_parameters(InputRouter, "unit_selected", [3], 0)
	assert_eq(_hud.get_active_index(), 3)
	assert_eq(_main.get_active_index(), 3)
