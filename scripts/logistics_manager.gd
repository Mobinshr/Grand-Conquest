extends RefCounted

signal logistics_updated(armies: Array)

const ISOLATION_DECAY_PER_DAY := 0.08

var _armies: Array = []
var _economy_manager
var _province_manager


func _init(armies: Array, economy_manager, province_manager) -> void:
    _armies = armies
    _economy_manager = economy_manager
    _province_manager = province_manager
    refresh_unit_coverage()


func refresh_unit_coverage() -> void:
    for unit in _armies:
        if not unit is Dictionary:
            continue
        var position: Vector2 = unit.get("position", Vector2.ZERO)
        var province: Dictionary = _province_manager.get_province_at(position)
        var covered := not province.is_empty()
        unit["supply_covered"] = covered
        if not covered:
            unit["supply_connected"] = false
        else:
            unit["supply_connected"] = _province_manager.is_supply_connected(
                str(unit.get("country_id", "")),
                str(province.get("id", ""))
            )


func advance_day(_day: int, _month: int, _year: int) -> void:
    var demand_by_country: Dictionary = {}

    for unit in _armies:
        if not unit is Dictionary:
            continue
        if bool(unit.get("destroyed", false)):
            continue

        var position: Vector2 = unit.get("position", Vector2.ZERO)
        var province: Dictionary = _province_manager.get_province_at(position)
        if province.is_empty():
            unit["supply_covered"] = false
            unit["supply_connected"] = false
            continue

        unit["supply_covered"] = true
        var country_id := str(unit.get("country_id", ""))
        var province_id := str(province.get("id", ""))
        var connected: bool = _province_manager.is_supply_connected(country_id, province_id)
        unit["supply_connected"] = connected

        if not connected:
            unit["supply_level"] = maxf(
                0.0,
                float(unit.get("supply_level", 1.0)) - ISOLATION_DECAY_PER_DAY
            )
            continue

        var initial_strength := maxf(float(unit.get("initial_strength", unit.get("strength", 0))), 1.0)
        var strength_ratio := clampf(
            float(unit.get("strength", 0)) / initial_strength,
            0.0,
            1.0
        )
        var supplies_needed := maxf(float(unit.get("supplies_per_day", 2.0)), 0.0) * strength_ratio
        var fuel_needed := maxf(float(unit.get("fuel_per_day", 0.5)), 0.0) * strength_ratio

        var group: Dictionary = demand_by_country.get(country_id, {
            "units": [],
            "supplies": 0.0,
            "fuel": 0.0
        })
        var group_units: Array = group.get("units", [])
        group_units.append(unit)
        group["units"] = group_units
        group["supplies"] = float(group.get("supplies", 0.0)) + supplies_needed
        group["fuel"] = float(group.get("fuel", 0.0)) + fuel_needed
        demand_by_country[country_id] = group

    for country_id in demand_by_country.keys():
        var group: Dictionary = demand_by_country[country_id]
        var fulfilment: float = _economy_manager.consume_resources(
            str(country_id),
            float(group.get("supplies", 0.0)),
            float(group.get("fuel", 0.0))
        )
        for unit in group.get("units", []):
            unit["supply_level"] = fulfilment

    logistics_updated.emit(_armies)
