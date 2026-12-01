extends SceneTree

const ArmyManager = preload("res://scripts/army_manager.gd")
const CombatManager = preload("res://scripts/combat_manager.gd")
const MainScript = preload("res://scripts/main.gd")
const ProvinceManager = preload("res://scripts/province_manager.gd")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	assert(MainScript != null, "Main scene script must compile without parse errors.")
	var country_file := FileAccess.open("res://data/countries.json", FileAccess.READ)
	assert(country_file != null, "Country data file must exist.")
	var country_data = JSON.parse_string(country_file.get_as_text())
	assert(country_data is Dictionary, "Country data must be valid JSON.")

	var army_manager = ArmyManager.new()
	var armies: Array = army_manager.armies
	var german_armor := _find_unit(armies, "GER-ARM-1")
	var polish_defender := _find_unit(armies, "POL-INF-1")
	var polish_reserve := _find_unit(armies, "POL-INF-2")
	assert(not german_armor.is_empty(), "German armor test unit must exist.")
	assert(not polish_defender.is_empty(), "Polish defender test unit must exist.")
	assert(not polish_reserve.is_empty(), "Polish reserve test unit must exist.")

	german_armor["position"] = Vector2(540.0, 190.0)
	polish_defender["position"] = Vector2(550.0, 190.0)

	var combat_manager = CombatManager.new(country_data.get("countries", []), armies)
	var province_file := FileAccess.open("res://data/provinces.json", FileAccess.READ)
	assert(province_file != null, "Province data file must exist.")
	var province_data = JSON.parse_string(province_file.get_as_text())
	assert(province_data is Dictionary, "Province data must be valid JSON.")
	var province_manager = ProvinceManager.new(
		country_data.get("countries", []),
		armies,
		Callable(combat_manager, "is_at_war")
	)
	assert(province_manager.provinces.size() >= 7, "The central European theatre must contain at least seven provinces.")
	assert(province_manager.get_frontlines().size() >= 2, "Germany and Poland must have a visible frontline.")
	assert(combat_manager.is_at_war("GER", "POL"), "Germany and Poland must be at war in the starting scenario.")
	combat_manager.check_for_battles()
	assert(bool(german_armor.get("in_battle", false)), "Nearby enemy units must enter battle.")
	assert(bool(polish_defender.get("in_battle", false)), "Both units must be locked in battle.")

	var days := 0
	while not bool(polish_defender.get("destroyed", false)) and days < 30:
		combat_manager.advance_day(1, 9, 1939)
		days += 1

	assert(bool(polish_defender.get("destroyed", false)), "The weaker Polish defender should be defeated after repeated combat rounds.")
	assert(not bool(german_armor.get("destroyed", false)), "The stronger German armor should survive this test battle.")

	polish_reserve["destroyed"] = true
	polish_reserve["strength"] = 0
	german_armor["position"] = Vector2(551.0, 190.0)
	combat_manager.check_conquests()
	assert(combat_manager.get_country_controller("POL") == "GER", "Reaching Warsaw after all Polish defenders are gone must capture Poland.")

	# Test regional capture independently from full-country conquest.
	german_armor["destroyed"] = false
	german_armor["strength"] = 14500
	german_armor["position"] = Vector2(540.0, 177.0)
	polish_defender["destroyed"] = false
	polish_defender["strength"] = 11000
	polish_defender["position"] = Vector2(560.0, 197.0)
	polish_reserve["destroyed"] = false
	polish_reserve["strength"] = 9000
	polish_reserve["position"] = Vector2(558.0, 205.0)
	var province_combat = CombatManager.new(country_data.get("countries", []), armies)
	var province_manager_test = ProvinceManager.new(
		country_data.get("countries", []),
		armies,
		Callable(province_combat, "is_at_war")
	)
	province_manager_test.check_captures()
	assert(province_manager_test.get_controller("POL-WEST") == "GER", "An undefended border province should be captured when entered.")

	polish_defender["destroyed"] = true
	polish_defender["strength"] = 0
	polish_reserve["destroyed"] = true
	polish_reserve["strength"] = 0
	german_armor["position"] = Vector2(560.0, 197.0)
	province_manager_test.check_captures()
	assert(province_manager_test.is_capital_captured("POL"), "Entering Warsaw after all defenders are gone should capture the capital province.")

	print("Gameplay smoke tests passed: combat, casualties, province capture, frontline and capital province.")
	quit(0)


func _find_unit(armies: Array, unit_id: String) -> Dictionary:
	for unit in armies:
		if str(unit.get("id", "")) == unit_id:
			return unit
	return {}
