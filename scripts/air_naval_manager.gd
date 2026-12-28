extends RefCounted

signal forces_changed(air_wings: Array, fleets: Array, selected_type: String, selected_id: String)
signal operation_event(message: String)

var air_wings: Array = []
var fleets: Array = []
var selected_type: String = ""
var selected_id: String = ""
var player_country_id: String = "GER"
var _war_checker: Callable
var _visual_update_elapsed: float = 0.0
const VISUAL_UPDATE_INTERVAL: float = 1.0 / 20.0


func _init(war_checker: Callable) -> void:
    _war_checker = war_checker
    _load_forces()


func set_player_country_id(country_id: String) -> bool:
    var normalized := country_id.strip_edges()
    if normalized.is_empty():
        return false
    player_country_id = normalized
    return true


func _load_forces() -> void:
    var file := FileAccess.open("res://data/air_naval.json", FileAccess.READ)
    if file == null:
        push_error("Could not open data/air_naval.json")
        return

    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        push_error("Air and naval force data is invalid JSON.")
        return

    air_wings = _normalize_force_list(parsed.get("air_wings", []))
    fleets = _normalize_force_list(parsed.get("fleets", []))
    forces_changed.emit(air_wings, fleets, selected_type, selected_id)


func _normalize_force_list(sources: Array) -> Array:
    var result: Array = []
    for source in sources:
        if not source is Dictionary:
            continue
        var force: Dictionary = source.duplicate(true)
        var coordinates: Array = force.get("position", [])
        if coordinates.size() < 2:
            continue
        var position := Vector2(float(coordinates[0]), float(coordinates[1]))
        force["position"] = position
        force["target"] = position
        force["moving"] = false
        force["destroyed"] = false
        force["mission"] = "reserve"
        result.append(force)
    return result


func select_force(force_type: String, force_id: String) -> bool:
    var forces := _get_force_list(force_type)
    for force in forces:
        if str(force.get("id", "")) == force_id and not bool(force.get("destroyed", false)):
            selected_type = force_type
            selected_id = force_id
            forces_changed.emit(air_wings, fleets, selected_type, selected_id)
            return true
    return false


func clear_selection() -> void:
    if selected_id.is_empty() and selected_type.is_empty():
        return
    selected_type = ""
    selected_id = ""
    forces_changed.emit(air_wings, fleets, selected_type, selected_id)


func get_selected_force() -> Dictionary:
    for force in _get_force_list(selected_type):
        if str(force.get("id", "")) == selected_id and not bool(force.get("destroyed", false)):
            return force
    return {}


func issue_order(destination: Vector2) -> bool:
    var force := get_selected_force()
    if force.is_empty():
        return false
    if str(force.get("country_id", "")) != player_country_id:
        return false

    var current: Vector2 = force.get("position", Vector2.ZERO)
    if current.distance_to(destination) < 1.0:
        return false

    force["target"] = destination
    force["moving"] = true
    force["mission"] = "patrol"
    forces_changed.emit(air_wings, fleets, selected_type, selected_id)
    return true


func tick(delta: float) -> void:
    var changed := false
    var movement_finished := false
    for forces in [air_wings, fleets]:
        for force in forces:
            if bool(force.get("destroyed", false)) or not bool(force.get("moving", false)):
                continue

            var current: Vector2 = force.get("position", Vector2.ZERO)
            var target: Vector2 = force.get("target", current)
            var step := maxf(float(force.get("speed", 10.0)), 1.0) * maxf(delta, 0.0)
            if current.distance_to(target) <= step:
                force["position"] = target
                force["moving"] = false
                movement_finished = true
                operation_event.emit("%s به محدودهٔ مأموریت رسید." % str(force.get("name", "یگان")))
            else:
                force["position"] = current.move_toward(target, step)
            changed = true

    if changed:
        _visual_update_elapsed += maxf(delta, 0.0)
        if _visual_update_elapsed >= VISUAL_UPDATE_INTERVAL or movement_finished:
            _visual_update_elapsed = 0.0
            forces_changed.emit(air_wings, fleets, selected_type, selected_id)

func advance_day(_day: int, _month: int, _year: int) -> void:
    _resolve_domain(air_wings, "هوایی")
    _resolve_domain(fleets, "دریایی")


func _resolve_domain(forces: Array, domain_name: String) -> void:
    if not _war_checker.is_valid():
        return

    for i in range(forces.size()):
        var first: Dictionary = forces[i]
        if bool(first.get("destroyed", false)) or str(first.get("mission", "reserve")) == "reserve":
            continue

        for j in range(i + 1, forces.size()):
            var second: Dictionary = forces[j]
            if bool(second.get("destroyed", false)) or str(second.get("mission", "reserve")) == "reserve":
                continue

            var first_country := str(first.get("country_id", ""))
            var second_country := str(second.get("country_id", ""))
            if first_country == second_country or not _war_checker.call(first_country, second_country):
                continue

            var first_position: Vector2 = first.get("position", Vector2.ZERO)
            var second_position: Vector2 = second.get("position", Vector2.ZERO)
            var engagement_range := minf(
                float(first.get("engagement_range", 30.0)),
                float(second.get("engagement_range", 30.0))
            )
            if first_position.distance_to(second_position) > engagement_range:
                continue

            var damage_to_first := maxi(1, int(second.get("attack", 40)))
            var damage_to_second := maxi(1, int(first.get("attack", 40)))
            first["strength"] = maxi(0, int(first.get("strength", 0)) - damage_to_first)
            second["strength"] = maxi(0, int(second.get("strength", 0)) - damage_to_second)
            if int(first.get("strength", 0)) <= 0:
                first["destroyed"] = true
                first["moving"] = false
            if int(second.get("strength", 0)) <= 0:
                second["destroyed"] = true
                second["moving"] = false

            operation_event.emit(
                "درگیری %s: %s در برابر %s؛ تلفات قدرت %s و %s." % [
                    domain_name,
                    str(first.get("name", "یگان اول")),
                    str(second.get("name", "یگان دوم")),
                    str(damage_to_first),
                    str(damage_to_second)
                ]
            )

    forces_changed.emit(air_wings, fleets, selected_type, selected_id)




func get_save_state() -> Dictionary:
    return {
        "air_wings": _serialize_force_list(air_wings),
        "fleets": _serialize_force_list(fleets),
        "selected_type": selected_type,
        "selected_id": selected_id
    }


func _serialize_force_list(forces: Array) -> Array:
    var result: Array = []
    for force in forces:
        if not force is Dictionary:
            continue
        var position: Vector2 = force.get("position", Vector2.ZERO)
        var target: Vector2 = force.get("target", position)
        result.append({
            "id": str(force.get("id", "")),
            "position": [position.x, position.y],
            "target": [target.x, target.y],
            "strength": maxi(0, int(force.get("strength", 0))),
            "moving": bool(force.get("moving", false)),
            "destroyed": bool(force.get("destroyed", false)),
            "mission": str(force.get("mission", "reserve"))
        })
    return result


func load_save_state(state: Dictionary) -> bool:
    var saved_air = state.get("air_wings", [])
    var saved_fleets = state.get("fleets", [])
    if not saved_air is Array or not saved_fleets is Array:
        return false

    _apply_force_list(air_wings, saved_air)
    _apply_force_list(fleets, saved_fleets)

    var requested_type := str(state.get("selected_type", ""))
    var requested_id := str(state.get("selected_id", ""))
    selected_type = ""
    selected_id = ""
    if _find_saved_force(requested_type, requested_id):
        selected_type = requested_type
        selected_id = requested_id

    forces_changed.emit(air_wings, fleets, selected_type, selected_id)
    return true


func _apply_force_list(forces: Array, saved_forces: Array) -> void:
    var by_id: Dictionary = {}
    for saved_force in saved_forces:
        if saved_force is Dictionary:
            var force_id := str(saved_force.get("id", ""))
            if not force_id.is_empty():
                by_id[force_id] = saved_force

    for force in forces:
        var force_id := str(force.get("id", ""))
        if not by_id.has(force_id):
            continue
        var saved: Dictionary = by_id[force_id]
        var position: Array = saved.get("position", [])
        var target: Array = saved.get("target", [])
        if position.size() >= 2:
            force["position"] = Vector2(float(position[0]), float(position[1]))
        if target.size() >= 2:
            force["target"] = Vector2(float(target[0]), float(target[1]))
        force["strength"] = maxi(0, int(saved.get("strength", force.get("strength", 0))))
        force["destroyed"] = bool(saved.get("destroyed", false))
        force["moving"] = bool(saved.get("moving", false)) and not bool(force["destroyed"])
        var mission := str(saved.get("mission", "reserve"))
        force["mission"] = mission if mission in ["reserve", "patrol"] else "reserve"


func _find_saved_force(force_type: String, force_id: String) -> bool:
    if force_id.is_empty():
        return false
    for force in _get_force_list(force_type):
        if str(force.get("id", "")) == force_id:
            return not bool(force.get("destroyed", false))
    return false


func _get_force_list(force_type: String) -> Array:
    if force_type == "air":
        return air_wings
    if force_type == "naval":
        return fleets
    return []
