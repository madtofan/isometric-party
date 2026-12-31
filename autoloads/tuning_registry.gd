extends Node
## Schema-driven registry of live-tunable gameplay values.
##
## Loads [constant SCHEMA_PATH] on startup, applies saved overrides from
## [constant OVERRIDES_PATH], clamps numeric values to each entry's bounds,
## and broadcasts changes through [signal value_changed].

signal value_changed(key: String, new_value: Variant)

const SCHEMA_PATH: String = "res://data/tuning_schema.json"
const OVERRIDES_PATH: String = "user://tuning_overrides.json"
const SUPPORTED_TYPES: Array[String] = ["float", "int", "bool"]
const REQUIRED_FIELDS: Array[String] = [
	"label", "category", "type", "default", "min", "max", "step"
]

var _schema: Dictionary = {}
var _values: Dictionary = {}
var _keys: Array[String] = []
var _category_order: Array[String] = []


func _ready() -> void:
	_load_schema()
	_load_overrides()


## Returns true when [param key] exists in the loaded schema.
func has_key(key: String) -> bool:
	return _schema.has(key)


## Returns the current value for [param key], or null when the key is unknown.
func get_value(key: String) -> Variant:
	if not _values.has(key):
		push_warning("TuningRegistry: unknown tuning key '%s'." % key)
		return null
	return _values[key]


## Returns the current value for [param key] as a float.
func get_float(key: String) -> float:
	if not _values.has(key):
		push_warning("TuningRegistry: unknown tuning key '%s'." % key)
		return 0.0
	var value: Variant = _values[key]
	if value is bool:
		return 1.0 if bool(value) else 0.0
	return float(value)


## Returns the current value for [param key] as an int.
func get_int(key: String) -> int:
	if not _values.has(key):
		push_warning("TuningRegistry: unknown tuning key '%s'." % key)
		return 0
	var value: Variant = _values[key]
	if value is bool:
		return 1 if bool(value) else 0
	return int(round(float(value)))


## Returns the current value for [param key] as a bool.
func get_bool(key: String) -> bool:
	if not _values.has(key):
		push_warning("TuningRegistry: unknown tuning key '%s'." % key)
		return false
	return bool(_values[key])


## Returns the schema default for [param key], or null when the key is unknown.
func get_default(key: String) -> Variant:
	if not _schema.has(key):
		push_warning("TuningRegistry: unknown tuning key '%s'." % key)
		return null
	var entry: Dictionary = _schema[key] as Dictionary
	return _coerce_value(entry, entry["default"])


## Returns a copy of the schema entry for [param key], or an empty dictionary.
func get_entry(key: String) -> Dictionary:
	if not _schema.has(key):
		push_warning("TuningRegistry: unknown tuning key '%s'." % key)
		return {}
	return (_schema[key] as Dictionary).duplicate(true) as Dictionary


## Returns a deep copy of the whole schema dictionary (in schema order).
func get_schema() -> Dictionary:
	return _schema.duplicate(true) as Dictionary


## Returns all schema keys in schema order.
func get_keys() -> Array[String]:
	var keys_copy: Array[String] = []
	keys_copy.append_array(_keys)
	return keys_copy


## Returns every schema entry in order, each with an added [code]"key"[/code] field.
func get_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for key: String in _keys:
		var entry: Dictionary = (_schema[key] as Dictionary).duplicate(true) as Dictionary
		entry["key"] = key
		entries.append(entry)
	return entries


## Returns category names in the order they first appear in the schema.
func get_categories() -> Array[String]:
	var categories_copy: Array[String] = []
	categories_copy.append_array(_category_order)
	return categories_copy


## Sets [param key] to [param value], coercing by schema type, clamping numeric
## values to [min, max], and emitting [signal value_changed] when it changes.
func set_value(key: String, value: Variant) -> void:
	if not _schema.has(key):
		push_warning("TuningRegistry: unknown tuning key '%s'." % key)
		return
	var entry: Dictionary = _schema[key] as Dictionary
	var coerced: Variant = _coerce_value(entry, value)
	if coerced == null:
		return
	_assign_value(key, coerced, true)


## Writes the current values to [constant OVERRIDES_PATH].
func save_overrides() -> void:
	var file: FileAccess = FileAccess.open(OVERRIDES_PATH, FileAccess.WRITE)
	if file == null:
		push_error(
			"TuningRegistry: could not write '%s' (error %d)."
			% [OVERRIDES_PATH, FileAccess.get_open_error()]
		)
		return
	var json_text: String = JSON.stringify(_values, "\t")
	file.store_string(json_text + "\n")
	file.close()


## Restores every key to its schema default and emits [signal value_changed]
## for each value that actually changed. Does not write to disk.
func reset_to_defaults() -> void:
	for key: String in _keys:
		var entry: Dictionary = _schema[key] as Dictionary
		var default_value: Variant = _coerce_value(entry, entry["default"])
		if default_value == null:
			continue
		_assign_value(key, default_value, true)


func _load_schema() -> void:
	_schema.clear()
	_values.clear()
	_keys.clear()
	_category_order.clear()
	if not FileAccess.file_exists(SCHEMA_PATH):
		push_error("TuningRegistry: schema file not found at '%s'." % SCHEMA_PATH)
		return
	var file: FileAccess = FileAccess.open(SCHEMA_PATH, FileAccess.READ)
	if file == null:
		push_error(
			"TuningRegistry: could not read '%s' (error %d)."
			% [SCHEMA_PATH, FileAccess.get_open_error()]
		)
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("TuningRegistry: '%s' must contain a JSON object." % SCHEMA_PATH)
		return
	var raw_schema: Dictionary = parsed as Dictionary
	for raw_key: Variant in raw_schema.keys():
		var key: String = str(raw_key)
		var entry: Dictionary = _validate_entry(key, raw_schema[raw_key])
		if entry.is_empty():
			continue
		_schema[key] = entry
		_keys.append(key)
		var default_value: Variant = _coerce_value(entry, entry["default"])
		_values[key] = default_value
		var category: String = str(entry["category"])
		if not _category_order.has(category):
			_category_order.append(category)


func _validate_entry(key: String, raw_entry: Variant) -> Dictionary:
	if not (raw_entry is Dictionary):
		push_error("TuningRegistry: schema entry '%s' must be an object." % key)
		return {}
	var entry: Dictionary = (raw_entry as Dictionary).duplicate(true) as Dictionary
	var error: String = ""
	for field: String in REQUIRED_FIELDS:
		if not entry.has(field):
			error = "TuningRegistry: schema entry '%s' is missing '%s'." % [key, field]
			break
	if error.is_empty():
		error = _entry_bounds_error(key, entry)
	if not error.is_empty():
		push_error(error)
		return {}
	if not entry.has("unit"):
		entry["unit"] = ""
	return entry


func _entry_bounds_error(key: String, entry: Dictionary) -> String:
	var type_name: String = str(entry.get("type", ""))
	var default_value: Variant = entry.get("default")
	var min_value: float = float(entry.get("min", 0.0))
	var max_value: float = float(entry.get("max", 0.0))
	var step_value: float = float(entry.get("step", 0.0))
	var default_number: float = 1.0 if bool(default_value) else 0.0
	if type_name != "bool":
		default_number = float(default_value)
	var error: String = ""
	if not SUPPORTED_TYPES.has(type_name):
		error = "TuningRegistry: schema entry '%s' has unsupported type '%s'." % [key, type_name]
	elif type_name == "bool" and typeof(default_value) != TYPE_BOOL:
		error = "TuningRegistry: schema entry '%s' needs a bool default." % key
	elif type_name != "bool" and typeof(default_value) == TYPE_BOOL:
		error = "TuningRegistry: schema entry '%s' needs a numeric default." % key
	elif max_value < min_value:
		error = "TuningRegistry: schema entry '%s' has max < min." % key
	elif step_value <= 0.0:
		error = "TuningRegistry: schema entry '%s' needs step > 0." % key
	elif default_number < min_value or default_number > max_value:
		error = "TuningRegistry: schema entry '%s' default is outside [min, max]." % key
	return error


func _load_overrides() -> void:
	if not FileAccess.file_exists(OVERRIDES_PATH):
		return
	var file: FileAccess = FileAccess.open(OVERRIDES_PATH, FileAccess.READ)
	if file == null:
		push_warning("TuningRegistry: could not read saved overrides.")
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("TuningRegistry: saved overrides file is not valid JSON; ignoring it.")
		return
	var overrides: Dictionary = parsed as Dictionary
	for raw_key: Variant in overrides.keys():
		var key: String = str(raw_key)
		if not _schema.has(key):
			continue
		var entry: Dictionary = _schema[key] as Dictionary
		var coerced: Variant = _coerce_value(entry, overrides[raw_key])
		if coerced == null:
			continue
		_values[key] = coerced


func _assign_value(key: String, coerced: Variant, should_emit: bool) -> void:
	if _values.has(key) and _values[key] == coerced:
		return
	_values[key] = coerced
	if should_emit:
		value_changed.emit(key, coerced)


func _coerce_value(entry: Dictionary, raw_value: Variant) -> Variant:
	var type_name: String = str(entry.get("type", ""))
	match type_name:
		"float":
			var numeric: float = float(raw_value)
			if is_nan(numeric) or is_inf(numeric):
				push_warning("TuningRegistry: rejected non-finite float value.")
				return null
			var min_value: float = float(entry.get("min", 0.0))
			var max_value: float = float(entry.get("max", 0.0))
			return clampf(numeric, min_value, max_value)
		"int":
			var numeric: float = float(raw_value)
			if is_nan(numeric) or is_inf(numeric):
				push_warning("TuningRegistry: rejected non-finite int value.")
				return null
			var min_int: int = int(entry.get("min", 0))
			var max_int: int = int(entry.get("max", 0))
			return clampi(roundi(numeric), min_int, max_int)
		"bool":
			return bool(raw_value)
	return null
