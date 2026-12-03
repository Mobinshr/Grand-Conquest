extends RefCounted

signal provinces_changed(provinces: Array, controllers: Dictionary)
signal province_captured(province_id: String, province_name: String, controller_id: String)

var provinces: Array = []
var _province_by_id: Dictionary = {}
var _controllers: Dictionary = {}
var _countries_by_id: Dictionary = {}
var _armies: Array = []
var _war_checker: Callable
var _unit_province_by_id: Dictionary = {}


func _init(countries: Array, armies: Array, war_checker: Callable) -> void:
    _armies = armies
    _war_checker = war_checker

    for country in countries:
        if country is Dictionary:
            var country_id := str(country.get("id", ""))
            _countries_by_id[country_id] = country

    _load_provinces()


func _load_provinces() -> void:
    var file := FileAccess.open("res://data/provinces.json", FileAccess.READ)
    if file == null:
        push_error("Could not open data/provinces.json")
        return

    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        push_error("Province data JSON is invalid.")
        return

    provinces.clear()
    _province_by_id.clear()
    _controllers.clear()

    for source in parsed.get("provinces", []):
        if not source is Dictionary:
            continue
        var province: Dictionary = source.duplicate(true)
        var coordinates: Array = province.get("center", [0, 0])
        if coordinates.size() < 2:
            continue
        province["center"] = Vector2(float(coordinates[0]), float(coordinates[1]))
        province["polygon_points"] = _read_polygon(province.get("polygon", []))
        provinces.append(province)
        var province_id := str(province.get("id", ""))
        var country_id := str(province.get("country_id", ""))
        _province_by_id[province_id] = province
        _controllers[province_id] = country_id

    _remember_army_provinces()
    provinces_changed.emit(provinces, get_controllers())


func _read_polygon(raw_points: Array) -> PackedVector2Array:
    var points := PackedVector2Array()
    for raw_point in raw_points:
        if raw_point is Array and raw_point.size() >= 2:
            points.append(Vector2(float(raw_point[0]), float(raw_point[1])))
    return points


func get_controllers() -> Dictionary:
    return _controllers.duplicate(true)


func get_save_state() -> Dictionary:
    return {"controllers": _controllers.duplicate(true)}


func load_save_state(state: Dictionary) -> bool:
    var saved_controllers = state.get("controllers", {})
    if not saved_controllers is Dictionary:
        return false

    for province_id in _province_by_id.keys():
        var province: Dictionary = _province_by_id[province_id]
        var owner_id := str(province.get("country_id", ""))
        var controller_id := str(saved_controllers.get(province_id, owner_id))
        if _countries_by_id.has(controller_id):
            _controllers[province_id] = controller_id
        else:
            _controllers[province_id] = owner_id

    _remember_army_provinces()
    provinces_changed.emit(provinces, get_controllers())
    return true




func get_province(province_id: String) -> Dictionary:
    return _province_by_id.get(province_id, {})


func get_province_at(position: Vector2) -> Dictionary:
    for index in range(provinces.size() - 1, -1, -1):
        var province: Dictionary = provinces[index]
        var polygon: PackedVector2Array = province.get("polygon_points", PackedVector2Array())
        if polygon.size() >= 3 and Geometry2D.is_point_in_polygon(position, polygon):
            return province
    return {}


func get_controller(province_id: String) -> String:
    if not _province_by_id.has(province_id):
        return ""
    return str(_controllers.get(province_id, ""))


func get_country_provinces(country_id: String) -> Array:
    var result: Array = []
    for province in provinces:
        if str(province.get("country_id", "")) == country_id:
            result.append(province)
    return result



func is_supply_connected(country_id: String, province_id: String) -> bool:
    if country_id.is_empty() or province_id.is_empty():
        return false
    if not _province_by_id.has(province_id):
        return false

    var capital_ids: Array[String] = []
    for province in provinces:
        var candidate_id := str(province.get("id", ""))
        if str(province.get("country_id", "")) != country_id:
            continue
        if not bool(province.get("capital", false)):
            continue
        if get_controller(candidate_id) == country_id:
            capital_ids.append(candidate_id)

    if capital_ids.is_empty():
        return false

    var frontier: Array[String] = []
    var visited: Dictionary = {}
    for capital_id in capital_ids:
        frontier.append(capital_id)
        visited[capital_id] = true

    while not frontier.is_empty():
        var current_id: String = frontier.pop_front()
        if current_id == province_id:
            return true

        var current: Dictionary = get_province(current_id)
        for neighbor_value in current.get("neighbors", []):
            var neighbor_id := str(neighbor_value)
            if visited.has(neighbor_id) or not _province_by_id.has(neighbor_id):
                continue
            if get_controller(neighbor_id) != country_id:
                continue
            visited[neighbor_id] = true
            frontier.append(neighbor_id)

    return false

func get_frontlines() -> Array:
    var lines: Array = []
    var seen: Dictionary = {}

    for province in provinces:
        var province_id := str(province.get("id", ""))
        var country_id := str(province.get("country_id", ""))
        var controller_id := get_controller(province_id)
        var neighbors: Array = province.get("neighbors", [])

        for neighbor_value in neighbors:
            var neighbor_id := str(neighbor_value)
            var ids: Array[String] = [province_id, neighbor_id]
            ids.sort()
            var key := "%s|%s" % [ids[0], ids[1]]
            if seen.has(key) or not _province_by_id.has(neighbor_id):
                continue
            seen[key] = true

            var neighbor: Dictionary = _province_by_id[neighbor_id]
            var neighbor_country := str(neighbor.get("country_id", ""))
            var neighbor_controller := get_controller(neighbor_id)
            if controller_id == neighbor_controller:
                continue

            if not _war_checker.is_valid():
                continue
            if not _war_checker.call(controller_id, neighbor_controller):
                continue

            lines.append({
                "from": province.get("center", Vector2.ZERO),
                "to": neighbor.get("center", Vector2.ZERO),
                "province_a": province_id,
                "province_b": neighbor_id
            })

    return lines


func get_network_validation_errors() -> Array[String]:
    var issues: Array[String] = []
    for province in provinces:
        var province_id := str(province.get("id", ""))
        for neighbor_value in province.get("neighbors", []):
            var neighbor_id := str(neighbor_value)
            if neighbor_id == province_id:
                issues.append("%s links to itself" % province_id)
                continue
            if not _province_by_id.has(neighbor_id):
                issues.append("%s references missing neighbor %s" % [province_id, neighbor_id])
                continue
            var neighbor: Dictionary = get_province(neighbor_id)
            var reverse_neighbors: Array = neighbor.get("neighbors", [])
            if not reverse_neighbors.has(province_id):
                issues.append("%s -> %s is not reciprocal" % [province_id, neighbor_id])
    return issues


func get_movement_route(
    start_position: Vector2,
    destination: Vector2,
    moving_country_id: String
) -> Array:
    var start_province := get_province_at(start_position)
    var destination_province := get_province_at(destination)
    if start_province.is_empty() or destination_province.is_empty():
        return []

    var start_id := str(start_province.get("id", ""))
    var destination_id := str(destination_province.get("id", ""))
    if start_id.is_empty() or destination_id.is_empty():
        return []
    if start_id == destination_id:
        return [destination]

    var frontier: Array[String] = [start_id]
    var came_from: Dictionary = {start_id: ""}
    var found_destination := false

    while not frontier.is_empty() and not found_destination:
        var current_id: String = frontier.pop_front()
        var current_province: Dictionary = get_province(current_id)
        for neighbor_value in current_province.get("neighbors", []):
            var neighbor_id := str(neighbor_value)
            if came_from.has(neighbor_id):
                continue
            if not _can_enter_province(neighbor_id, moving_country_id):
                continue

            came_from[neighbor_id] = current_id
            if neighbor_id == destination_id:
                found_destination = true
                break
            frontier.append(neighbor_id)

    if not came_from.has(destination_id):
        return []

    var path_ids: Array[String] = []
    var cursor := destination_id
    while cursor != start_id:
        path_ids.push_front(cursor)
        cursor = str(came_from.get(cursor, ""))
        if cursor.is_empty():
            return []

    var route: Array = []
    for province_id in path_ids:
        var province: Dictionary = get_province(province_id)
        route.append(province.get("center", destination))

    if route.is_empty():
        route.append(destination)
    else:
        var last_waypoint: Vector2 = route[route.size() - 1]
        if last_waypoint.distance_to(destination) > 0.5:
            route.append(destination)
        else:
            route[route.size() - 1] = destination
    return route


func _can_enter_province(province_id: String, moving_country_id: String) -> bool:
    var province: Dictionary = get_province(province_id)
    if province.is_empty():
        return false

    var owner_id := str(province.get("country_id", ""))
    var controller_id := get_controller(province_id)
    if controller_id == moving_country_id:
        return true
    if not _war_checker.is_valid():
        return false

    return bool(
        _war_checker.call(moving_country_id, owner_id)
        or _war_checker.call(moving_country_id, controller_id)
    )


func _remember_army_provinces() -> void:
    _unit_province_by_id.clear()
    for unit in _armies:
        if not unit is Dictionary:
            continue
        var unit_id := str(unit.get("id", ""))
        if unit_id.is_empty():
            continue
        var position: Vector2 = unit.get("position", Vector2.ZERO)
        var province := get_province_at(position)
        _unit_province_by_id[unit_id] = str(province.get("id", ""))


func check_captures() -> void:
    for unit in _armies:
        if not unit is Dictionary:
            continue
        if bool(unit.get("destroyed", false)) or bool(unit.get("in_battle", false)):
            continue

        var attacker_country := str(unit.get("country_id", ""))
        var unit_id := str(unit.get("id", ""))
        var position: Vector2 = unit.get("position", Vector2.ZERO)
        var province := get_province_at(position)
        var province_id := str(province.get("id", ""))
        var previous_province_id := str(_unit_province_by_id.get(unit_id, ""))
        _unit_province_by_id[unit_id] = province_id
        if province_id.is_empty() or province_id == previous_province_id:
            continue

        var defender_country := str(province.get("country_id", ""))
        var current_controller := get_controller(province_id)
        if defender_country == attacker_country or current_controller == attacker_country:
            continue
        if not _war_checker.is_valid() or not _war_checker.call(attacker_country, defender_country):
            continue
        if _has_defenders_in_province(province):
            continue

        _controllers[province_id] = attacker_country
        var province_name := str(province.get("name", province_id))
        province_captured.emit(province_id, province_name, attacker_country)
        provinces_changed.emit(provinces, get_controllers())


func _has_defenders_in_province(province: Dictionary) -> bool:
    var defender_country := str(province.get("country_id", ""))
    var polygon: PackedVector2Array = province.get("polygon_points", PackedVector2Array())

    for unit in _armies:
        if not unit is Dictionary or bool(unit.get("destroyed", false)):
            continue
        if str(unit.get("country_id", "")) != defender_country:
            continue
        var unit_position: Vector2 = unit.get("position", Vector2.ZERO)
        if polygon.size() >= 3 and Geometry2D.is_point_in_polygon(unit_position, polygon):
            return true

    return false


func is_capital_captured(country_id: String) -> bool:
    for province in provinces:
        if str(province.get("country_id", "")) == country_id and bool(province.get("capital", false)):
            return get_controller(str(province.get("id", ""))) != country_id
    return false


func get_control_summary(country_id: String) -> String:
    var country_provinces := get_country_provinces(country_id)
    if country_provinces.is_empty():
        return ""

    var captured := 0
    for province in country_provinces:
        if get_controller(str(province.get("id", ""))) != country_id:
            captured += 1

    return "%d/%d استان تحت کنترل دشمن" % [captured, country_provinces.size()]
