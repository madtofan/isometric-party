# gdlint: ignore=max-public-methods
extends Node
## Persistent session state shared between the Prep Menu and the dungeon.
##
## Holds the editable [UnitLoadout] for each of the four party members, a
## locked snapshot consumed by [PartyManager] when the dungeon loads, the
## player's gold / upgrade shard counters, and collected gear drops persisted
## to [constant SAVE_PATH].

signal loadout_changed(index: int)
signal loadouts_locked
signal progress_changed(gold: int, upgrade_shards: int)
signal gear_changed

const SAVE_PATH: String = "user://save_data.json"
const UNLOCKED_CONDITIONS_KEY: String = "unlocked_condition_ids"
const GEAR_INVENTORY_KEY: String = "gear_inventory"
const LOADOUTS_KEY: String = "loadouts"
const PARTY_SIZE: int = 4
const MAIN_SCENE_PATH: String = "res://scenes/Main.tscn"
const PREP_MENU_SCENE_PATH: String = "res://scenes/ui/PrepMenu.tscn"
const DEFAULT_PROFILE: GambitProfile = preload(
	"res://resources/gambits/default_profile.tres"
)
const DEFAULT_UNIT_IDS: Array[String] = ["unit_1", "unit_2", "unit_3", "unit_4"]
const DEFAULT_NAMES: Array[String] = ["Vanguard", "Arcanist", "Ranger", "Warden"]
const DEFAULT_MAX_HP: Array[int] = [120, 90, 100, 140]
const DEFAULT_ATTACK_POWER: Array[int] = [16, 22, 18, 14]
const HEALER_INDEX: int = 3
const STAT_ATTACK_POWER: String = "attack_power"
const STAT_MAX_HP: String = "max_hp"
const ATTACK_UPGRADE_COST_KEY: String = "progression.attack_upgrade_cost"
const ATTACK_UPGRADE_AMOUNT_KEY: String = "progression.attack_upgrade_amount"
const HP_UPGRADE_COST_KEY: String = "progression.hp_upgrade_cost"
const HP_UPGRADE_AMOUNT_KEY: String = "progression.hp_upgrade_amount"
const BOSS_SHARD_REWARD_KEY: String = "loot.boss_shard_reward"
const GEAR_BONUS_MIN_KEY: String = "loot.gear_bonus_min"
const GEAR_BONUS_MAX_KEY: String = "loot.gear_bonus_max"
const GEAR_NAMES_ATTACK: Array[String] = [
	"Runed Blade", "Ember Fang", "Storm Gauntlet", "Viper Charm"
]
const GEAR_NAMES_HP: Array[String] = [
	"Titan Plate", "Warden Aegis", "Jade Gorget", "Bulwark Sigil"
]

## Editable loadouts shown and modified in the Prep Menu.
var loadouts: Array[UnitLoadout] = []
## Currency counters persisted to [constant SAVE_PATH].
var gold: int = 0
var upgrade_shards: int = 0
## Unlocked Gambit condition ids, persisted alongside progress in [constant SAVE_PATH].
var unlocked_condition_ids: Array[String] = []
## Permanent boss gear drops collected this session, persisted to [constant SAVE_PATH].
var gear_inventory: Array[Dictionary] = []
## Most recent gear drop awarded by a boss encounter.
var last_gear_drop: Dictionary = {}

var _locked_loadouts: Array[UnitLoadout] = []
var _gear_counter: int = 0


func _ready() -> void:
	_initialize_default_party()
	_initialize_starter_unlocks()
	load_progress()
	_locked_loadouts = _duplicate_loadouts(loadouts)


## Returns the editable loadout at [param index], or null when out of range.
func get_loadout(index: int) -> UnitLoadout:
	if index < 0 or index >= loadouts.size():
		return null
	return loadouts[index]


## Returns a shallow copy of the editable loadout array.
func get_loadouts() -> Array[UnitLoadout]:
	var copies: Array[UnitLoadout] = []
	copies.append_array(loadouts)
	return copies


## Returns a shallow copy of the locked loadout array used by the dungeon.
func get_locked_loadouts() -> Array[UnitLoadout]:
	var copies: Array[UnitLoadout] = []
	copies.append_array(_locked_loadouts)
	return copies


## Returns the locked loadout at [param index], or null when out of range.
func get_locked_loadout(index: int) -> UnitLoadout:
	if index < 0 or index >= _locked_loadouts.size():
		return null
	return _locked_loadouts[index]


## Snapshots the current editable loadouts into an independent locked copy.
func lock_loadouts() -> void:
	_locked_loadouts = _duplicate_loadouts(loadouts)
	loadouts_locked.emit()


## Emits [signal loadout_changed] for a loadout edited in place.
func notify_loadout_changed(index: int) -> void:
	if index < 0 or index >= loadouts.size():
		return
	loadout_changed.emit(index)


## Rebuilds the default four-member party and locks the fresh loadouts.
func reset_loadouts_to_defaults() -> void:
	_initialize_default_party()
	_locked_loadouts = _duplicate_loadouts(loadouts)
	loadouts_locked.emit()


## Returns the current gold counter.
func get_gold() -> int:
	return gold


## Returns the current upgrade shard counter.
func get_upgrade_shards() -> int:
	return upgrade_shards


## Sets the gold counter, saves, and emits [signal progress_changed].
func set_gold(value: int) -> void:
	_apply_progress(value, upgrade_shards, true)


## Sets the upgrade shard counter, saves, and emits [signal progress_changed].
func set_upgrade_shards(value: int) -> void:
	_apply_progress(gold, value, true)


## Adds [param amount] to the gold counter (clamped at zero) and saves.
func add_gold(amount: int) -> void:
	_apply_progress(gold + amount, upgrade_shards, true)


## Adds [param amount] to the upgrade shard counter (clamped at zero) and saves.
func add_upgrade_shards(amount: int) -> void:
	_apply_progress(gold, upgrade_shards + amount, true)


## Resets counters and gear to zero, optionally persisting the reset.
func reset_progress(should_save: bool = true) -> void:
	gear_inventory.clear()
	last_gear_drop = {}
	_gear_counter = 0
	_apply_progress(0, 0, should_save)


## Returns the gear drop inventory as an independent copy.
func get_gear_inventory() -> Array[Dictionary]:
	var copies: Array[Dictionary] = []
	for item: Dictionary in gear_inventory:
		copies.append(item.duplicate(true) as Dictionary)
	return copies


## Returns the most recently awarded gear drop, or {} when none exists.
func get_last_gear_drop() -> Dictionary:
	return last_gear_drop.duplicate(true) as Dictionary


## Returns the shard cost to upgrade [param stat] ("attack_power" or "max_hp").
func get_upgrade_cost(stat: String) -> int:
	match _normalize_stat(stat):
		STAT_ATTACK_POWER:
			return maxi(1, TuningRegistry.get_int(ATTACK_UPGRADE_COST_KEY))
		STAT_MAX_HP:
			return maxi(1, TuningRegistry.get_int(HP_UPGRADE_COST_KEY))
	return 0


## Returns the stat amount granted when upgrading [param stat].
func get_upgrade_amount(stat: String) -> int:
	match _normalize_stat(stat):
		STAT_ATTACK_POWER:
			return maxi(1, TuningRegistry.get_int(ATTACK_UPGRADE_AMOUNT_KEY))
		STAT_MAX_HP:
			return maxi(1, TuningRegistry.get_int(HP_UPGRADE_AMOUNT_KEY))
	return 0


## Returns true when the party can afford to upgrade [param stat].
func can_upgrade_loadout_stat(index: int, stat: String) -> bool:
	if get_loadout(index) == null:
		return false
	var cost: int = get_upgrade_cost(stat)
	return cost > 0 and upgrade_shards >= cost


## Spends shards to raise a party member's Attack Power or Max HP.
func upgrade_loadout_stat(index: int, stat: String) -> bool:
	var loadout: UnitLoadout = get_loadout(index)
	var normalized_stat: String = _normalize_stat(stat)
	if loadout == null or not can_upgrade_loadout_stat(index, normalized_stat):
		return false
	var cost: int = get_upgrade_cost(normalized_stat)
	var amount: int = get_upgrade_amount(normalized_stat)
	match normalized_stat:
		STAT_ATTACK_POWER:
			loadout.attack_power += amount
		STAT_MAX_HP:
			loadout.max_hp += amount
		_:
			return false
	_apply_progress(gold, upgrade_shards - cost, false)
	notify_loadout_changed(index)
	save_progress()
	return true


## Convenience wrapper that upgrades Attack Power for [param index].
func upgrade_attack_power(index: int) -> bool:
	return upgrade_loadout_stat(index, STAT_ATTACK_POWER)


## Convenience wrapper that upgrades Max HP for [param index].
func upgrade_max_hp(index: int) -> bool:
	return upgrade_loadout_stat(index, STAT_MAX_HP)


## Alias for [method upgrade_loadout_stat].
func purchase_upgrade(index: int, stat: String) -> bool:
	return upgrade_loadout_stat(index, stat)


## Returns the shard cost of an Attack Power upgrade.
func get_attack_upgrade_cost() -> int:
	return get_upgrade_cost(STAT_ATTACK_POWER)


## Returns the shard cost of a Max HP upgrade.
func get_hp_upgrade_cost() -> int:
	return get_upgrade_cost(STAT_MAX_HP)


## Rolls a random stat-boosting gear drop without applying it.
func roll_gear_drop() -> Dictionary:
	var attack_stat: bool = (randi() % 2) == 0
	var stat: String = STAT_ATTACK_POWER if attack_stat else STAT_MAX_HP
	var min_bonus: int = maxi(1, TuningRegistry.get_int(GEAR_BONUS_MIN_KEY))
	var max_bonus: int = maxi(min_bonus, TuningRegistry.get_int(GEAR_BONUS_MAX_KEY))
	var bonus: int = randi_range(min_bonus, max_bonus)
	var names: Array[String] = GEAR_NAMES_ATTACK if attack_stat else GEAR_NAMES_HP
	var gear_name: String = names[randi_range(0, names.size() - 1)]
	var unit_index: int = 0
	if loadouts.size() > 1:
		unit_index = randi_range(0, loadouts.size() - 1)
	_gear_counter += 1
	return {
		"id": "gear_%d" % _gear_counter,
		"name": gear_name,
		"stat": stat,
		"bonus": bonus,
		"unit_index": unit_index,
	}


## Applies a gear drop's stat bonus to its assigned unit and stores it.
func add_gear_drop(gear: Dictionary) -> void:
	var normalized: Dictionary = _normalize_gear_entry(gear)
	var stat: String = str(normalized.get("stat", ""))
	var bonus: int = int(normalized.get("bonus", 0))
	var unit_index: int = int(normalized.get("unit_index", -1))
	var loadout: UnitLoadout = get_loadout(unit_index)
	if loadout != null and bonus > 0:
		match stat:
			STAT_ATTACK_POWER:
				loadout.attack_power += bonus
			STAT_MAX_HP:
				loadout.max_hp += bonus
		notify_loadout_changed(unit_index)
	gear_inventory.append(normalized)
	last_gear_drop = normalized.duplicate(true) as Dictionary
	gear_changed.emit()
	save_progress()


## Grants the boss victory rewards (shards + random gear) and returns them.
func grant_boss_rewards() -> Dictionary:
	var shard_reward: int = maxi(1, TuningRegistry.get_int(BOSS_SHARD_REWARD_KEY))
	var gear: Dictionary = roll_gear_drop()
	add_upgrade_shards(shard_reward)
	add_gear_drop(gear)
	return {"shards": shard_reward, "gear": gear.duplicate(true) as Dictionary}


## Returns true when [param condition_id] is unlocked for the party.
func is_condition_unlocked(condition_id: String) -> bool:
	return unlocked_condition_ids.has(condition_id)


## Returns a copy of the unlocked condition ids in unlock order.
func get_unlocked_condition_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(unlocked_condition_ids)
	return ids


## Unlocks [param condition_id] when it exists in the catalog and persists it.
func unlock_condition(condition_id: String) -> void:
	if not GambitCatalog.has_condition(condition_id):
		push_warning("GameSession: unknown Gambit condition '%s'." % condition_id)
		return
	if unlocked_condition_ids.has(condition_id):
		return
	unlocked_condition_ids.append(condition_id)
	save_progress()


## Unlocks every condition in the Gambit catalog and persists the result.
func unlock_all_conditions() -> void:
	var changed: bool = false
	for condition_id: String in GambitCatalog.get_condition_ids():
		if unlocked_condition_ids.has(condition_id):
			continue
		unlocked_condition_ids.append(condition_id)
		changed = true
	if changed:
		save_progress()


## Restores the starter condition unlocks declared by the Gambit catalog.
func reset_unlocked_conditions_to_starters(should_save: bool = false) -> void:
	_initialize_starter_unlocks()
	if should_save:
		save_progress()


## Loads progress, gear, loadouts, and unlocked conditions from [constant SAVE_PATH].
func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		gear_inventory.clear()
		last_gear_drop = {}
		_apply_progress(0, 0, false)
		_initialize_starter_unlocks()
		return
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("GameSession: could not read '%s'." % SAVE_PATH)
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("GameSession: save data is not valid JSON; using zero counters.")
		gear_inventory.clear()
		last_gear_drop = {}
		_apply_progress(0, 0, false)
		_initialize_starter_unlocks()
		return
	var data: Dictionary = parsed as Dictionary
	_apply_progress(
		_read_counter(data, "gold"), _read_counter(data, "upgrade_shards"), false
	)
	_apply_unlocked_conditions(data)
	_apply_saved_gear(data)
	_apply_saved_loadouts(data)


## Writes counters, unlocks, gear, and loadouts to [constant SAVE_PATH].
func save_progress() -> bool:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error(
			"GameSession: could not write '%s' (error %d)."
			% [SAVE_PATH, FileAccess.get_open_error()]
		)
		return false
	var payload: Dictionary = {
		"gold": gold,
		"upgrade_shards": upgrade_shards,
		"unlocked_condition_ids": unlocked_condition_ids,
		GEAR_INVENTORY_KEY: gear_inventory,
		LOADOUTS_KEY: _serialize_loadouts(),
	}
	file.store_string(JSON.stringify(payload, "\t") + "\n")
	file.close()
	return true


## Locks the current loadouts in and switches to the dungeon scene.
func enter_dungeon() -> Error:
	lock_loadouts()
	return _change_scene(MAIN_SCENE_PATH)


## Leaves the dungeon and returns to the Prep Menu scene.
func return_to_prep() -> Error:
	return _change_scene(PREP_MENU_SCENE_PATH)


func _initialize_default_party() -> void:
	loadouts.clear()
	for index: int in PARTY_SIZE:
		var loadout: UnitLoadout = UnitLoadout.new()
		loadout.unit_id = DEFAULT_UNIT_IDS[index]
		loadout.display_name = DEFAULT_NAMES[index]
		loadout.max_hp = DEFAULT_MAX_HP[index]
		loadout.attack_power = DEFAULT_ATTACK_POWER[index]
		loadout.gambit_profile = _make_default_profile(index)
		loadouts.append(loadout)


func _make_default_profile(index: int) -> GambitProfile:
	var profile: GambitProfile = DEFAULT_PROFILE.duplicate_profile()
	if index == HEALER_INDEX:
		var heal_rule: GambitRule = GambitRule.new()
		heal_rule.condition_id = "cond_ally_hp_50"
		heal_rule.action_id = "act_heal"
		profile.rules.insert(0, heal_rule)
	return profile


func _duplicate_loadouts(source: Array[UnitLoadout]) -> Array[UnitLoadout]:
	var copies: Array[UnitLoadout] = []
	for loadout: UnitLoadout in source:
		if loadout == null:
			continue
		copies.append(loadout.duplicate_loadout())
	return copies


func _serialize_loadouts() -> Array[Dictionary]:
	var serialized: Array[Dictionary] = []
	for loadout: UnitLoadout in loadouts:
		if loadout == null:
			continue
		var rules_data: Array[Dictionary] = []
		if loadout.gambit_profile != null:
			for rule: GambitRule in loadout.gambit_profile.rules:
				if rule == null:
					continue
				rules_data.append({
					"enabled": rule.enabled,
					"condition_id": rule.condition_id,
					"action_id": rule.action_id,
				})
		serialized.append({
			"unit_id": loadout.unit_id,
			"display_name": loadout.display_name,
			"max_hp": loadout.max_hp,
			"attack_power": loadout.attack_power,
			"rules": rules_data,
		})
	return serialized


func _apply_saved_loadouts(data: Dictionary) -> void:
	var raw_loadouts: Variant = data.get(LOADOUTS_KEY)
	if not (raw_loadouts is Array):
		return
	var saved: Array = raw_loadouts as Array
	for index: int in mini(saved.size(), loadouts.size()):
		var raw_entry: Variant = saved[index]
		if not (raw_entry is Dictionary) or loadouts[index] == null:
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var loadout: UnitLoadout = loadouts[index]
		if entry.has("display_name"):
			loadout.display_name = str(entry["display_name"])
		loadout.max_hp = maxi(1, int(entry.get("max_hp", loadout.max_hp)))
		loadout.attack_power = maxi(0, int(entry.get("attack_power", loadout.attack_power)))
		var raw_rules: Variant = entry.get("rules")
		if raw_rules is Array:
			_apply_saved_rules(loadout, raw_rules as Array)


func _apply_saved_rules(loadout: UnitLoadout, saved_rules: Array) -> void:
	var profile: GambitProfile = GambitProfile.new()
	for raw_rule: Variant in saved_rules:
		if not (raw_rule is Dictionary):
			continue
		var rule_data: Dictionary = raw_rule as Dictionary
		var rule: GambitRule = GambitRule.new()
		rule.enabled = bool(rule_data.get("enabled", true))
		rule.condition_id = str(rule_data.get("condition_id", "cond_enemy_nearest"))
		rule.action_id = str(rule_data.get("action_id", "act_attack"))
		profile.add_rule(rule)
	loadout.gambit_profile = profile


func _apply_saved_gear(data: Dictionary) -> void:
	gear_inventory.clear()
	last_gear_drop = {}
	var raw_gear: Variant = data.get(GEAR_INVENTORY_KEY)
	if raw_gear is Array:
		for item: Variant in raw_gear as Array:
			if not (item is Dictionary):
				continue
			gear_inventory.append(_normalize_gear_entry(item as Dictionary))
	_gear_counter = maxi(_gear_counter, gear_inventory.size())
	if not gear_inventory.is_empty():
		last_gear_drop = (
			gear_inventory[gear_inventory.size() - 1] as Dictionary
		).duplicate(true) as Dictionary


func _normalize_gear_entry(gear: Dictionary) -> Dictionary:
	var stat: String = _normalize_stat(str(gear.get("stat", STAT_ATTACK_POWER)))
	if stat != STAT_MAX_HP:
		stat = STAT_ATTACK_POWER
	var bonus: int = maxi(1, int(gear.get("bonus", 1)))
	var unit_index: int = int(gear.get("unit_index", 0))
	if loadouts.is_empty():
		unit_index = -1
	else:
		unit_index = clampi(unit_index, 0, loadouts.size() - 1)
	_gear_counter += 1
	var gear_id: String = str(gear.get("id", ""))
	if gear_id.is_empty():
		gear_id = "gear_%d" % _gear_counter
	var gear_name: String = str(gear.get("name", ""))
	if gear_name.is_empty():
		gear_name = "Adventurer Gear"
	return {
		"id": gear_id,
		"name": gear_name,
		"stat": stat,
		"bonus": bonus,
		"unit_index": unit_index,
	}


func _normalize_stat(stat: String) -> String:
	match stat:
		"attack", "atk", "attack_power":
			return STAT_ATTACK_POWER
		"hp", "max_hp", "health":
			return STAT_MAX_HP
	return stat


func _apply_progress(new_gold: int, new_shards: int, should_save: bool) -> void:
	var clamped_gold: int = maxi(0, new_gold)
	var clamped_shards: int = maxi(0, new_shards)
	var changed: bool = clamped_gold != gold or clamped_shards != upgrade_shards
	gold = clamped_gold
	upgrade_shards = clamped_shards
	if should_save:
		save_progress()
	if changed:
		progress_changed.emit(gold, upgrade_shards)


func _read_counter(data: Dictionary, key: String) -> int:
	if not data.has(key):
		return 0
	var raw: Variant = data[key]
	if raw is int or raw is float:
		return maxi(0, int(raw))
	return 0


func _initialize_starter_unlocks() -> void:
	unlocked_condition_ids.clear()
	for condition_id: String in GambitCatalog.get_starter_unlocked_condition_ids():
		if unlocked_condition_ids.has(condition_id):
			continue
		unlocked_condition_ids.append(condition_id)


func _apply_unlocked_conditions(data: Dictionary) -> void:
	_initialize_starter_unlocks()
	var raw: Variant = data.get(UNLOCKED_CONDITIONS_KEY)
	if not (raw is Array):
		return
	for item: Variant in raw as Array:
		var condition_id: String = str(item)
		if not GambitCatalog.has_condition(condition_id):
			continue
		if unlocked_condition_ids.has(condition_id):
			continue
		unlocked_condition_ids.append(condition_id)


func _change_scene(scene_path: String) -> Error:
	if not is_inside_tree():
		return ERR_UNAVAILABLE
	var tree: SceneTree = get_tree()
	if tree == null:
		return ERR_UNAVAILABLE
	return tree.change_scene_to_file(scene_path)
