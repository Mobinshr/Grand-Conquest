extends RefCounted

signal economy_changed(country_id: String, stockpiles: Dictionary)

const RESOURCE_KEYS: Array[String] = ["supplies", "fuel", "manpower"]

var _economies_by_country: Dictionary = {}


func _init(countries: Array) -> void:
    var parsed: Dictionary = {}
    var file := FileAccess.open("res://data/economy.json", FileAccess.READ)
    if file != null:
        var value = JSON.parse_string(file.get_as_text())
        if value is Dictionary:
            parsed = value
        else:
            push_warning("Economy data is invalid; built-in fallback values will be used.")
    else:
        push_warning("Could not open data/economy.json; built-in fallback values will be used.")

    var fallback: Dictionary = {
        "industry": 3,
        "stockpiles": {"supplies": 400, "fuel": 250, "manpower": 18000},
        "storage": {"supplies": 1200, "fuel": 800, "manpower": 45000},
        "daily_production": {"supplies": 8, "fuel": 5, "manpower": 8}
    }
    var default_profile: Dictionary = _merge_profile(
        fallback,
        parsed.get("default", {})
    )

    var configured_profiles: Dictionary = {}
    for source in parsed.get("countries", []):
        if source is Dictionary:
            var country_id := str(source.get("id", ""))
            if not country_id.is_empty():
                configured_profiles[country_id] = source

    _economies_by_country.clear()
    for country in countries:
        if not country is Dictionary:
            continue
        var country_id := str(country.get("id", ""))
        if country_id.is_empty():
            continue
        var profile: Dictionary = _merge_profile(
            default_profile,
            configured_profiles.get(country_id, {})
        )
        _economies_by_country[country_id] = _normalize_profile(profile)

    for country_id in configured_profiles.keys():
        if _economies_by_country.has(country_id):
            continue
        var profile: Dictionary = _merge_profile(
            default_profile,
            configured_profiles[country_id]
        )
        _economies_by_country[country_id] = _normalize_profile(profile)


func _merge_profile(base: Dictionary, override: Dictionary) -> Dictionary:
    var merged: Dictionary = base.duplicate(true)
    for key in ["industry", "stockpiles", "storage", "daily_production"]:
        if not override.has(key):
            continue
        if merged.get(key, null) is Dictionary and override[key] is Dictionary:
            var nested: Dictionary = merged[key].duplicate(true)
            for resource in override[key].keys():
                nested[str(resource)] = maxf(float(override[key][resource]), 0.0)
            merged[key] = nested
        else:
            merged[key] = override[key]
    return merged


func _normalize_profile(source: Dictionary) -> Dictionary:
    var profile: Dictionary = source.duplicate(true)
    profile["industry"] = maxi(0, int(profile.get("industry", 0)))

    var stockpiles: Dictionary = {}
    var storage: Dictionary = {}
    var production: Dictionary = {}
    var raw_stockpiles = profile.get("stockpiles", {})
    var raw_storage = profile.get("storage", {})
    var raw_production = profile.get("daily_production", {})
    if raw_stockpiles is Dictionary:
        stockpiles = raw_stockpiles.duplicate(true)
    if raw_storage is Dictionary:
        storage = raw_storage.duplicate(true)
    if raw_production is Dictionary:
        production = raw_production.duplicate(true)

    for resource in RESOURCE_KEYS:
        var capacity := maxf(float(storage.get(resource, 0.0)), 0.0)
        stockpiles[resource] = clampf(
            float(stockpiles.get(resource, 0.0)),
            0.0,
            capacity
        )
        storage[resource] = capacity
        production[resource] = maxf(float(production.get(resource, 0.0)), 0.0)

    profile["stockpiles"] = stockpiles
    profile["storage"] = storage
    profile["daily_production"] = production
    return profile


func advance_day(_day: int, _month: int, _year: int) -> void:
    for country_id in _economies_by_country.keys():
        var profile: Dictionary = _economies_by_country[country_id]
        var stockpiles: Dictionary = profile.get("stockpiles", {})
        var storage: Dictionary = profile.get("storage", {})
        var production: Dictionary = profile.get("daily_production", {})

        for resource in RESOURCE_KEYS:
            var current := float(stockpiles.get(resource, 0.0))
            var daily_output := float(production.get(resource, 0.0))
            var capacity := float(storage.get(resource, 0.0))
            stockpiles[resource] = minf(current + daily_output, capacity)

        profile["stockpiles"] = stockpiles
        _economies_by_country[country_id] = profile
        economy_changed.emit(str(country_id), stockpiles.duplicate(true))


func consume_resources(
    country_id: String,
    supplies_needed: float,
    fuel_needed: float
) -> float:
    if not _economies_by_country.has(country_id):
        return 0.0

    var profile: Dictionary = _economies_by_country[country_id]
    var stockpiles: Dictionary = profile.get("stockpiles", {})
    var fulfilment := 1.0
    var required_supplies := maxf(supplies_needed, 0.0)
    var required_fuel := maxf(fuel_needed, 0.0)

    if required_supplies > 0.0:
        fulfilment = minf(
            fulfilment,
            float(stockpiles.get("supplies", 0.0)) / required_supplies
        )
    if required_fuel > 0.0:
        fulfilment = minf(
            fulfilment,
            float(stockpiles.get("fuel", 0.0)) / required_fuel
        )
    fulfilment = clampf(fulfilment, 0.0, 1.0)

    stockpiles["supplies"] = maxf(
        0.0,
        float(stockpiles.get("supplies", 0.0)) - required_supplies * fulfilment
    )
    stockpiles["fuel"] = maxf(
        0.0,
        float(stockpiles.get("fuel", 0.0)) - required_fuel * fulfilment
    )
    profile["stockpiles"] = stockpiles
    _economies_by_country[country_id] = profile
    economy_changed.emit(country_id, stockpiles.duplicate(true))
    return fulfilment


func get_country_economy(country_id: String) -> Dictionary:
    var profile: Dictionary = _economies_by_country.get(country_id, {})
    return profile.duplicate(true)


func get_country_summary(country_id: String) -> String:
    var profile := get_country_economy(country_id)
    if profile.is_empty():
        return "اقتصاد ثبت نشده"

    var stockpiles: Dictionary = profile.get("stockpiles", {})
    return "آذوقه %s  •  سوخت %s  •  نیروی انسانی %s" % [
        str(roundi(float(stockpiles.get("supplies", 0.0)))),
        str(roundi(float(stockpiles.get("fuel", 0.0)))),
        str(roundi(float(stockpiles.get("manpower", 0.0))))
    ]


func get_save_state() -> Dictionary:
    return {
        "countries": _economies_by_country.duplicate(true)
    }


func load_save_state(state: Dictionary) -> bool:
    var saved_countries = state.get("countries", {})
    if not saved_countries is Dictionary:
        return false

    for country_id in _economies_by_country.keys():
        var saved_profile = saved_countries.get(country_id, null)
        if not saved_profile is Dictionary:
            continue
        var restored: Dictionary = _normalize_profile(
            _merge_profile(_economies_by_country[country_id], saved_profile)
        )
        _economies_by_country[country_id] = restored
        economy_changed.emit(
            str(country_id),
            restored.get("stockpiles", {}).duplicate(true)
        )
    return true
