extends GutTest
## Stage 6 integration tests: HealthComponent, attack cooldown damage, healer
## Gambit, dungeon rooms + boss AoE telegraph, victory/loot modal, and PrepMenu
## shard upgrades.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const UNIT_SCENE: PackedScene = preload("res://scenes/units/Unit.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/units/EnemyDummy.tscn")
const PREP_MENU_SCENE: PackedScene = preload("res://scenes/ui/PrepMenu.tscn")
const HEALTH_COMPONENT_SCRIPT: Script = preload(
	"res://scripts/components/health_component.gd"
)
const OVERRIDES_PATH: String = "user://tuning_overrides.json"

var _main: PartyManager = null


class MockParty:
	extends Node3D

	var units: Array[Unit] = []

	func get_units() -> Array[Unit]:
		return units


func before_each() -> void:
	get_tree().paused = false
	_remove_file(OVERRIDES_PATH)
	_remove_file(GameSession.SAVE_PATH)
	TuningRegistry.reset_to_defaults()
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)
	GameSession.reset_progress(false)


func after_each() -> void:
	get_tree().paused = false
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	_main = null
	_remove_file(OVERRIDES_PATH)
	_remove_file(GameSession.SAVE_PATH)
	TuningRegistry.reset_to_defaults()
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)
	GameSession.reset_progress(false)


func test_schema_defines_combat_attack_cooldown_boss_hp_and_enemy_hp() -> void:
	var cooldown: Dictionary = TuningRegistry.get_entry("combat.attack_cooldown")
	assert_eq(str(cooldown.get("category", "")), "Combat")
	assert_eq(str(cooldown.get("type", "")), "float")
	assert_almost_eq(float(cooldown.get("default", 0.0)), 1.2, 0.0001)
	assert_almost_eq(float(cooldown.get("min", 0.0)), 0.3, 0.0001)
	assert_almost_eq(float(cooldown.get("max", 0.0)), 5.0, 0.0001)
	assert_almost_eq(float(cooldown.get("step", 0.0)), 0.1, 0.0001)
	assert_eq(str(cooldown.get("unit", "")), "s")

	var boss_hp: Dictionary = TuningRegistry.get_entry("combat.boss_hp")
	assert_eq(str(boss_hp.get("category", "")), "Combat")
	assert_eq(str(boss_hp.get("type", "")), "int")
	assert_eq(int(boss_hp.get("default", 0)), 200)
	assert_eq(int(boss_hp.get("min", 0)), 50)
	assert_eq(int(boss_hp.get("max", 0)), 1000)
	assert_eq(int(boss_hp.get("step", 0)), 25)
	assert_eq(str(boss_hp.get("unit", "")), "hp")

	var enemy_hp: Dictionary = TuningRegistry.get_entry("combat.enemy_hp")
	assert_eq(str(enemy_hp.get("category", "")), "Combat")
	assert_eq(str(enemy_hp.get("type", "")), "int")
	assert_eq(int(enemy_hp.get("default", 0)), 50)
	assert_eq(int(enemy_hp.get("min", 0)), 10)
	assert_eq(int(enemy_hp.get("max", 0)), 300)
	assert_eq(int(enemy_hp.get("step", 0)), 10)
	assert_eq(str(enemy_hp.get("unit", "")), "hp")


func test_health_component_damage_heal_signals_and_floating_bar() -> void:
	var owner_node: Node3D = Node3D.new()
	add_child_autofree(owner_node)
	var health: HealthComponent = HEALTH_COMPONENT_SCRIPT.new() as HealthComponent
	owner_node.add_child(health)
	health.configure(80)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(health.max_hp, 80)
	assert_eq(health.current_hp, 80)
	assert_not_null(health.get_hp_bar(), "floating 3D HP bar is created")
	if health.get_hp_bar() != null:
		assert_eq(health.get_hp_bar().name, "HPBar")

	watch_signals(health)
	assert_eq(health.take_damage(30), 30)
	assert_eq(health.current_hp, 50)
	assert_signal_emitted_with_parameters(health, "health_changed", [50, 80], 0)
	assert_eq(health.heal(15), 15)
	assert_eq(health.current_hp, 65)
	assert_eq(health.get_hp_ratio(), 0.8125)
	assert_eq(health.take_damage(999), 65)
	assert_eq(health.current_hp, 0)
	assert_false(health.is_alive())
	assert_signal_emitted(health, "died")
	assert_eq(health.heal(10), 0, "dead targets cannot be healed")
	assert_signal_emit_count(health, "died", 1)
	health.take_damage(10)
	assert_signal_emit_count(health, "died", 1, "death only fires once")


func test_unit_attack_deals_attack_power_damage_on_cooldown() -> void:
	TuningRegistry.set_value("combat.attack_cooldown", 0.3)
	var unit: Unit = UNIT_SCENE.instantiate() as Unit
	add_child_autofree(unit)
	var timer: Timer = unit.get_node("%GambitTimer") as Timer
	timer.stop()
	var loadout: UnitLoadout = UnitLoadout.new()
	loadout.unit_id = "tester"
	loadout.display_name = "Tester"
	loadout.max_hp = 100
	loadout.attack_power = 17
	loadout.gambit_profile = GambitProfile.new()
	var attack_rule: GambitRule = GambitRule.new()
	attack_rule.condition_id = "cond_enemy_nearest"
	attack_rule.action_id = "act_attack"
	loadout.gambit_profile.add_rule(attack_rule)
	unit.apply_loadout(loadout)
	unit.global_position = Vector3.ZERO

	var enemy: EnemyDummy = ENEMY_SCENE.instantiate() as EnemyDummy
	add_child_autofree(enemy)
	enemy.global_position = Vector3(1.0, 0.0, 0.0)
	enemy.get_health_component().configure(100)

	unit.set_party_mode(Unit.PARTY_MODE_COMBAT)
	assert_eq(enemy.get_current_hp(), 83, "first attack hits for attack_power")
	assert_eq(unit.get_attack_pulse_count(), 1)
	unit._evaluate_gambits()
	assert_eq(enemy.get_current_hp(), 83, "cooldown blocks an immediate second attack")
	assert_eq(unit.get_attack_pulse_count(), 1)

	await _wait_physics_frames(25)
	unit._evaluate_gambits()
	assert_eq(unit.get_attack_pulse_count(), 2)
	assert_eq(enemy.get_current_hp(), 66, "second attack lands after cooldown")


func test_ally_below_50_heal_target_gambit_heals_party_member() -> void:
	TuningRegistry.set_value("combat.heal_amount", 30)
	var party: MockParty = MockParty.new()
	add_child_autofree(party)
	party.add_to_group(PartyManager.PARTY_GROUP)
	var healer: Unit = UNIT_SCENE.instantiate() as Unit
	var ally: Unit = UNIT_SCENE.instantiate() as Unit
	add_child_autofree(healer)
	add_child_autofree(ally)
	(healer.get_node("%GambitTimer") as Timer).stop()
	(ally.get_node("%GambitTimer") as Timer).stop()
	var healer_loadout: UnitLoadout = UnitLoadout.new()
	healer_loadout.unit_id = "healer"
	healer_loadout.max_hp = 100
	healer_loadout.attack_power = 10
	healer_loadout.gambit_profile = GambitProfile.new()
	var heal_rule: GambitRule = GambitRule.new()
	heal_rule.condition_id = "ALLY_HP_BELOW_50"
	heal_rule.action_id = "HEAL_TARGET"
	healer_loadout.gambit_profile.add_rule(heal_rule)
	healer.apply_loadout(healer_loadout)
	var ally_loadout: UnitLoadout = UnitLoadout.new()
	ally_loadout.unit_id = "ally"
	ally_loadout.max_hp = 100
	ally_loadout.attack_power = 10
	ally_loadout.gambit_profile = GambitProfile.new()
	ally.apply_loadout(ally_loadout)
	healer.global_position = Vector3.ZERO
	ally.global_position = Vector3(1.0, 0.0, 0.0)
	ally.take_damage(60)
	assert_eq(ally.get_current_hp(), 40)
	party.units = [healer, ally]

	healer.set_party_mode(Unit.PARTY_MODE_COMBAT)
	assert_eq(ally.get_current_hp(), 70, "healer restores heal_amount HP")
	assert_eq(healer.get_heal_pulse_count(), 1)
	assert_eq(healer.get_gambit_target(), ally)
	assert_eq(str(GambitCatalog.get_condition("ALLY_HP_BELOW_50").get("id", "")), "cond_ally_hp_50")
	assert_eq(str(GambitCatalog.get_action("HEAL_TARGET").get("id", "")), "act_heal")


func test_main_dungeon_has_two_regular_enemies_and_larger_boss() -> void:
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	await _wait_physics_frames(3)
	var enemies_root: Node = _main.get_node("Enemies")
	assert_eq(enemies_root.get_child_count(), 3, "two regular enemies plus one boss")
	var boss: EnemyBoss = _main.get_node_or_null("%EnemyBoss") as EnemyBoss
	assert_not_null(boss)
	if boss == null:
		return
	assert_eq(_main.get_boss(), boss)
	assert_true(boss.is_in_group("bosses"))
	assert_true(boss.is_in_group("enemies"))
	assert_eq(boss.get_max_hp(), TuningRegistry.get_int("combat.boss_hp"))
	assert_eq(boss.get_max_hp(), 200)
	var regular_one: EnemyDummy = _main.get_node("Enemies/EnemyDummy") as EnemyDummy
	var regular_two: EnemyDummy = _main.get_node("Enemies/EnemyDummy2") as EnemyDummy
	assert_eq(regular_one.get_max_hp(), 50)
	assert_eq(regular_two.get_max_hp(), 50)
	assert_gt(boss.scale.x, regular_one.scale.x, "boss is visibly larger")
	assert_not_null(boss.get_aoe_indicator(), "boss has a floor AoE indicator")
	assert_false(boss.get_aoe_indicator().visible)

	var nav_region: NavigationRegion3D = _main.get_node("NavigationRegion3D") as NavigationRegion3D
	var nav_mesh: NavigationMesh = nav_region.navigation_mesh
	assert_gt(nav_mesh.get_vertices().size(), 20, "baked navmesh spans both rooms")


func test_navigation_path_connects_room1_through_corridor_to_boss_lair() -> void:
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	await _wait_physics_frames(5)
	var map: RID = _main.get_world_3d().navigation_map
	var from: Vector3 = Vector3(0.0, 0.0, 2.0)
	var to: Vector3 = Vector3(0.0, 0.0, -38.0)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
	assert_gt(path.size(), 1, "navigation path exists from Room 1 into the boss lair")
	if path.size() > 1:
		var end: Vector3 = path[path.size() - 1]
		assert_lt(end.z, -30.0, "path reaches deep into Room 2")
		assert_lt(_flat_distance_2d(end, to), 2.0, "path ends near the boss lair point")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var camera: Camera3D = _main.get_node("%Camera3D") as Camera3D
	var room2_point: Vector3 = Vector3(0.0, 0.0, -36.0)
	click.position = camera.unproject_position(room2_point)
	var hit_target: Vector3 = _raycast_ground_point(_main, click.position)
	assert_lt(
		_flat_distance_2d(hit_target, room2_point),
		1.0,
		"clicking Room 2 floor is not blocked by dividing walls"
	)
	var active: Unit = _main.get_active_unit()
	_main._command_active_unit(click.position)
	assert_true(active.is_moving(), "active unit accepts a click order into Room 2")
	assert_lt(active._navigation_agent.target_position.z, -30.0)


func test_active_unit_can_walk_from_room1_into_room2_boss_lair() -> void:
	TuningRegistry.set_value("unit.move_speed", 12.0)
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	await _wait_physics_frames(5)
	var active: Unit = _main.get_active_unit()
	assert_not_null(active)
	if active == null:
		return
	var target: Vector3 = Vector3(0.0, 0.0, -34.0)
	active.move_to(target)
	var frames_waited: int = 0
	while active.is_manual_override_active() and frames_waited < 360:
		frames_waited += 1
		await get_tree().physics_frame
	assert_false(active.is_manual_override_active(), "unit should not get stuck at doorway")
	assert_lt(
		_flat_distance_2d(active.global_position, target),
		0.6,
		"active unit arrives inside Room 2"
	)
	assert_lt(active.global_position.z, -21.0, "active unit crossed into Room 2")


func test_boss_aoe_telegraph_warns_then_damages_unit_in_radius() -> void:
	TuningRegistry.set_value("combat.boss_aoe_radius", 4.0)
	TuningRegistry.set_value("combat.boss_aoe_telegraph", 0.5)
	TuningRegistry.set_value("combat.boss_aoe_cooldown", 10.0)
	TuningRegistry.set_value("combat.boss_aoe_damage", 18)
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	await _wait_physics_frames(3)
	var boss: EnemyBoss = _main.get_boss() as EnemyBoss
	var unit: Unit = _main.get_active_unit()
	assert_not_null(boss)
	assert_not_null(unit)
	if boss == null or unit == null:
		return
	unit.global_position = boss.global_position + Vector3(1.5, 0.0, 0.0)
	unit._cancel_manual_order()
	watch_signals(boss)
	boss.trigger_aoe_telegraph()
	assert_true(boss.is_aoe_telegraph_active())
	assert_true(boss.get_aoe_indicator().visible, "telegraph circle appears on the floor")
	assert_almost_eq(boss.get_aoe_indicator().scale.x, 4.0, 0.01)
	var hp_before: int = unit.get_current_hp()
	await _wait_physics_frames(40)
	assert_false(boss.is_aoe_telegraph_active())
	assert_false(boss.get_aoe_indicator().visible)
	assert_eq(unit.get_current_hp(), hp_before - 18, "AoE damages units inside radius")
	assert_signal_emitted(boss, "aoe_telegraph_started")
	assert_signal_emitted(boss, "aoe_impacted")


func test_boss_death_pauses_combat_shows_victory_modal_and_saves_loot() -> void:
	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	await _wait_physics_frames(3)
	var boss: EnemyBoss = _main.get_boss() as EnemyBoss
	var modal: VictoryModal = _main.get_victory_modal()
	assert_not_null(boss)
	assert_not_null(modal)
	if boss == null or modal == null:
		return
	watch_signals(_main)
	var shards_before: int = GameSession.get_upgrade_shards()
	var expected_shards: int = TuningRegistry.get_int("loot.boss_shard_reward")
	var attack_before: Array[int] = []
	var hp_before: Array[int] = []
	for index: int in GameSession.PARTY_SIZE:
		var loadout: UnitLoadout = GameSession.get_loadout(index)
		attack_before.append(loadout.attack_power)
		hp_before.append(loadout.max_hp)

	boss.take_damage(99999)
	assert_false(boss.is_alive())
	assert_true(_main.is_combat_paused(), "party combat is paused")
	assert_true(get_tree().paused, "scene tree pauses for the victory modal")
	assert_true(modal.is_shown(), "victory/loot modal is shown")
	assert_signal_emitted(_main, "boss_defeated")
	assert_signal_emitted_with_parameters(
		_main, "victory_rewards_granted", [expected_shards, GameSession.get_last_gear_drop()], 0
	)
	assert_eq(GameSession.get_upgrade_shards(), shards_before + expected_shards)
	assert_eq(GameSession.get_gear_inventory().size(), 1)
	var gear: Dictionary = GameSession.get_last_gear_drop()
	assert_gt(int(gear.get("bonus", 0)), 0, "gear grants a positive stat bonus")
	var recipient: int = int(gear.get("unit_index", -1))
	assert_true(recipient >= 0 and recipient < GameSession.PARTY_SIZE)
	var stat: String = str(gear.get("stat", ""))
	var bonus: int = int(gear.get("bonus", 0))
	var recipient_loadout: UnitLoadout = GameSession.get_loadout(recipient)
	if stat == "attack_power":
		assert_eq(recipient_loadout.attack_power, attack_before[recipient] + bonus)
	else:
		assert_eq(stat, "max_hp")
		assert_eq(recipient_loadout.max_hp, hp_before[recipient] + bonus)
	assert_eq(modal.get_shards_reward(), expected_shards)
	assert_eq(modal.get_continue_button().mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(modal.get_root_control().mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_true(FileAccess.file_exists(GameSession.SAVE_PATH))
	var saved: Dictionary = _read_json(GameSession.SAVE_PATH) as Dictionary
	assert_true(saved.has("gear_inventory"), "gear inventory saved to GameSession file")
	assert_eq((saved.get("gear_inventory", []) as Array).size(), 1)
	get_tree().paused = false


func test_prep_menu_upgrades_attack_power_and_max_hp_with_shards() -> void:
	GameSession.set_upgrade_shards(10)
	var menu: PrepMenu = PREP_MENU_SCENE.instantiate() as PrepMenu
	add_child_autofree(menu)
	await get_tree().process_frame
	var loadout: UnitLoadout = GameSession.get_loadout(0)
	assert_not_null(loadout)
	if loadout == null:
		return
	var attack_before: int = loadout.attack_power
	var hp_before: int = loadout.max_hp
	var attack_cost: int = GameSession.get_upgrade_cost("attack_power")
	var attack_amount: int = GameSession.get_upgrade_amount("attack_power")
	var hp_cost: int = GameSession.get_upgrade_cost("max_hp")
	var hp_amount: int = GameSession.get_upgrade_amount("max_hp")
	var attack_button: Button = menu.get_upgrade_attack_button()
	var hp_button: Button = menu.get_upgrade_hp_button()
	assert_not_null(attack_button)
	assert_not_null(hp_button)
	assert_false(attack_button.disabled)
	assert_false(hp_button.disabled)
	assert_eq(attack_button.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(hp_button.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_true(attack_button.custom_minimum_size.y >= 48.0)

	attack_button.pressed.emit()
	assert_eq(loadout.attack_power, attack_before + attack_amount)
	assert_eq(GameSession.get_upgrade_shards(), 10 - attack_cost)
	assert_true(menu.get_shards_label().text.contains(str(10 - attack_cost)))
	assert_true(menu.get_rule_rows().size() > 0)

	hp_button.pressed.emit()
	assert_eq(loadout.max_hp, hp_before + hp_amount)
	assert_eq(GameSession.get_upgrade_shards(), 10 - attack_cost - hp_cost)
	var stats_label: Label = menu.get_node("%CharacterStatsLabel") as Label
	assert_true(stats_label.text.contains(str(loadout.max_hp)))
	assert_true(stats_label.text.contains(str(loadout.attack_power)))

	GameSession.set_upgrade_shards(0)
	assert_true(attack_button.disabled)
	assert_true(hp_button.disabled)
	var attack_after: int = loadout.attack_power
	attack_button.pressed.emit()
	assert_eq(loadout.attack_power, attack_after, "no upgrade without shards")
	assert_true(FileAccess.file_exists(GameSession.SAVE_PATH))


func test_upgrades_and_gear_persist_through_save_and_load() -> void:
	GameSession.set_upgrade_shards(6)
	assert_true(GameSession.upgrade_attack_power(0))
	assert_true(GameSession.upgrade_max_hp(0))
	var loadout: UnitLoadout = GameSession.get_loadout(0)
	var expected_attack: int = loadout.attack_power
	var expected_hp: int = loadout.max_hp
	var expected_shards: int = GameSession.get_upgrade_shards()
	GameSession.add_gear_drop({
		"id": "test_gear",
		"name": "Test Charm",
		"stat": "max_hp",
		"bonus": 7,
		"unit_index": 0,
	})
	expected_hp += 7
	loadout = GameSession.get_loadout(0)
	assert_eq(loadout.max_hp, expected_hp)
	assert_eq(GameSession.get_gear_inventory().size(), 1)

	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_progress(false)
	GameSession.load_progress()
	loadout = GameSession.get_loadout(0)
	assert_eq(loadout.attack_power, expected_attack, "upgraded attack persists")
	assert_eq(loadout.max_hp, expected_hp, "upgraded HP and gear bonus persist")
	assert_eq(GameSession.get_upgrade_shards(), expected_shards)
	assert_eq(GameSession.get_gear_inventory().size(), 1)
	assert_eq(str(GameSession.get_gear_inventory()[0].get("id", "")), "test_gear")


func _read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


func _raycast_ground_point(party_manager: PartyManager, screen_position: Vector2) -> Vector3:
	var camera: Camera3D = party_manager.get_node("%Camera3D") as Camera3D
	var origin: Vector3 = camera.project_ray_origin(screen_position)
	var direction: Vector3 = camera.project_ray_normal(screen_position)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin, origin + direction * 200.0, PartyManager.GROUND_COLLISION_MASK
	)
	var hit: Dictionary = party_manager.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return Vector3(9999.0, 0.0, 9999.0)
	return hit.position as Vector3


func _flat_distance_2d(from: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	return Vector2(offset.x, offset.z).length()


func _wait_physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
