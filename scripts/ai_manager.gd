extends RefCounted

const DEFAULT_PLAYER_COUNTRY_ID := "GER"
const DEFAULT_THINK_INTERVAL_DAYS := 2
const DEFAULT_ENGAGEMENT_RANGE := 18.0

var _armies: Array = []
var _war_checker: Callable
var _route_provider: Callable
var _player_country_id: String = DEFAULT_PLAYER_COUNTRY_ID
var _controlled_country_ids: Dictionary = {}
var _think_interval_days: int = DEFAULT_THINK_INTERVAL_DAYS
var _engagement_range: float = DEFAULT_ENGAGEMENT_RANGE
var _day_counter: int = 0


func _init(armies: Array, war_checker: Callable, route_provider: Callable) -> void:
    _armies = armies
    _war_checker = war_checker
    _route_provider = route_provider
    _load_settings()


func _load_settings() -> void:
    var file := FileAccess.open("res://data/ai.json", FileAccess.READ)
    if file == null:
        push_warning("Could not open data/ai.json; default AI settings will be used.")
        return

    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        push_warning("AI settings are invalid; default AI settings will be used.")
        return

    var player_id := str(parsed.get("player_country_id", DEFAULT_PLAYER_COUNTRY_ID))
    if not player_id.is_empty():
        _player_country_id = player_id

    _think_interval_days = maxi(
        1,
        int(parsed.get("think_interval_days", DEFAULT_THINK_INTERVAL_DAYS))
    )
    _engagement_range = maxf(
        1.0,
        float(parsed.get("engagement_range", DEFAULT_ENGAGEMENT_RANGE))
    )

    _controlled_country_ids.clear()
    var configured_countries: Array = parsed.get("controlled_country_ids", [])
    for country_value in configured_countries:
        var country_id := str(country_value)
        if not country_id.is_empty() and country_id != _player_country_id:
            _controlled_country_ids[country_id] = true


func advance_day(_day: int, _month: int, _year: int) -> void:
    _day_counter += 1
    if _day_counter % _think_interval_days != 0:
        return

    issue_orders()


func issue_orders() -> int:
    if not _war_checker.is_valid():
        return 0

    var issued_orders := 0
    for unit in _armies:
        if not unit is Dictionary:
            continue
        if bool(unit.get("destroyed", false)) or bool(unit.get("in_battle", false)):
            continue
        if bool(unit.get("moving", false)):
            continue

        var country_id := str(unit.get("country_id", ""))
        if country_id.is_empty() or country_id == _player_country_id:
            continue
        if not _controlled_country_ids.has(country_id):
            continue

        var enemy := _find_nearest_enemy(unit, country_id)
        if enemy.is_empty():
            continue

        var current_position: Vector2 = unit.get("position", Vector2.ZERO)
        var enemy_position: Vector2 = enemy.get("position", Vector2.ZERO)
        if current_position.distance_to(enemy_position) <= _engagement_range:
            continue

        if not _route_provider.is_valid():
            continue
        var movement_route: Array = _route_provider.call(
            current_position,
            enemy_position,
            country_id
        )
        if movement_route.is_empty():
            continue

        unit["route"] = movement_route.duplicate()
        unit["target"] = enemy_position
        unit["moving"] = true
        issued_orders += 1

    return issued_orders


func _find_nearest_enemy(unit: Dictionary, country_id: String) -> Dictionary:
    var current_position: Vector2 = unit.get("position", Vector2.ZERO)
    var nearest_enemy: Dictionary = {}
    var nearest_distance := INF

    for candidate in _armies:
        if not candidate is Dictionary:
            continue
        if bool(candidate.get("destroyed", false)) or bool(candidate.get("in_battle", false)):
            continue

        var enemy_country_id := str(candidate.get("country_id", ""))
        if enemy_country_id.is_empty() or enemy_country_id == country_id:
            continue
        if not _war_checker.call(country_id, enemy_country_id):
            continue

        var enemy_position: Vector2 = candidate.get("position", Vector2.ZERO)
        var distance := current_position.distance_to(enemy_position)
        if distance < nearest_distance:
            nearest_distance = distance
            nearest_enemy = candidate

    return nearest_enemy


func get_player_country_id() -> String:
    return _player_country_id


func is_country_ai_controlled(country_id: String) -> bool:
    return _controlled_country_ids.has(country_id)


func get_save_state() -> Dictionary:
    return {"day_counter": _day_counter}


func load_save_state(state: Dictionary) -> bool:
    _day_counter = maxi(0, int(state.get("day_counter", 0)))
    return true
