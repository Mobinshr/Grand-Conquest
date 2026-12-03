extends SceneTree

const ArmyManager = preload("res://scripts/army_manager.gd")
const CombatManager = preload("res://scripts/combat_manager.gd")
const MainScript = preload("res://scripts/main.gd")
const ProvinceManager = preload("res://scripts/province_manager.gd")
const AIManager = preload("res://scripts/ai_manager.gd")


func _initialize() -> void:
    call_deferred("_run_tests")


func _run_tests() -> void:
    assert(MainScript != null, "Main scene script must compile without parse errors.")

    var country_file := FileAccess.open("res://data/countries.json", FileAccess.READ)
    assert(country_file != null, "Country seed data file must exist.")
    var country_data = JSON.parse_string(country_file.get_as_text())
    assert(country_data is Dictionary, "Country seed data must be valid JSON.")

    var historical_file := FileAccess.open("res://data/world_1939.json", FileAccess.READ)
    assert(historical_file != null, "The dated historical world map must be generated before tests.")
    var historical_data = JSON.parse_string(historical_file.get_as_text())
    assert(historical_data is Dictionary, "Historical map output must be valid JSON.")
    assert(str(historical_data.get("scenario_date", "")) == "1939-09-01", "The map must match the scenario start date.")
    var historical_countries: Array = historical_data.get("countries", [])
    assert(historical_countries.size() >= 40, "The historical map must contain global country data.")

    var historical_germany := _find_country(historical_countries, "GER")
    var historical_poland := _find_country(historical_countries, "POL")
    assert(not historical_germany.is_empty(), "Germany must exist in the 1939 map.")
    assert(not historical_poland.is_empty(), "Poland must exist in the 1939 map.")
    assert(historical_germany.get("polygons", []).size() > 0, "Germany must have historical boundary geometry.")
    assert(historical_poland.get("polygons", []).size() > 0, "Poland must have historical boundary geometry.")
    assert(historical_germany.get("capital_position", []).size() == 2, "Berlin must have a projected map position.")
    assert(historical_poland.get("capital_position", []).size() == 2, "Warsaw must have a projected map position.")

    var army_manager = ArmyManager.new()
    var armies: Array = army_manager.armies
    var german_armor := _find_unit(armies, "GER-ARM-1")
    var polish_defender := _find_unit(armies, "POL-INF-1")
    var polish_reserve := _find_unit(armies, "POL-INF-2")
    assert(not german_armor.is_empty(), "German armor test unit must exist.")
    assert(not polish_defender.is_empty(), "Polish defender test unit must exist.")
    assert(not polish_reserve.is_empty(), "Polish reserve test unit must exist.")

    german_armor["position"] = Vector2(545.0, 165.0)
    polish_defender["position"] = Vector2(555.0, 165.0)

    var combat_manager = CombatManager.new(historical_countries, armies)
    var province_file := FileAccess.open("res://data/provinces.json", FileAccess.READ)
    assert(province_file != null, "Province data file must exist.")
    var province_data = JSON.parse_string(province_file.get_as_text())
    assert(province_data is Dictionary, "Province data must be valid JSON.")
    var province_manager = ProvinceManager.new(
        historical_countries,
        armies,
        Callable(combat_manager, "is_at_war")
    )
    assert(province_manager.provinces.size() >= 7, "The central European theatre must contain at least seven operational areas.")
    print("Checkpoint: validate operational-area graph")
    assert(
        province_manager.get_network_validation_errors().is_empty(),
        "Every operational-area link must reference an existing area and be reciprocal."
    )
    var routed_destination := Vector2(559.0, 165.0)
    var movement_route: Array = province_manager.get_movement_route(
        Vector2(522.0, 166.0),
        routed_destination,
        "GER"
    )
    assert(
        movement_route.size() >= 2,
        "A connected land route must be found from western Germany to the Warsaw area."
    )
    var final_route_point: Vector2 = movement_route[movement_route.size() - 1]
    assert(
        final_route_point.distance_to(routed_destination) < 0.01,
        "A movement route must terminate at the requested destination."
    )
    assert(
        province_manager.get_movement_route(
            Vector2(522.0, 166.0),
            Vector2(100.0, 100.0),
            "GER"
        ).is_empty(),
        "A land army must not receive a route to a point outside the operational-area network."
    )
    print("Checkpoint: route graph and endpoint checks passed")
    assert(province_manager.get_frontlines().size() >= 2, "Germany and Poland must have a visible frontline.")
    assert(combat_manager.is_at_war("GER", "POL"), "Germany and Poland must be at war on 1 September 1939.")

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
    german_armor["position"] = Vector2(558.37, 164.64)
    combat_manager.check_conquests()
    assert(combat_manager.get_country_controller("POL") == "GER", "Reaching Warsaw after all Polish defenders are gone must capture Poland.")

    # Test operational-area capture independently from full-country conquest.
    german_armor["destroyed"] = false
    german_armor["strength"] = 14500
    german_armor["position"] = Vector2(545.0, 165.0)
    polish_defender["destroyed"] = false
    polish_defender["strength"] = 11000
    polish_defender["position"] = Vector2(559.0, 165.0)
    polish_reserve["destroyed"] = false
    polish_reserve["strength"] = 9000
    polish_reserve["position"] = Vector2(550.5, 176.0)

    var province_combat = CombatManager.new(historical_countries, armies)
    var province_manager_test = ProvinceManager.new(
        historical_countries,
        armies,
        Callable(province_combat, "is_at_war")
    )
    province_manager_test.check_captures()
    assert(
        province_manager_test.get_controller("POL-WEST") == "POL",
        "A unit already inside a foreign area at scenario start must not capture it automatically."
    )

    german_armor["position"] = Vector2(522.0, 166.0)
    province_manager_test.check_captures()
    german_armor["position"] = Vector2(545.0, 165.0)
    province_manager_test.check_captures()
    assert(
        province_manager_test.get_controller("POL-WEST") == "GER",
        "An undefended border operational area should be captured after a unit enters it."
    )

    polish_defender["destroyed"] = true
    polish_defender["strength"] = 0
    polish_reserve["destroyed"] = true
    polish_reserve["strength"] = 0
    german_armor["position"] = Vector2(559.0, 166.0)
    province_manager_test.check_captures()
    assert(province_manager_test.is_capital_captured("POL"), "Entering the Warsaw operational area after all defenders are gone should capture the capital area.")

    print("Checkpoint: combat and province capture checks passed")
    var ai_test_armies: Array = [
        {
            "id": "PLAYER-GER-1",
            "country_id": "GER",
            "position": Vector2(300.0, 100.0),
            "target": Vector2.ZERO,
            "moving": false,
            "in_battle": false,
            "destroyed": false
        },
        {
            "id": "AI-POL-1",
            "country_id": "POL",
            "position": Vector2(400.0, 100.0),
            "target": Vector2.ZERO,
            "moving": false,
            "in_battle": false,
            "destroyed": false
        }
    ]
    ai_test_armies[0]["position"] = Vector2(522.0, 166.0)
    ai_test_armies[1]["position"] = Vector2(559.0, 165.0)
    var ai_combat_test = CombatManager.new(historical_countries, ai_test_armies)
    var ai_province_manager = ProvinceManager.new(
        historical_countries,
        ai_test_armies,
        Callable(ai_combat_test, "is_at_war")
    )
    var ai_manager = AIManager.new(
        ai_test_armies,
        Callable(ai_combat_test, "is_at_war"),
        Callable(ai_province_manager, "get_movement_route")
    )
    assert(ai_manager.get_player_country_id() == "GER", "Germany must remain the configured player country.")
    assert(ai_manager.is_country_ai_controlled("POL"), "Poland must be controlled by the initial AI.")
    ai_manager.advance_day(2, 9, 1939)
    assert(
        not bool(ai_test_armies[1].get("moving", false)),
        "The AI must respect its configured two-day thinking interval."
    )
    ai_manager.advance_day(3, 9, 1939)
    assert(
        bool(ai_test_armies[1].get("moving", false)),
        "The Polish AI must issue a movement order toward an enemy at war."
    )
    assert(
        not bool(ai_test_armies[0].get("moving", false)),
        "The AI must not issue orders to the player-controlled German army."
    )
    var ai_target: Vector2 = ai_test_armies[1].get("target", Vector2.ZERO)
    assert(
        ai_target == Vector2(522.0, 166.0),
        "The AI must target the nearest eligible enemy unit."
    )
    assert(
        not ai_test_armies[1].get("route", []).is_empty(),
        "AI movement must use the same connected operational-area route system as player orders."
    )

    print("Checkpoint: country AI route checks passed")
    var movement_manager = ArmyManager.new()
    var movement_unit := _find_unit(movement_manager.armies, "GER-INF-1")
    assert(not movement_unit.is_empty(), "A German infantry unit must be available for route movement tests.")
    var movement_start: Vector2 = movement_unit.get("position", Vector2.ZERO)
    var movement_manager_route: Array = ai_province_manager.get_movement_route(
        movement_start,
        routed_destination,
        "GER"
    )
    assert(not movement_manager_route.is_empty(), "The movement manager test must receive a connected route.")
    movement_manager.select_unit("GER-INF-1")
    assert(
        movement_manager.issue_move(routed_destination, movement_manager_route),
        "The army manager must accept a connected route."
    )
    movement_manager.tick(0.25)
    var moved_unit := _find_unit(movement_manager.armies, "GER-INF-1")
    var moved_position: Vector2 = moved_unit.get("position", movement_start)
    assert(
        moved_position.distance_to(movement_start) > 0.1
        and moved_position.distance_to(routed_destination) > 1.0,
        "Army movement must consume route waypoints over time instead of teleporting to the destination."
    )

    print("Gameplay smoke tests passed: CShapes 1939 map, combat, casualties, operational-area capture, reciprocal frontlines, connected routing, AI routing and waypoint movement.")
    quit(0)


func _find_unit(armies: Array, unit_id: String) -> Dictionary:
    for unit in armies:
        if str(unit.get("id", "")) == unit_id:
            return unit
    return {}


func _find_country(countries: Array, country_id: String) -> Dictionary:
    for country in countries:
        if str(country.get("id", "")) == country_id:
            return country
    return {}
