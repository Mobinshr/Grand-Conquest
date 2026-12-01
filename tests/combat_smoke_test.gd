extends SceneTree

const ArmyManager = preload("res://scripts/army_manager.gd")
const CombatManager = preload("res://scripts/combat_manager.gd")
const MainScript = preload("res://scripts/main.gd")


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

	print("Combat smoke test passed: battle, casualties, unit destruction and capital capture.")
	quit(0)


func _find_unit(armies: Array, unit_id: String) -> Dictionary:
	for unit in armies:
		if str(unit.get("id", "")) == unit_id:
			return unit
	return {}
