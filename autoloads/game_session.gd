extends Node
## Persistent session state shared between the Prep Menu and the dungeon.
##
## Holds the editable [UnitLoadout] for each of the four party members, a
## locked snapshot consumed by [PartyManager] when the dungeon loads, and the
## player's gold / upgrade shard counters persisted to [constant SAVE_PATH].

signal loadout_changed(index: int)
signal loadouts_locked
signal progress_changed(gold: int, upgrade_shards: int)

const SAVE_PATH: String = "user://save_data.json"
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

## Editable loadouts shown and modified in the Prep Menu.
var loadouts: Array[UnitLoadout] = []
## Currency counters persisted to [constant SAVE_PATH].
var gold: int = 0
var upgrade_shards: int = 0

var _locked_loadouts: Array[UnitLoadout] = []


func _ready() -> void:
	_initialize_default_party()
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


## Resets both counters to zero, optionally persisting the reset.
func reset_progress(should_save: bool = true) -> void:
	_apply_progress(0, 0, should_save)


## Loads gold and upgrade shards from [constant SAVE_PATH] when present.
func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_apply_progress(0, 0, false)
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
		_apply_progress(0, 0, false)
		return
	var data: Dictionary = parsed as Dictionary
	_apply_progress(
		_read_counter(data, "gold"), _read_counter(data, "upgrade_shards"), false
	)


## Writes gold and upgrade shards to [constant SAVE_PATH].
func save_progress() -> bool:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error(
			"GameSession: could not write '%s' (error %d)."
			% [SAVE_PATH, FileAccess.get_open_error()]
		)
		return false
	var payload: Dictionary = {"gold": gold, "upgrade_shards": upgrade_shards}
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
		loadout.gambit_profile = DEFAULT_PROFILE.duplicate_profile()
		loadouts.append(loadout)


func _duplicate_loadouts(source: Array[UnitLoadout]) -> Array[UnitLoadout]:
	var copies: Array[UnitLoadout] = []
	for loadout: UnitLoadout in source:
		if loadout == null:
			continue
		copies.append(loadout.duplicate_loadout())
	return copies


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


func _change_scene(scene_path: String) -> Error:
	if not is_inside_tree():
		return ERR_UNAVAILABLE
	var tree: SceneTree = get_tree()
	if tree == null:
		return ERR_UNAVAILABLE
	return tree.change_scene_to_file(scene_path)
