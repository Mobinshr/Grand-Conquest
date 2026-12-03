extends RefCounted

signal combat_event(message: String)
signal country_captured(country_id: String, controller_id: String, controllers: Dictionary)

const BATTLE_RANGE := 18.0
const INFANTRY_ATTACK := 720
const ARMOR_ATTACK := 950
const INFANTRY_DEFENSE := 520
const ARMOR_DEFENSE := 680

var _countries_by_id: Dictionary = {}
var _armies: Array = []
var _controllers: Dictionary = {}
var _war_pairs: Dictionary = {}
var _battles: Dictionary = {}
var _day_counter: int = 0


func _init(countries: Array, armies: Array) -> void:
    _armies = armies
    for country in countries:
        if not country is Dictionary:
            continue
        var country_id := str(country.get("id", ""))
        if country_id.is_empty():
            continue
        _countries_by_id[country_id] = country
        _controllers[country_id] = country_id

    _load_starting_wars()


func _load_starting_wars() -> void:
    var file := FileAccess.open("res://data/wars.json", FileAccess.READ)
    if file == null:
        push_warning("Could not open data/wars.json; no starting wars loaded.")
        return

    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        push_warning("Starting war data is invalid.")
        return

    for pair in parsed.get("starting_wars", []):
        if pair is Array and pair.size() >= 2:
            _set_war(str(pair[0]), str(pair[1]), true)


func _set_war(country_a: String, country_b: String, active: bool) -> void:
    var ids: Array[String] = [country_a, country_b]
    ids.sort()
    var key := "%s|%s" % [ids[0], ids[1]]
    _war_pairs[key] = active


func is_at_war(country_a: String, country_b: String) -> bool:
    var ids: Array[String] = [country_a, country_b]
    ids.sort()
    return bool(_war_pairs.get("%s|%s" % [ids[0], ids[1]], false))


func set_country_war_state(country_a: String, country_b: String, active: bool) -> bool:
    if (
        country_a.is_empty()
        or country_b.is_empty()
        or country_a == country_b
        or not _countries_by_id.has(country_a)
        or not _countries_by_id.has(country_b)
    ):
        return false
    if is_at_war(country_a, country_b) == active:
        return false

    _set_war(country_a, country_b, active)
    if not active:
        var battle_keys: Array = _battles.keys()
        for battle_key in battle_keys:
            if not _battles.has(battle_key):
                continue
            var key := str(battle_key)
            var battle: Dictionary = _battles[key]
            var attacker := _find_unit(str(battle.get("attacker_id", "")))
            var defender := _find_unit(str(battle.get("defender_id", "")))
            if attacker.is_empty() or defender.is_empty():
                continue

            var attacker_country := str(attacker.get("country_id", ""))
            var defender_country := str(defender.get("country_id", ""))
            var same_pair := (
                attacker_country == country_a and defender_country == country_b
            ) or (
                attacker_country == country_b and defender_country == country_a
            )
            if same_pair:
                _end_battle(key, attacker, defender, false)

        combat_event.emit("آتش‌بس میان %s و %s برقرار شد." % [country_a, country_b])
    else:
        combat_event.emit("جنگ میان %s و %s آغاز شد." % [country_a, country_b])

    return true




func get_save_state() -> Dictionary:
    var saved_wars: Array = []
    for key in _war_pairs.keys():
        if not bool(_war_pairs[key]):
            continue
        var ids: PackedStringArray = str(key).split("|")
        if ids.size() == 2:
            saved_wars.append([ids[0], ids[1]])

    var saved_battles: Array = []
    for battle in _battles.values():
        if battle is Dictionary:
            saved_battles.append(battle.duplicate(true))

    return {
        "wars": saved_wars,
        "controllers": _controllers.duplicate(true),
        "battles": saved_battles,
        "day_counter": _day_counter
    }


func load_save_state(state: Dictionary) -> bool:
    var saved_wars = state.get("wars", [])
    if not saved_wars is Array:
        return false

    _war_pairs.clear()
    for pair in saved_wars:
        if pair is Array and pair.size() >= 2:
            var country_a := str(pair[0])
            var country_b := str(pair[1])
            if (
                country_a != country_b
                and _countries_by_id.has(country_a)
                and _countries_by_id.has(country_b)
            ):
                _set_war(country_a, country_b, true)

    _controllers.clear()
    for country_id in _countries_by_id.keys():
        _controllers[str(country_id)] = str(country_id)

    var saved_controllers = state.get("controllers", {})
    if saved_controllers is Dictionary:
        for country_id in saved_controllers.keys():
            var controller_id := str(saved_controllers[country_id])
            if _countries_by_id.has(country_id) and _countries_by_id.has(controller_id):
                _controllers[str(country_id)] = controller_id

    _battles.clear()
    for unit in _armies:
        if unit is Dictionary:
            unit["in_battle"] = false

    var saved_battles = state.get("battles", [])
    if saved_battles is Array:
        for saved_battle in saved_battles:
            if not saved_battle is Dictionary:
                continue
            var attacker_id := str(saved_battle.get("attacker_id", ""))
            var defender_id := str(saved_battle.get("defender_id", ""))
            var attacker := _find_unit(attacker_id)
            var defender := _find_unit(defender_id)
            if attacker.is_empty() or defender.is_empty():
                continue
            if bool(attacker.get("destroyed", false)) or bool(defender.get("destroyed", false)):
                continue
            var attacker_country := str(attacker.get("country_id", ""))
            var defender_country := str(defender.get("country_id", ""))
            if not is_at_war(attacker_country, defender_country):
                continue

            var ids: Array[String] = [attacker_id, defender_id]
            ids.sort()
            var battle_key := "%s|%s" % [ids[0], ids[1]]
            if _battles.has(battle_key):
                continue

            var battle: Dictionary = saved_battle.duplicate(true)
            battle["attacker_id"] = attacker_id
            battle["defender_id"] = defender_id
            battle["rounds"] = maxi(0, int(battle.get("rounds", 0)))
            battle["attacker_losses"] = maxi(0, int(battle.get("attacker_losses", 0)))
            battle["defender_losses"] = maxi(0, int(battle.get("defender_losses", 0)))
            _battles[battle_key] = battle
            attacker["in_battle"] = true
            defender["in_battle"] = true

    _day_counter = maxi(0, int(state.get("day_counter", 0)))
    return true


func get_country_controllers() -> Dictionary:
    return _controllers.duplicate(true)


func get_country_controller(country_id: String) -> String:
    return str(_controllers.get(country_id, country_id))


func check_for_battles() -> void:
    _start_nearby_battles()


func advance_day(_day: int, _month: int, _year: int) -> void:
    _day_counter += 1
    _start_nearby_battles()

    var battle_keys: Array = _battles.keys()
    for key in battle_keys:
        if _battles.has(key):
            _resolve_battle_round(str(key))

    check_conquests()


func check_conquests() -> void:
    for unit in _armies:
        if not unit is Dictionary or bool(unit.get("destroyed", false)):
            continue

        var attacker_country := str(unit.get("country_id", ""))
        var position: Vector2 = unit.get("position", Vector2.ZERO)

        for target_id in _countries_by_id.keys():
            var country_id := str(target_id)
            if country_id == attacker_country:
                continue
            if get_country_controller(country_id) != country_id:
                continue
            if not is_at_war(attacker_country, country_id):
                continue

            var country: Dictionary = _countries_by_id[country_id]
            var raw_capital: Array = country.get("capital_position", [])
            if raw_capital.size() < 2:
                continue

            var capital := Vector2(float(raw_capital[0]), float(raw_capital[1]))
            if position.distance_to(capital) > 12.0:
                continue
            if _has_living_defenders(country_id):
                continue

            _controllers[country_id] = attacker_country
            var country_name := str(country.get("name", country_id))
            var attacker_name := str(_countries_by_id.get(attacker_country, {}).get("name", attacker_country))
            combat_event.emit("پایتخت %s سقوط کرد؛ اکنون تحت کنترل %s است." % [country_name, attacker_name])
            country_captured.emit(country_id, attacker_country, get_country_controllers())
            break


func _start_nearby_battles() -> void:
    for i in range(_armies.size()):
        var first: Dictionary = _armies[i]
        if bool(first.get("destroyed", false)) or bool(first.get("in_battle", false)):
            continue

        for j in range(i + 1, _armies.size()):
            var second: Dictionary = _armies[j]
            if bool(second.get("destroyed", false)) or bool(second.get("in_battle", false)):
                continue

            var first_country := str(first.get("country_id", ""))
            var second_country := str(second.get("country_id", ""))
            if first_country == second_country or not is_at_war(first_country, second_country):
                continue

            var first_position: Vector2 = first.get("position", Vector2.ZERO)
            var second_position: Vector2 = second.get("position", Vector2.ZERO)
            if first_position.distance_to(second_position) > BATTLE_RANGE:
                continue

            var first_id := str(first.get("id", ""))
            var second_id := str(second.get("id", ""))
            var ids: Array[String] = [first_id, second_id]
            ids.sort()
            var key := "%s|%s" % [ids[0], ids[1]]
            if _battles.has(key):
                continue

            var attacker: Dictionary = first
            var defender: Dictionary = second
            if not bool(first.get("moving", false)) and bool(second.get("moving", false)):
                attacker = second
                defender = first

            attacker["in_battle"] = true
            defender["in_battle"] = true
            _battles[key] = {
                "attacker_id": str(attacker.get("id", "")),
                "defender_id": str(defender.get("id", "")),
                "rounds": 0,
                "attacker_losses": 0,
                "defender_losses": 0
            }
            combat_event.emit("درگیری آغاز شد: %s در برابر %s" % [
                str(attacker.get("name", "یگان مهاجم")),
                str(defender.get("name", "یگان مدافع"))
            ])


func _resolve_battle_round(key: String) -> void:
    var battle: Dictionary = _battles[key]
    var attacker := _find_unit(str(battle.get("attacker_id", "")))
    var defender := _find_unit(str(battle.get("defender_id", "")))

    if attacker.is_empty() or defender.is_empty():
        _end_battle(key, attacker, defender, false)
        return

    if bool(attacker.get("destroyed", false)) or bool(defender.get("destroyed", false)):
        _end_battle(key, attacker, defender, false)
        return

    var attacker_type := str(attacker.get("type", "infantry"))
    var defender_type := str(defender.get("type", "infantry"))
    var base_damage_to_defender := ARMOR_ATTACK if attacker_type == "armor" else INFANTRY_ATTACK
    var base_damage_to_attacker := ARMOR_DEFENSE if defender_type == "armor" else INFANTRY_DEFENSE
    var attacker_supply := clampf(float(attacker.get("supply_level", 1.0)), 0.0, 1.0)
    var defender_supply := clampf(float(defender.get("supply_level", 1.0)), 0.0, 1.0)
    var attack_factor := lerpf(0.55, 1.0, attacker_supply)
    var defense_factor := lerpf(0.55, 1.0, defender_supply)
    var damage_to_defender := maxi(1, roundi(float(base_damage_to_defender) * attack_factor))
    var damage_to_attacker := maxi(1, roundi(float(base_damage_to_attacker) * defense_factor))

    var old_attacker := int(attacker.get("strength", 0))
    var old_defender := int(defender.get("strength", 0))
    var new_attacker := maxi(0, old_attacker - damage_to_attacker)
    var new_defender := maxi(0, old_defender - damage_to_defender)

    attacker["strength"] = new_attacker
    defender["strength"] = new_defender
    battle["rounds"] = int(battle.get("rounds", 0)) + 1
    battle["attacker_losses"] = int(battle.get("attacker_losses", 0)) + old_attacker - new_attacker
    battle["defender_losses"] = int(battle.get("defender_losses", 0)) + old_defender - new_defender
    _battles[key] = battle

    if new_attacker <= 0 or new_defender <= 0:
        _end_battle(key, attacker, defender, true)
    else:
        combat_event.emit("نبرد ادامه دارد؛ تلفات این روز: %s نفر مهاجم و %s نفر مدافع." % [
            str(damage_to_attacker), str(damage_to_defender)
        ])


func _end_battle(key: String, attacker: Dictionary, defender: Dictionary, report_result: bool) -> void:
    var battle: Dictionary = _battles.get(key, {})
    if not attacker.is_empty():
        attacker["in_battle"] = false
    if not defender.is_empty():
        defender["in_battle"] = false

    var attacker_alive := not attacker.is_empty() and int(attacker.get("strength", 0)) > 0
    var defender_alive := not defender.is_empty() and int(defender.get("strength", 0)) > 0

    if not attacker.is_empty() and not attacker_alive:
        attacker["destroyed"] = true
        attacker["moving"] = false
    if not defender.is_empty() and not defender_alive:
        defender["destroyed"] = true
        defender["moving"] = false

    if report_result and attacker_alive != defender_alive:
        var winner: Dictionary = attacker if attacker_alive else defender
        var loser: Dictionary = defender if attacker_alive else attacker
        var attacker_losses := int(battle.get("attacker_losses", 0))
        var defender_losses := int(battle.get("defender_losses", 0))
        combat_event.emit("پایان نبرد؛ پیروز: %s. تلفات دو طرف: %s و %s نفر." % [
            str(winner.get("name", "یگان باقی‌مانده")),
            str(attacker_losses),
            str(defender_losses)
        ])
    elif report_result:
        combat_event.emit("نبرد با نابودی هر دو یگان پایان یافت.")

    _battles.erase(key)


func _find_unit(unit_id: String) -> Dictionary:
    for unit in _armies:
        if str(unit.get("id", "")) == unit_id:
            return unit
    return {}


func _has_living_defenders(country_id: String) -> bool:
    for unit in _armies:
        if str(unit.get("country_id", "")) == country_id and not bool(unit.get("destroyed", false)) and int(unit.get("strength", 0)) > 0:
            return true
    return false
