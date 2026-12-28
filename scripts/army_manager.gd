extends RefCounted

signal armies_changed(armies: Array, selected_id: String)

var armies: Array = []
var selected_id: String = ""
var player_country_id: String = "GER"
var _visual_update_elapsed: float = 0.0
const VISUAL_UPDATE_INTERVAL: float = 1.0 / 20.0


func _init() -> void:
    _load_armies()


func set_player_country_id(country_id: String) -> bool:
    var normalized := country_id.strip_edges()
    if normalized.is_empty():
        return false
    player_country_id = normalized
    return true


func _load_armies() -> void:
    var file := FileAccess.open("res://data/armies.json", FileAccess.READ)
    if file == null:
        push_error("Could not open data/armies.json")
        return

    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        push_error("Army data JSON is invalid.")
        return

    armies.clear()
    for source in parsed.get("armies", []):
        if not source is Dictionary:
            continue

        var unit: Dictionary = source.duplicate(true)
        var coordinates: Array = unit.get("position", [0, 0])
        if coordinates.size() < 2:
            continue

        unit["position"] = Vector2(float(coordinates[0]), float(coordinates[1]))
        unit["initial_strength"] = maxf(float(unit.get("strength", 0)), 1.0)
        unit["supply_level"] = 1.0
        unit["supply_covered"] = false
        unit["supply_connected"] = false
        unit["target"] = Vector2.ZERO
        unit["route"] = []
        unit["moving"] = false
        unit["in_battle"] = false
        unit["destroyed"] = false
        unit["speed"] = float(unit.get("speed", 17.0))
        armies.append(unit)

    armies_changed.emit(armies, selected_id)


func select_unit(unit_id: String) -> void:
    for unit in armies:
        if str(unit.get("id", "")) == unit_id and not bool(unit.get("destroyed", false)):
            selected_id = unit_id
            armies_changed.emit(armies, selected_id)
            return


func clear_selection() -> void:
    if selected_id.is_empty():
        return
    selected_id = ""
    armies_changed.emit(armies, selected_id)


func issue_move(destination: Vector2, route_points: Array = []) -> bool:
    for unit in armies:
        if str(unit.get("id", "")) != selected_id:
            continue
        if bool(unit.get("destroyed", false)) or bool(unit.get("in_battle", false)):
            return false
        if str(unit.get("country_id", "")) != player_country_id:
            return false

        var current: Vector2 = unit.get("position", Vector2.ZERO)
        if current.distance_to(destination) < 2.0:
            return false
        var movement_route: Array = route_points.duplicate()
        if movement_route.is_empty():
            movement_route.append(destination)
        unit["route"] = movement_route
        unit["target"] = destination
        unit["moving"] = true
        armies_changed.emit(armies, selected_id)
        return true
    return false


func tick(delta: float) -> void:
    var changed := false
    var movement_finished := false

    for unit in armies:
        if bool(unit.get("destroyed", false)) or bool(unit.get("in_battle", false)):
            continue
        if not bool(unit.get("moving", false)):
            continue

        var current: Vector2 = unit.get("position", Vector2.ZERO)
        var route: Array = unit.get("route", [])
        var supply_factor := lerpf(
            0.55,
            1.0,
            clampf(float(unit.get("supply_level", 1.0)), 0.0, 1.0)
        )
        var remaining_step := (
            maxf(float(unit.get("speed", 17.0)), 1.0)
            * maxf(delta, 0.0)
            * supply_factor
        )

        while remaining_step > 0.001 and not route.is_empty():
            var waypoint = route[0]
            if not waypoint is Vector2:
                route.pop_front()
                continue

            var distance := current.distance_to(waypoint)
            if distance <= 0.001:
                route.pop_front()
            elif distance <= remaining_step:
                current = waypoint
                remaining_step -= distance
                route.pop_front()
            else:
                current = current.move_toward(waypoint, remaining_step)
                remaining_step = 0.0

        unit["position"] = current
        unit["route"] = route
        unit["moving"] = not route.is_empty()
        if route.is_empty():
            unit["target"] = current
            movement_finished = true
        changed = true

    if changed:
        _visual_update_elapsed += maxf(delta, 0.0)
        # Keep simulation movement frame-based, but cap full map redraws to
        # 20 Hz. A completed movement is published immediately.
        if _visual_update_elapsed >= VISUAL_UPDATE_INTERVAL or movement_finished:
            _visual_update_elapsed = 0.0
            armies_changed.emit(armies, selected_id)

func get_save_state() -> Dictionary:
    var saved_units: Array = []
    for unit in armies:
        if not unit is Dictionary:
            continue
        var position: Vector2 = unit.get("position", Vector2.ZERO)
        var target: Vector2 = unit.get("target", position)
        var saved_route: Array = []
        for waypoint in unit.get("route", []):
            if waypoint is Vector2:
                saved_route.append([waypoint.x, waypoint.y])

        saved_units.append({
            "id": str(unit.get("id", "")),
            "position": [position.x, position.y],
            "target": [target.x, target.y],
            "route": saved_route,
            "strength": int(unit.get("strength", 0)),
            "initial_strength": float(unit.get("initial_strength", 1.0)),
            "supply_level": float(unit.get("supply_level", 1.0)),
            "supply_covered": bool(unit.get("supply_covered", false)),
            "supply_connected": bool(unit.get("supply_connected", false)),
            "moving": bool(unit.get("moving", false)),
            "destroyed": bool(unit.get("destroyed", false))
        })

    return {
        "units": saved_units,
        "selected_id": selected_id
    }


func load_save_state(state: Dictionary) -> bool:
    var saved_units: Array = state.get("units", [])
    var saved_by_id: Dictionary = {}
    for saved_unit in saved_units:
        if saved_unit is Dictionary:
            var unit_id := str(saved_unit.get("id", ""))
            if not unit_id.is_empty():
                saved_by_id[unit_id] = saved_unit

    for unit in armies:
        var unit_id := str(unit.get("id", ""))
        if not saved_by_id.has(unit_id):
            continue

        var saved: Dictionary = saved_by_id[unit_id]
        var raw_position: Array = saved.get("position", [])
        if raw_position.size() >= 2:
            unit["position"] = Vector2(
                float(raw_position[0]),
                float(raw_position[1])
            )

        var raw_target: Array = saved.get("target", [])
        if raw_target.size() >= 2:
            unit["target"] = Vector2(
                float(raw_target[0]),
                float(raw_target[1])
            )

        var restored_route: Array = []
        for raw_waypoint in saved.get("route", []):
            if raw_waypoint is Array and raw_waypoint.size() >= 2:
                restored_route.append(Vector2(
                    float(raw_waypoint[0]),
                    float(raw_waypoint[1])
                ))
        unit["route"] = restored_route

        unit["strength"] = maxi(0, int(saved.get("strength", unit.get("strength", 0))))
        unit["initial_strength"] = maxf(
            float(saved.get("initial_strength", unit.get("initial_strength", 1.0))),
            1.0
        )
        unit["supply_level"] = clampf(float(saved.get("supply_level", 1.0)), 0.0, 1.0)
        unit["supply_covered"] = bool(saved.get("supply_covered", false))
        unit["supply_connected"] = bool(saved.get("supply_connected", false))
        unit["destroyed"] = bool(saved.get("destroyed", false))
        unit["moving"] = (
            bool(saved.get("moving", false))
            and not bool(unit.get("destroyed", false))
            and not restored_route.is_empty()
        )
        # The combat manager restores battle locks from its own validated battle list.
        unit["in_battle"] = false

    var requested_selection := str(state.get("selected_id", ""))
    selected_id = ""
    for unit in armies:
        if str(unit.get("id", "")) == requested_selection and not bool(unit.get("destroyed", false)):
            selected_id = requested_selection
            break

    armies_changed.emit(armies, selected_id)
    return not saved_units.is_empty()


func get_selected_unit() -> Dictionary:
    for unit in armies:
        if str(unit.get("id", "")) == selected_id and not bool(unit.get("destroyed", false)):
            return unit
    return {}
