extends RefCounted

const DEFAULT_SETTINGS_PATH := "user://grand-conquest-settings.json"
const DEFAULT_SETTINGS: Dictionary = {
    "default_speed": 0,
    "auto_save": true,
    "auto_save_interval_days": 1,
    "confirm_new_game": true,
    "confirm_return_to_menu": true,
    "show_country_labels": true,
    "show_capital_markers": true,
    "show_frontlines": true,
    "show_unit_markers": true,
    "battle_notifications": true,
    "show_fps": true
}
const VALID_SPEEDS: Array[int] = [0, 1, 2, 4, 8]
const VALID_AUTOSAVE_INTERVALS: Array[int] = [1, 3, 7]

var _settings_path: String
var _values: Dictionary = {}


func _init(settings_path: String = DEFAULT_SETTINGS_PATH) -> void:
    _settings_path = settings_path
    _values = DEFAULT_SETTINGS.duplicate(true)
    _load()


func get_value(key: String, fallback: Variant = null) -> Variant:
    return _values.get(key, fallback)


func get_all() -> Dictionary:
    return _values.duplicate(true)


func set_value(key: String, value: Variant) -> void:
    if not DEFAULT_SETTINGS.has(key):
        return
    match key:
        "default_speed":
            var speed := int(value)
            _values[key] = speed if speed in VALID_SPEEDS else 0
        "auto_save_interval_days":
            var interval := int(value)
            _values[key] = interval if interval in VALID_AUTOSAVE_INTERVALS else 1
        _:
            _values[key] = bool(value)


func save() -> bool:
    var file := FileAccess.open(_settings_path, FileAccess.WRITE)
    if file == null:
        push_error("Could not open game settings for writing: %s" % str(FileAccess.get_open_error()))
        return false
    file.store_string(JSON.stringify(_values, "\t"))
    file.flush()
    var write_error := file.get_error()
    file.close()
    return write_error == OK


func _load() -> void:
    if not FileAccess.file_exists(_settings_path):
        return
    var file := FileAccess.open(_settings_path, FileAccess.READ)
    if file == null:
        push_warning("Could not read game settings; defaults will be used.")
        return
    var parsed = JSON.parse_string(file.get_as_text())
    file.close()
    if not parsed is Dictionary:
        push_warning("Game settings are invalid JSON; defaults will be used.")
        return
    for key in DEFAULT_SETTINGS.keys():
        if parsed.has(key):
            set_value(str(key), parsed[key])
