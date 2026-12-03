extends RefCounted

signal diplomacy_changed(country_a: String, country_b: String, summary: String)
signal diplomacy_event(message: String)

const RELATION_MIN := -100
const RELATION_MAX := 100
const RELATION_IMPROVEMENT := 10
const WAR_RELATION_PENALTY := 30
const PEACE_RELATION_BONUS := 15

var player_country_id: String = "GER"
var truce_duration_days: int = 30
var _country_ids: Dictionary = {}
var _relations: Dictionary = {}
var _truce_days: Dictionary = {}
var _war_checker: Callable
var _war_setter: Callable


func _init(countries: Array, war_checker: Callable, war_setter: Callable) -> void:
    _war_checker = war_checker
    _war_setter = war_setter
    for country in countries:
        if country is Dictionary:
            var country_id := str(country.get("id", ""))
            if not country_id.is_empty():
                _country_ids[country_id] = true
    _load_settings()


func _load_settings() -> void:
    var file := FileAccess.open("res://data/diplomacy.json", FileAccess.READ)
    if file == null:
        push_warning("Could not open data/diplomacy.json; default diplomatic relations will be used.")
        return

    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        push_warning("Diplomacy settings are invalid; defaults will be used.")
        return

    var configured_player := str(parsed.get("player_country_id", player_country_id))
    if _country_ids.has(configured_player):
        player_country_id = configured_player
    truce_duration_days = maxi(1, int(parsed.get("truce_days", truce_duration_days)))

    var default_relation := clampi(
        int(parsed.get("default_relation", 0)),
        RELATION_MIN,
        RELATION_MAX
    )
    for country_a in _country_ids.keys():
        for country_b in _country_ids.keys():
            if country_a == country_b:
                continue
            _relations[_pair_key(str(country_a), str(country_b))] = default_relation

    for source in parsed.get("relations", []):
        if not source is Dictionary:
            continue
        var country_a := str(source.get("a", ""))
        var country_b := str(source.get("b", ""))
        if not _valid_pair(country_a, country_b):
            continue
        _relations[_pair_key(country_a, country_b)] = clampi(
            int(source.get("value", default_relation)),
            RELATION_MIN,
            RELATION_MAX
        )


func improve_relations(country_a: String, country_b: String) -> bool:
    if not _valid_pair(country_a, country_b):
        return false
    if not _war_checker.is_valid() or _war_checker.call(country_a, country_b):
        return false

    var key := _pair_key(country_a, country_b)
    var current := int(_relations.get(key, 0))
    var updated := mini(RELATION_MAX, current + RELATION_IMPROVEMENT)
    if updated == current:
        return false

    _relations[key] = updated
    _emit_change(country_a, country_b, "روابط بهتر شد")
    return true


func declare_war(country_a: String, country_b: String) -> bool:
    if not _valid_pair(country_a, country_b):
        return false
    if not _war_setter.is_valid() or not _war_checker.is_valid():
        return false
    if _war_checker.call(country_a, country_b):
        return false
    if get_truce_days(country_a, country_b) > 0:
        return false
    if not _war_setter.call(country_a, country_b, true):
        return false

    var key := _pair_key(country_a, country_b)
    _relations[key] = maxi(
        RELATION_MIN,
        int(_relations.get(key, 0)) - WAR_RELATION_PENALTY
    )
    _emit_change(country_a, country_b, "جنگ اعلام شد")
    diplomacy_event.emit("%s و %s وارد جنگ شدند." % [country_a, country_b])
    return true


func offer_peace(country_a: String, country_b: String) -> bool:
    if not _valid_pair(country_a, country_b):
        return false
    if not _war_setter.is_valid() or not _war_checker.is_valid():
        return false
    if not _war_checker.call(country_a, country_b):
        return false
    if not _war_setter.call(country_a, country_b, false):
        return false

    var key := _pair_key(country_a, country_b)
    _relations[key] = mini(
        RELATION_MAX,
        int(_relations.get(key, 0)) + PEACE_RELATION_BONUS
    )
    _truce_days[key] = truce_duration_days
    _emit_change(country_a, country_b, "آتش‌بس برقرار شد")
    diplomacy_event.emit("میان %s و %s آتش‌بس برقرار شد." % [country_a, country_b])
    return true


func advance_day(_day: int, _month: int, _year: int) -> void:
    for key in _truce_days.keys():
        var remaining := maxi(0, int(_truce_days[key]) - 1)
        if remaining <= 0:
            _truce_days.erase(key)
        else:
            _truce_days[key] = remaining

        var countries: PackedStringArray = str(key).split("|")
        if countries.size() == 2:
            diplomacy_changed.emit(
                countries[0],
                countries[1],
                get_status_summary(countries[0], countries[1])
            )


func is_at_war(country_a: String, country_b: String) -> bool:
    if not _valid_pair(country_a, country_b) or not _war_checker.is_valid():
        return false
    return bool(_war_checker.call(country_a, country_b))


func get_relation(country_a: String, country_b: String) -> int:
    if not _valid_pair(country_a, country_b):
        return 0
    return int(_relations.get(_pair_key(country_a, country_b), 0))


func get_truce_days(country_a: String, country_b: String) -> int:
    if not _valid_pair(country_a, country_b):
        return 0
    return int(_truce_days.get(_pair_key(country_a, country_b), 0))


func get_status_summary(country_a: String, country_b: String) -> String:
    if not _valid_pair(country_a, country_b):
        return "کشور نامعتبر"
    if country_a == country_b:
        return "کشور بازیکن"
    var status := "در جنگ" if is_at_war(country_a, country_b) else "صلح"
    var truce := get_truce_days(country_a, country_b)
    if truce > 0:
        status = "آتش‌بس: %s روز" % str(truce)
    return "%s  •  رابطه: %s" % [
        status,
        str(get_relation(country_a, country_b))
    ]


func _emit_change(country_a: String, country_b: String, action: String) -> void:
    diplomacy_changed.emit(
        country_a,
        country_b,
        "%s  •  رابطه: %s" % [
            action,
            str(get_relation(country_a, country_b))
        ]
    )


func _valid_pair(country_a: String, country_b: String) -> bool:
    return (
        not country_a.is_empty()
        and not country_b.is_empty()
        and country_a != country_b
        and _country_ids.has(country_a)
        and _country_ids.has(country_b)
    )


func _pair_key(country_a: String, country_b: String) -> String:
    var ids: Array[String] = [country_a, country_b]
    ids.sort()
    return "%s|%s" % [ids[0], ids[1]]


func get_save_state() -> Dictionary:
    return {
        "player_country_id": player_country_id,
        "truce_duration_days": truce_duration_days,
        "relations": _relations.duplicate(true),
        "truce_days": _truce_days.duplicate(true)
    }


func load_save_state(state: Dictionary) -> bool:
    var saved_relations = state.get("relations", {})
    var saved_truces = state.get("truce_days", {})
    if not saved_relations is Dictionary or not saved_truces is Dictionary:
        return false

    var saved_player := str(state.get("player_country_id", player_country_id))
    if _country_ids.has(saved_player):
        player_country_id = saved_player
    truce_duration_days = maxi(
        1,
        int(state.get("truce_duration_days", truce_duration_days))
    )

    for key in saved_relations.keys():
        var countries: PackedStringArray = str(key).split("|")
        if countries.size() != 2 or not _valid_pair(countries[0], countries[1]):
            continue
        _relations[str(key)] = clampi(
            int(saved_relations[key]),
            RELATION_MIN,
            RELATION_MAX
        )

    _truce_days.clear()
    for key in saved_truces.keys():
        var countries: PackedStringArray = str(key).split("|")
        if countries.size() != 2 or not _valid_pair(countries[0], countries[1]):
            continue
        var remaining := maxi(0, int(saved_truces[key]))
        if remaining > 0:
            _truce_days[str(key)] = remaining

    for key in _truce_days.keys():
        var countries: PackedStringArray = str(key).split("|")
        if countries.size() == 2:
            diplomacy_changed.emit(
                countries[0],
                countries[1],
                get_status_summary(countries[0], countries[1])
            )
    return true
