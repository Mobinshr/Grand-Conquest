extends RefCounted

const SAVE_FORMAT_VERSION := 1
const GAME_ID := "grand-conquest"
const DEFAULT_SAVE_PATH := "user://saves/grand-conquest-slot-1.json"

var _save_path: String = DEFAULT_SAVE_PATH


func _init(save_path: String = DEFAULT_SAVE_PATH) -> void:
    _save_path = save_path


func has_save() -> bool:
    return FileAccess.file_exists(_save_path)


func save_game(state: Dictionary) -> bool:
    if state.is_empty():
        push_warning("Refusing to write an empty game state.")
        return false

    var directory_path := ProjectSettings.globalize_path(_save_path.get_base_dir())
    if not DirAccess.dir_exists_absolute(directory_path):
        var directory_error := DirAccess.make_dir_recursive_absolute(directory_path)
        if directory_error != OK:
            push_error("Could not create save directory: %s" % str(directory_error))
            return false

    var payload := {
        "game_id": GAME_ID,
        "format_version": SAVE_FORMAT_VERSION,
        "state": state.duplicate(true)
    }
    var file := FileAccess.open(_save_path, FileAccess.WRITE)
    if file == null:
        push_error("Could not open save file for writing: %s" % str(FileAccess.get_open_error()))
        return false

    file.store_string(JSON.stringify(payload, "\t"))
    file.flush()
    var write_error := file.get_error()
    file.close()
    return write_error == OK


func load_game() -> Dictionary:
    if not FileAccess.file_exists(_save_path):
        return {
            "ok": false,
            "error": "save_not_found"
        }

    var file := FileAccess.open(_save_path, FileAccess.READ)
    if file == null:
        return {
            "ok": false,
            "error": "save_unreadable"
        }

    var contents := file.get_as_text()
    file.close()
    var json_parser := JSON.new()
    var parse_error := json_parser.parse(contents)
    if parse_error != OK or not json_parser.data is Dictionary:
        return {
            "ok": false,
            "error": "save_invalid_json"
        }
    var parsed: Dictionary = json_parser.data

    if str(parsed.get("game_id", "")) != GAME_ID:
        return {
            "ok": false,
            "error": "save_wrong_game"
        }

    if int(parsed.get("format_version", 0)) != SAVE_FORMAT_VERSION:
        return {
            "ok": false,
            "error": "save_version_unsupported"
        }

    var state = parsed.get("state", null)
    if not state is Dictionary or state.is_empty():
        return {
            "ok": false,
            "error": "save_state_missing"
        }

    return {
        "ok": true,
        "state": state.duplicate(true)
    }


func delete_save() -> bool:
    if not FileAccess.file_exists(_save_path):
        return true
    var absolute_path := ProjectSettings.globalize_path(_save_path)
    return DirAccess.remove_absolute(absolute_path) == OK
