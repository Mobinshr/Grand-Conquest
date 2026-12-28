extends SceneTree

var _test_failures: int = 0

const ArmyManager = preload("res://scripts/army_manager.gd")
const CombatManager = preload("res://scripts/combat_manager.gd")
const MainScript = preload("res://scripts/main.gd")
const WorldMap = preload("res://scripts/world_map.gd")
const ProvinceManager = preload("res://scripts/province_manager.gd")
const AIManager = preload("res://scripts/ai_manager.gd")
const EconomyManager = preload("res://scripts/economy_manager.gd")
const LogisticsManager = preload("res://scripts/logistics_manager.gd")
const AirNavalManager = preload("res://scripts/air_naval_manager.gd")
const DiplomacyManager = preload("res://scripts/diplomacy_manager.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const SaveManager = preload("res://scripts/save_manager.gd")
const GameSettings = preload("res://scripts/game_settings.gd")
const MainMenuScript = preload("res://scripts/main_menu.gd")
const AppUpdater = preload("res://scripts/app_updater.gd")


func _initialize() -> void:
    call_deferred("_run_tests")


func _run_tests() -> void:
    _check(MainScript != null, "Game scene script must compile without parse errors.")
    _check(MainMenuScript != null, "Main menu script must compile without parse errors.")
    _check(ResourceLoader.load("res://scenes/main.tscn") is PackedScene, "The project entry scene must load the main menu.")
    _check(ResourceLoader.load("res://scenes/game.tscn") is PackedScene, "The gameplay scene must be available to the menu.")
    _check(
        MainScript.is_player_controlled_country("GER", "GER"),
        "The configured player country must be allowed to command its own units."
    )
    _check(
        not MainScript.is_player_controlled_country("POL", "GER")
        and not MainScript.is_player_controlled_country("", "GER"),
        "A country other than the player country must remain view-only."
    )

    var map_options_test = WorldMap.new()
    map_options_test.set_display_options({
        "show_country_labels": false,
        "show_capital_markers": false,
        "show_frontlines": false,
        "show_unit_markers": false
    })
    _check(
        not map_options_test.show_country_labels
        and not map_options_test.show_capital_markers
        and not map_options_test.show_frontlines
        and not map_options_test.show_unit_markers,
        "Map visibility settings must be applied to the live map renderer."
    )
    map_options_test.free()

    var map_cache_test = WorldMap.new()
    map_cache_test.size = Vector2(1000.0, 500.0)
    map_cache_test.set_countries([{
        "id": "TST",
        "color": "#71869a",
        "polygons": [{
            "outer": [[100, 100], [300, 100], [200, 250]],
            "holes": [[[160, 130], [190, 130], [175, 160]]]
        }]
    }])
    var test_country_shape: Dictionary = map_cache_test._country_shape_lookup.get("TST", {})
    _check(
        not map_cache_test._country_contains(Vector2(175.0, 140.0), test_country_shape),
        "A point inside a polygon hole must not be treated as land."
    )
    _check(
        map_cache_test._country_contains(Vector2(220.0, 120.0), test_country_shape),
        "A point inside the country outer ring and outside holes must remain selectable."
    )
    map_cache_test._ensure_render_geometry_cache()
    _check(
        map_cache_test._geometry_cache_rebuild_count == 1
        and map_cache_test._cached_country_geometry.size() == 3,
        "The static world geometry must be cached once for the three horizontal wrap positions."
    )
    var cached_outer: PackedVector2Array = map_cache_test._cached_country_geometry[1]["shapes"][0]["polygons"][0]["outer"]
    _check(
        cached_outer.size() == 3 and cached_outer[0] == Vector2(100.0, 100.0),
        "The country atlas cache must preserve the original map-space geometry."
    )
    map_cache_test._ensure_render_geometry_cache()
    map_cache_test.set_country_controllers({"TST": "GER"})
    _check(
        map_cache_test._occupied_country_shapes.size() == 1
        and str(map_cache_test._occupied_country_shapes[0].get("id", "")) == "TST",
        "Only countries whose controller changed may enter the dynamic map overlay."
    )
    map_cache_test.zoom_by(1.2)
    map_cache_test._ensure_render_geometry_cache()
    map_cache_test._pan(Vector2(18.0, 12.0))
    map_cache_test._ensure_render_geometry_cache()
    _check(
        map_cache_test._geometry_cache_rebuild_count == 1,
        "Panning and zooming must never rebuild or allocate the static country geometry cache."
    )
    map_cache_test.free()

    var province_spatial_test = WorldMap.new()
    province_spatial_test.set_provinces([{
        "id": "TST-PROV-1",
        "country_id": "TST",
        "polygon_points": PackedVector2Array([
            Vector2(120.0, 120.0),
            Vector2(150.0, 120.0),
            Vector2(140.0, 150.0)
        ]),
        "center": Vector2(136.0, 130.0),
        "name": "Test Province"
    }], {}, [])
    var visible_province_indices := province_spatial_test._get_visible_province_indices(
        Rect2(Vector2(100.0, 100.0), Vector2(50.0, 50.0))
    )
    _check(
        visible_province_indices.size() == 1
        and visible_province_indices[0] == 0,
        "Spatial culling must return only the provinces that share visible map cells."
    )
    _check(
        province_spatial_test._get_visible_province_indices(
            Rect2(Vector2(800.0, 400.0), Vector2(20.0, 20.0))
        ).is_empty(),
        "Province indexing must return no geometry for empty distant map regions."
    )
    province_spatial_test.free()

    var map_camera_test = WorldMap.new()
    map_camera_test.size = Vector2(1000.0, 500.0)
    var zoom_anchor := Vector2(350.0, 180.0)
    var map_point_before_zoom := map_camera_test._screen_to_map(zoom_anchor)
    map_camera_test.zoom_by(2.0, zoom_anchor)
    var map_point_after_zoom := map_camera_test._screen_to_map(zoom_anchor)
    _check(
        is_equal_approx(map_camera_test._zoom, 2.0)
        and map_point_before_zoom.distance_to(map_point_after_zoom) < 0.01,
        "Zooming must preserve the map coordinate beneath the focal point."
    )
    map_camera_test.zoom_by(100.0)
    _check(is_equal_approx(map_camera_test._zoom, 24.0), "Map zoom must reach the 24x upper limit.")
    map_camera_test.zoom_by(0.00001)
    _check(is_equal_approx(map_camera_test._zoom, 0.65), "Map zoom must respect its lower limit.")
    map_camera_test.reset_view()
    map_camera_test._pan(Vector2(300.0, 180.0))
    _check(
        map_camera_test._camera_offset.length() < 0.01,
        "A map that already fits the viewport must not pan beyond its visible bounds."
    )
    map_camera_test.zoom_by(2.0)
    map_camera_test._pan(Vector2(10000.0, 10000.0))
    _check(
        absf(map_camera_test._camera_offset.x) <= 250.01
        and absf(map_camera_test._camera_offset.y) <= 125.01,
        "At 2x zoom, camera panning must stop at the map edges."
    )

    map_camera_test.reset_view()
    _check(
        map_camera_test._handle_zoom_control_tap(map_camera_test._zoom_in_button_rect().get_center())
        and map_camera_test._zoom > 1.0,
        "The on-map plus control must zoom in when tapped."
    )
    _check(
        map_camera_test._handle_zoom_control_tap(map_camera_test._zoom_out_button_rect().get_center())
        and is_equal_approx(map_camera_test._zoom, 1.0),
        "The on-map minus control must zoom out when tapped."
    )
    map_camera_test.zoom_by(2.0)
    _check(
        map_camera_test._handle_zoom_control_tap(map_camera_test._zoom_badge_rect().get_center())
        and is_equal_approx(map_camera_test._zoom, 1.0)
        and map_camera_test._camera_offset.length() < 0.01,
        "Tapping the zoom percentage must reset the map camera."
    )
    map_camera_test.zoom_by(2.0)

    var touch_first := InputEventScreenTouch.new()
    touch_first.index = 0
    touch_first.pressed = true
    touch_first.position = Vector2(350.0, 250.0)
    map_camera_test._handle_screen_touch(touch_first)
    var touch_second := InputEventScreenTouch.new()
    touch_second.index = 1
    touch_second.pressed = true
    touch_second.position = Vector2(550.0, 250.0)
    map_camera_test._handle_screen_touch(touch_second)
    var zoom_before_pinch: float = map_camera_test._zoom
    var pinch_drag := InputEventScreenDrag.new()
    pinch_drag.index = 1
    pinch_drag.position = Vector2(750.0, 250.0)
    pinch_drag.relative = Vector2(200.0, 0.0)
    map_camera_test._handle_screen_drag(pinch_drag)
    _check(
        map_camera_test._zoom > zoom_before_pinch,
        "Moving two fingers apart must zoom the map in."
    )
    var touch_release_first := InputEventScreenTouch.new()
    touch_release_first.index = 0
    touch_release_first.pressed = false
    touch_release_first.position = Vector2(350.0, 250.0)
    map_camera_test._handle_screen_touch(touch_release_first)
    var touch_release_second := InputEventScreenTouch.new()
    touch_release_second.index = 1
    touch_release_second.pressed = false
    touch_release_second.position = Vector2(750.0, 250.0)
    map_camera_test._handle_screen_touch(touch_release_second)
    _check(
        map_camera_test._touch_points.is_empty()
        and not map_camera_test._touch_gesture_active,
        "A completed pinch must release its touch state cleanly."
    )
    map_camera_test.free()

    _check(AppUpdater.is_version_newer("1.0.5", "1.0.4"), "The updater must detect a newer semantic version.")
    _check(AppUpdater.is_version_newer("1.1.0", "1.0.9"), "The updater must compare numeric version segments.")
    _check(not AppUpdater.is_version_newer("1.0.4", "1.0.5"), "The updater must reject older releases.")
    _check(not AppUpdater.is_version_newer("1.0.5", "1.0.5"), "The updater must treat matching versions as current.")
    _check(not AppUpdater.is_version_newer("1.0", "1.0.5"), "The updater must reject incomplete version strings.")
    _check(not AppUpdater.is_version_newer("1.x.5", "1.0.4"), "The updater must reject malformed version strings.")

    _check(
        AppUpdater.extract_release_notes(
            "- پنل به‌روزرسانی ساده‌تر شد.\nApp version: 1.1.1\nVersion code: 24\nPackage: com.mobinshr.grandconquest"
        ) == "- پنل به‌روزرسانی ساده‌تر شد.",
        "The updater must show only changelog text and hide release metadata."
    )

    var updater_runtime_test = AppUpdater.new()
    root.add_child(updater_runtime_test)
    updater_runtime_test._current_version = "1.0.6"
    var release_payload := JSON.stringify({
        "tag_name": "v1.0.7",
        "assets": [{
            "name": "grand-conquest-v1.0.7.apk",
            "browser_download_url": "https://github.com/Mobinshr/Grand-Conquest/releases/download/v1.0.7/grand-conquest-v1.0.7.apk"
        }]
    }).to_utf8_buffer()
    updater_runtime_test._on_release_request_completed(
        HTTPRequest.RESULT_SUCCESS,
        200,
        PackedStringArray(),
        release_payload
    )
    _check(
        updater_runtime_test.has_available_update()
        and updater_runtime_test.get_latest_version() == "1.0.7",
        "The updater must detect the official latest release and its correctly named APK asset."
    )
    _check(
        updater_runtime_test.get_download_state() == "available",
        "The updater must expose a clear available state for the Settings button."
    )
    updater_runtime_test.free()

    var settings_test_path := "user://grand-conquest-menu-settings-test.json"
    var settings_test := GameSettings.new(settings_test_path)
    _check(
        int(settings_test.get_value("default_speed", -1)) == 0
        and bool(settings_test.get_value("auto_save", false))
        and int(settings_test.get_value("auto_save_interval_days", -1)) == 1
        and bool(settings_test.get_value("confirm_new_game", false))
        and bool(settings_test.get_value("confirm_return_to_menu", false))
        and bool(settings_test.get_value("show_country_labels", false))
        and bool(settings_test.get_value("show_capital_markers", false))
        and bool(settings_test.get_value("show_frontlines", false))
        and bool(settings_test.get_value("show_unit_markers", false))
        and bool(settings_test.get_value("battle_notifications", false)),
        "All ten menu settings must provide safe defaults."
    )
    settings_test.set_value("default_speed", 4)
    settings_test.set_value("auto_save", false)
    settings_test.set_value("auto_save_interval_days", 7)
    settings_test.set_value("confirm_new_game", false)
    settings_test.set_value("confirm_return_to_menu", false)
    settings_test.set_value("show_country_labels", false)
    settings_test.set_value("show_capital_markers", false)
    settings_test.set_value("show_frontlines", false)
    settings_test.set_value("show_unit_markers", false)
    settings_test.set_value("battle_notifications", false)
    _check(settings_test.save(), "All ten menu settings must persist to local device storage.")
    var restored_settings := GameSettings.new(settings_test_path)
    _check(
        int(restored_settings.get_value("default_speed", -1)) == 4
        and not bool(restored_settings.get_value("auto_save", true))
        and int(restored_settings.get_value("auto_save_interval_days", -1)) == 7
        and not bool(restored_settings.get_value("confirm_new_game", true))
        and not bool(restored_settings.get_value("confirm_return_to_menu", true))
        and not bool(restored_settings.get_value("show_country_labels", true))
        and not bool(restored_settings.get_value("show_capital_markers", true))
        and not bool(restored_settings.get_value("show_frontlines", true))
        and not bool(restored_settings.get_value("show_unit_markers", true))
        and not bool(restored_settings.get_value("battle_notifications", true)),
        "All ten menu settings must restore their saved values."
    )
    var settings_absolute_path := ProjectSettings.globalize_path(settings_test_path)
    _check(DirAccess.remove_absolute(settings_absolute_path) == OK, "The menu settings test must clean up its temporary file.")

    var country_file := FileAccess.open("res://data/countries.json", FileAccess.READ)
    _check(country_file != null, "Country seed data file must exist.")
    var country_data = JSON.parse_string(country_file.get_as_text())
    _check(country_data is Dictionary, "Country seed data must be valid JSON.")

    var atlas_resource: Texture2D = ResourceLoader.load("res://data/world_1939_map.png") as Texture2D
    _check(
        atlas_resource != null
        and atlas_resource.get_width() == 4096
        and atlas_resource.get_height() == 2048,
        "The generated 4K historical country atlas must be imported before gameplay starts."
    )

    var historical_file := FileAccess.open("res://data/world_1939.json", FileAccess.READ)
    _check(historical_file != null, "The dated historical world map must be generated before tests.")
    var historical_data = JSON.parse_string(historical_file.get_as_text())
    _check(historical_data is Dictionary, "Historical map output must be valid JSON.")
    _check(str(historical_data.get("scenario_date", "")) == "1939-09-01", "The map must match the scenario start date.")
    var historical_countries: Array = historical_data.get("countries", [])
    _check(historical_countries.size() >= 40, "The historical map must contain global country data.")

    var historical_germany := _find_country(historical_countries, "GER")
    var historical_poland := _find_country(historical_countries, "POL")
    _check(not historical_germany.is_empty(), "Germany must exist in the 1939 map.")
    _check(not historical_poland.is_empty(), "Poland must exist in the 1939 map.")
    _check(historical_germany.get("polygons", []).size() > 0, "Germany must have historical boundary geometry.")
    _check(historical_poland.get("polygons", []).size() > 0, "Poland must have historical boundary geometry.")
    _check(historical_germany.get("capital_position", []).size() == 2, "Berlin must have a projected map position.")
    _check(historical_poland.get("capital_position", []).size() == 2, "Warsaw must have a projected map position.")

    var army_manager = ArmyManager.new()
    var armies: Array = army_manager.armies
    var german_armor := _find_unit(armies, "GER-ARM-1")
    var polish_defender := _find_unit(armies, "POL-INF-1")
    var polish_reserve := _find_unit(armies, "POL-INF-2")
    _check(not german_armor.is_empty(), "German armor test unit must exist.")
    _check(not polish_defender.is_empty(), "Polish defender test unit must exist.")
    _check(not polish_reserve.is_empty(), "Polish reserve test unit must exist.")

    german_armor["position"] = Vector2(545.0, 105.36)
    polish_defender["position"] = Vector2(555.0, 105.36)

    var combat_manager = CombatManager.new(historical_countries, armies)
    var province_file := FileAccess.open("res://data/provinces.json", FileAccess.READ)
    _check(province_file != null, "Province data file must exist.")
    var province_data = JSON.parse_string(province_file.get_as_text())
    _check(province_data is Dictionary, "Province data must be valid JSON.")
    var province_manager = ProvinceManager.new(
        historical_countries,
        armies,
        Callable(combat_manager, "is_at_war")
    )
    _check(province_manager.provinces.size() >= 7, "The central European theatre must contain at least seven operational areas.")
    print("Checkpoint: validate operational-area graph")
    _check(
        province_manager.get_network_validation_errors().is_empty(),
        "Every operational-area link must reference an existing area and be reciprocal."
    )
    var routed_destination := Vector2(559.0, 105.36)
    var movement_route: Array = province_manager.get_movement_route(
        Vector2(522.0, 106.6),
        routed_destination,
        "GER"
    )
    _check(
        movement_route.size() >= 2,
        "A connected land route must be found from western Germany to the Warsaw area."
    )
    var final_route_point: Vector2 = movement_route[movement_route.size() - 1]
    _check(
        final_route_point.distance_to(routed_destination) < 0.01,
        "A movement route must terminate at the requested destination."
    )
    _check(
        province_manager.get_movement_route(
            Vector2(522.0, 106.6),
            Vector2(100.0, 100.0),
            "GER"
        ).is_empty(),
        "A land army must not receive a route to a point outside the operational-area network."
    )
    print("Checkpoint: route graph and endpoint checks passed")
    _check(province_manager.get_frontlines().size() >= 2, "Germany and Poland must have a visible frontline.")
    _check(combat_manager.is_at_war("GER", "POL"), "Germany and Poland must be at war on 1 September 1939.")

    combat_manager.check_for_battles()
    _check(bool(german_armor.get("in_battle", false)), "Nearby enemy units must enter battle.")
    _check(bool(polish_defender.get("in_battle", false)), "Both units must be locked in battle.")

    var days := 0
    while not bool(polish_defender.get("destroyed", false)) and days < 30:
        combat_manager.advance_day(1, 9, 1939)
        days += 1

    _check(bool(polish_defender.get("destroyed", false)), "The weaker Polish defender should be defeated after repeated combat rounds.")
    _check(not bool(german_armor.get("destroyed", false)), "The stronger German armor should survive this test battle.")

    polish_reserve["destroyed"] = true
    polish_reserve["strength"] = 0
    german_armor["position"] = Vector2(558.37, 104.92)
    combat_manager.check_conquests()
    _check(combat_manager.get_country_controller("POL") == "GER", "Reaching Warsaw after all Polish defenders are gone must capture Poland.")

    # Test operational-area capture independently from full-country conquest.
    german_armor["destroyed"] = false
    german_armor["strength"] = 14500
    german_armor["position"] = Vector2(545.0, 105.36)
    polish_defender["destroyed"] = false
    polish_defender["strength"] = 11000
    polish_defender["position"] = Vector2(559.0, 105.36)
    polish_reserve["destroyed"] = false
    polish_reserve["strength"] = 9000
    polish_reserve["position"] = Vector2(550.5, 119.63)

    var province_combat = CombatManager.new(historical_countries, armies)
    var province_manager_test = ProvinceManager.new(
        historical_countries,
        armies,
        Callable(province_combat, "is_at_war")
    )
    province_manager_test.check_captures()
    _check(
        province_manager_test.get_controller("POL-WEST") == "POL",
        "A unit already inside a foreign area at scenario start must not capture it automatically."
    )

    german_armor["position"] = Vector2(522.0, 106.6)
    province_manager_test.check_captures()
    german_armor["position"] = Vector2(545.0, 105.36)
    province_manager_test.check_captures()
    _check(
        province_manager_test.get_controller("POL-WEST") == "GER",
        "An undefended border operational area should be captured after a unit enters it."
    )

    polish_defender["destroyed"] = true
    polish_defender["strength"] = 0
    polish_reserve["destroyed"] = true
    polish_reserve["strength"] = 0
    german_armor["position"] = Vector2(559.0, 106.6)
    province_manager_test.check_captures()
    _check(province_manager_test.is_capital_captured("POL"), "Entering the Warsaw operational area after all defenders are gone should capture the capital area.")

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
    ai_test_armies[0]["position"] = Vector2(522.0, 106.6)
    ai_test_armies[1]["position"] = Vector2(559.0, 105.36)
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
    _check(ai_manager.get_player_country_id() == "GER", "Germany must remain the configured player country.")
    _check(ai_manager.is_country_ai_controlled("POL"), "Poland must be controlled by the initial AI.")
    ai_manager.advance_day(2, 9, 1939)
    _check(
        not bool(ai_test_armies[1].get("moving", false)),
        "The AI must respect its configured two-day thinking interval."
    )
    ai_manager.advance_day(3, 9, 1939)
    _check(
        bool(ai_test_armies[1].get("moving", false)),
        "The Polish AI must issue a movement order toward an enemy at war."
    )
    _check(
        not bool(ai_test_armies[0].get("moving", false)),
        "The AI must not issue orders to the player-controlled German army."
    )
    var ai_target: Vector2 = ai_test_armies[1].get("target", Vector2.ZERO)
    _check(
        ai_target == Vector2(522.0, 106.6),
        "The AI must target the nearest eligible enemy unit."
    )
    _check(
        not ai_test_armies[1].get("route", []).is_empty(),
        "AI movement must use the same connected operational-area route system as player orders."
    )

    print("Checkpoint: country AI route checks passed")
    var movement_manager = ArmyManager.new()
    var movement_unit := _find_unit(movement_manager.armies, "GER-INF-1")
    _check(not movement_unit.is_empty(), "A German infantry unit must be available for route movement tests.")
    var movement_start: Vector2 = movement_unit.get("position", Vector2.ZERO)
    var movement_manager_route: Array = ai_province_manager.get_movement_route(
        movement_start,
        routed_destination,
        "GER"
    )
    _check(not movement_manager_route.is_empty(), "The movement manager test must receive a connected route.")
    var polish_command_unit := _find_unit(movement_manager.armies, "POL-INF-1")
    _check(not polish_command_unit.is_empty(), "A Polish AI unit must be available for command-ownership tests.")
    var polish_command_start: Vector2 = polish_command_unit.get("position", Vector2.ZERO)
    movement_manager.select_unit("POL-INF-1")
    _check(
        not movement_manager.issue_move(polish_command_start + Vector2(8.0, 0.0)),
        "The player must not be able to issue movement orders to a Polish AI unit."
    )
    _check(
        not bool(polish_command_unit.get("moving", false)),
        "A rejected enemy movement order must not alter the AI unit state."
    )
    movement_manager.select_unit("GER-INF-1")
    _check(
        movement_manager.issue_move(routed_destination, movement_manager_route),
        "The army manager must accept a connected route."
    )
    movement_manager.tick(0.25)
    var moved_unit := _find_unit(movement_manager.armies, "GER-INF-1")
    var moved_position: Vector2 = moved_unit.get("position", movement_start)
    _check(
        moved_position.distance_to(movement_start) > 0.1
        and moved_position.distance_to(routed_destination) > 1.0,
        "Army movement must consume route waypoints over time instead of teleporting to the destination."
    )

    print("Checkpoint: movement waypoint tests passed")

    var economy_test = EconomyManager.new(historical_countries)
    var economy_before: Dictionary = economy_test.get_country_economy("GER")
    var stock_before: Dictionary = economy_before.get("stockpiles", {})
    _check(
        int(stock_before.get("supplies", 0)) == 1200
        and int(stock_before.get("fuel", 0)) == 900,
        "Germany must load its configured initial supply and fuel stockpiles."
    )
    economy_test.advance_day(2, 9, 1939)
    var economy_after: Dictionary = economy_test.get_country_economy("GER")
    var produced_stock: Dictionary = economy_after.get("stockpiles", {})
    _check(
        int(produced_stock.get("supplies", 0)) == 1230,
        "Daily supply production must increase stockpiles without exceeding storage."
    )
    _check(
        int(produced_stock.get("manpower", 0)) == 52016,
        "Daily manpower production must increase the national reserve."
    )
    _check(
        is_equal_approx(economy_test.consume_resources("GER", 10.0, 5.0), 1.0),
        "A country with sufficient reserves must fulfil its complete resource demand."
    )
    var shortage_fulfilment := economy_test.consume_resources("GER", 20000.0, 20000.0)
    _check(
        shortage_fulfilment > 0.0 and shortage_fulfilment < 1.0,
        "Insufficient resources must return a partial fulfilment ratio."
    )
    var after_shortage: Dictionary = economy_test.get_country_economy("GER").get("stockpiles", {})
    _check(
        float(after_shortage.get("supplies", -1.0)) >= 0.0
        and float(after_shortage.get("fuel", -1.0)) >= 0.0,
        "Resource consumption must never create negative stockpiles."
    )

    _check(
        province_manager.is_supply_connected("GER", "GER-SOUTH"),
        "German southern area must be connected to Berlin through German-controlled areas."
    )
    _check(
        province_manager.is_supply_connected("POL", "POL-SOUTH"),
        "Polish southern area must be connected to Warsaw through Polish-controlled areas."
    )
    _check(
        not province_manager.is_supply_connected("GER", "POL-WEST"),
        "Germany must not draw supply through an enemy-controlled Polish area."
    )

    var logistics_armies: Array = [
        {
            "id": "GER-SUPPLIED",
            "country_id": "GER",
            "strength": 10000,
            "initial_strength": 10000,
            "position": Vector2(532.0, 114.27),
            "supplies_per_day": 2.0,
            "fuel_per_day": 1.0,
            "supply_level": 1.0
        },
        {
            "id": "GER-ISOLATED",
            "country_id": "GER",
            "strength": 10000,
            "initial_strength": 10000,
            "position": Vector2(545.0, 105.36),
            "supplies_per_day": 2.0,
            "fuel_per_day": 1.0,
            "supply_level": 1.0
        }
    ]
    var logistics_economy = EconomyManager.new(historical_countries)
    var logistics_provinces = ProvinceManager.new(
        historical_countries,
        logistics_armies,
        Callable(province_combat, "is_at_war")
    )
    var logistics = LogisticsManager.new(
        logistics_armies,
        logistics_economy,
        logistics_provinces
    )
    logistics.advance_day(2, 9, 1939)
    _check(
        bool(logistics_armies[0].get("supply_connected", false))
        and is_equal_approx(float(logistics_armies[0].get("supply_level", 0.0)), 1.0),
        "An army connected to its capital must receive full daily supply when reserves are sufficient."
    )
    _check(
        not bool(logistics_armies[1].get("supply_connected", true))
        and is_equal_approx(float(logistics_armies[1].get("supply_level", 1.0)), 0.92),
        "An isolated army must lose supply gradually instead of drawing through enemy territory."
    )
    var logistics_stock: Dictionary = logistics_economy.get_country_economy("GER").get("stockpiles", {})
    _check(
        is_equal_approx(float(logistics_stock.get("supplies", 0.0)), 1198.0)
        and is_equal_approx(float(logistics_stock.get("fuel", 0.0)), 899.0),
        "Only connected armies must consume national supply and fuel reserves."
    )

    var full_supply_move_manager = ArmyManager.new()
    var low_supply_move_manager = ArmyManager.new()
    var full_supply_move_unit := _find_unit(full_supply_move_manager.armies, "GER-INF-1")
    var low_supply_move_unit := _find_unit(low_supply_move_manager.armies, "GER-INF-1")
    full_supply_move_unit["supply_level"] = 1.0
    low_supply_move_unit["supply_level"] = 0.0
    var route_for_speed: Array = province_manager.get_movement_route(
        movement_start,
        routed_destination,
        "GER"
    )
    _check(not route_for_speed.is_empty(), "A connected route must exist for movement-supply comparison.")
    full_supply_move_manager.select_unit("GER-INF-1")
    low_supply_move_manager.select_unit("GER-INF-1")
    _check(
        full_supply_move_manager.issue_move(routed_destination, route_for_speed)
        and low_supply_move_manager.issue_move(routed_destination, route_for_speed),
        "Both supply test units must accept the same route."
    )
    full_supply_move_manager.tick(0.5)
    low_supply_move_manager.tick(0.5)
    var full_supply_position: Vector2 = _find_unit(
        full_supply_move_manager.armies,
        "GER-INF-1"
    ).get("position", movement_start)
    var low_supply_position: Vector2 = _find_unit(
        low_supply_move_manager.armies,
        "GER-INF-1"
    ).get("position", movement_start)
    _check(
        full_supply_position.distance_to(movement_start)
        > low_supply_position.distance_to(movement_start) + 1.0,
        "A fully supplied army must move faster than an otherwise identical unsupplied army."
    )

    print("Checkpoint: logistics movement-speed checks passed")

    var supplied_battle_armies: Array = [
        {
            "id": "GER-FULL",
            "country_id": "GER",
            "type": "armor",
            "strength": 10000,
            "position": Vector2(522.0, 106.6),
            "supply_level": 1.0,
            "moving": false
        },
        {
            "id": "POL-FULL",
            "country_id": "POL",
            "type": "infantry",
            "strength": 10000,
            "position": Vector2(530.0, 106.6),
            "supply_level": 1.0,
            "moving": false
        }
    ]
    var undersupplied_battle_armies: Array = [
        {
            "id": "GER-LOW",
            "country_id": "GER",
            "type": "armor",
            "strength": 10000,
            "position": Vector2(522.0, 106.6),
            "supply_level": 0.0,
            "moving": false
        },
        {
            "id": "POL-LOW",
            "country_id": "POL",
            "type": "infantry",
            "strength": 10000,
            "position": Vector2(530.0, 106.6),
            "supply_level": 1.0,
            "moving": false
        }
    ]
    var full_supply_combat = CombatManager.new(historical_countries, supplied_battle_armies)
    var low_supply_combat = CombatManager.new(historical_countries, undersupplied_battle_armies)
    full_supply_combat.check_for_battles()
    low_supply_combat.check_for_battles()
    full_supply_combat.advance_day(2, 9, 1939)
    low_supply_combat.advance_day(2, 9, 1939)
    _check(
        int(supplied_battle_armies[1].get("strength", 0))
        < int(undersupplied_battle_armies[1].get("strength", 0)),
        "An adequately supplied attacker must inflict more damage than an isolated attacker."
    )

    print("Checkpoint: capital supply and logistics checks passed")

    var air_naval_test = AirNavalManager.new(Callable(combat_manager, "is_at_war"))
    _check(
        air_naval_test.air_wings.size() >= 4 and air_naval_test.fleets.size() >= 4,
        "The scenario must load sample air wings and naval fleets."
    )

    var german_air := _find_unit(air_naval_test.air_wings, "GER-AIR-1")
    var polish_air := _find_unit(air_naval_test.air_wings, "POL-AIR-1")
    _check(not german_air.is_empty() and not polish_air.is_empty(), "German and Polish air wings must be available.")
    var polish_air_start: Vector2 = polish_air.get("position", Vector2.ZERO)
    _check(
        air_naval_test.select_force("air", "POL-AIR-1")
        and not air_naval_test.issue_order(polish_air_start + Vector2(30.0, 0.0)),
        "The player must not be able to assign patrol orders to a Polish AI air wing."
    )
    _check(
        not bool(polish_air.get("moving", false)),
        "A rejected air order must not alter the AI wing state."
    )
    var air_start: Vector2 = german_air.get("position", Vector2.ZERO)
    var air_target := air_start + Vector2(30.0, 0.0)
    _check(
        air_naval_test.select_force("air", "GER-AIR-1")
        and air_naval_test.issue_order(air_target),
        "The player must be able to assign an air patrol destination."
    )
    air_naval_test.tick(0.25)
    var air_position: Vector2 = german_air.get("position", air_start)
    _check(
        air_position.distance_to(air_start) > 0.1
        and air_position.distance_to(air_target) > 1.0,
        "An air wing must move toward its patrol point over time."
    )
    var polish_air_strength := int(polish_air.get("strength", 0))
    air_naval_test.advance_day(2, 9, 1939)
    _check(
        int(polish_air.get("strength", 0)) == polish_air_strength,
        "A reserve air wing must not engage until it receives an active mission."
    )

    var german_fleet := _find_unit(air_naval_test.fleets, "GER-NAVAL-1")
    var polish_fleet := _find_unit(air_naval_test.fleets, "POL-NAVAL-1")
    _check(not german_fleet.is_empty() and not polish_fleet.is_empty(), "German and Polish fleets must be available.")
    var polish_fleet_start: Vector2 = polish_fleet.get("position", Vector2.ZERO)
    _check(
        air_naval_test.select_force("naval", "POL-NAVAL-1")
        and not air_naval_test.issue_order(polish_fleet_start + Vector2(26.0, 0.0)),
        "The player must not be able to assign patrol orders to a Polish AI fleet."
    )
    _check(
        not bool(polish_fleet.get("moving", false)),
        "A rejected naval order must not alter the AI fleet state."
    )
    var fleet_start: Vector2 = german_fleet.get("position", Vector2.ZERO)
    var fleet_target := fleet_start + Vector2(26.0, 0.0)
    _check(
        air_naval_test.select_force("naval", "GER-NAVAL-1")
        and air_naval_test.issue_order(fleet_target),
        "The player must be able to assign a naval patrol destination."
    )
    air_naval_test.tick(0.5)
    var fleet_position: Vector2 = german_fleet.get("position", fleet_start)
    _check(
        fleet_position.distance_to(fleet_start) > 0.1
        and fleet_position.distance_to(fleet_target) > 1.0,
        "A fleet must move toward its sea patrol point over time."
    )

    german_air["position"] = Vector2(532.0, 88.26)
    polish_air["position"] = Vector2(556.0, 88.26)
    german_air["mission"] = "patrol"
    polish_air["mission"] = "patrol"
    german_air["moving"] = false
    polish_air["moving"] = false
    var german_air_strength := int(german_air.get("strength", 0))
    polish_air_strength = int(polish_air.get("strength", 0))
    air_naval_test.advance_day(3, 9, 1939)
    _check(
        int(german_air.get("strength", 0)) < german_air_strength
        and int(polish_air.get("strength", 0)) < polish_air_strength,
        "Active hostile air patrols in range must exchange combat damage."
    )

    german_fleet["position"] = Vector2(520.0, 71.05)
    polish_fleet["position"] = Vector2(550.0, 71.05)
    german_fleet["mission"] = "patrol"
    polish_fleet["mission"] = "patrol"
    german_fleet["moving"] = false
    polish_fleet["moving"] = false
    var german_fleet_strength := int(german_fleet.get("strength", 0))
    var polish_fleet_strength := int(polish_fleet.get("strength", 0))
    air_naval_test.advance_day(4, 9, 1939)
    _check(
        int(german_fleet.get("strength", 0)) < german_fleet_strength
        and int(polish_fleet.get("strength", 0)) < polish_fleet_strength,
        "Active hostile fleets within naval engagement range must exchange combat damage."
    )
    print("Checkpoint: air and naval movement, reserve posture and domain combat checks passed")

    var diplomacy_armies: Array = [
        {
            "id": "GER-DIPLOMACY-TEST",
            "country_id": "GER",
            "name": "German test unit",
            "type": "infantry",
            "strength": 10000,
            "position": Vector2(500.0, 47.96),
            "moving": false,
            "destroyed": false,
            "in_battle": false
        },
        {
            "id": "POL-DIPLOMACY-TEST",
            "country_id": "POL",
            "name": "Polish test unit",
            "type": "infantry",
            "strength": 10000,
            "position": Vector2(510.0, 47.96),
            "moving": false,
            "destroyed": false,
            "in_battle": false
        }
    ]
    var diplomacy_combat = CombatManager.new(historical_countries, diplomacy_armies)
    var diplomacy_manager = DiplomacyManager.new(
        historical_countries,
        Callable(diplomacy_combat, "is_at_war"),
        Callable(diplomacy_combat, "set_country_war_state")
    )
    var diplomacy_provinces = ProvinceManager.new(
        historical_countries,
        diplomacy_armies,
        Callable(diplomacy_combat, "is_at_war")
    )
    _check(
        diplomacy_manager.player_country_id == "GER"
        and diplomacy_manager.get_relation("GER", "POL") == -80,
        "Diplomacy must load the player country and configured bilateral relations."
    )
    _check(
        diplomacy_manager.is_at_war("GER", "POL"),
        "The starting Germany-Poland war must be reflected in the diplomacy panel."
    )
    _check(
        diplomacy_provinces.get_frontlines().size() >= 2,
        "The starting war must produce operational frontlines."
    )
    _check(
        not diplomacy_manager.improve_relations("GER", "POL"),
        "Relations cannot be improved while the two countries are at war."
    )

    diplomacy_combat.check_for_battles()
    _check(
        bool(diplomacy_armies[0].get("in_battle", false))
        and bool(diplomacy_armies[1].get("in_battle", false)),
        "The two test armies must be locked in combat before the peace test."
    )
    var active_battle_snapshot: Dictionary = diplomacy_combat.get_save_state()
    var battle_restore_armies: Array = diplomacy_armies.duplicate(true)
    var battle_restore_combat = CombatManager.new(
        historical_countries,
        battle_restore_armies
    )
    _check(
        battle_restore_combat.load_save_state(active_battle_snapshot)
        and bool(battle_restore_armies[0].get("in_battle", false))
        and bool(battle_restore_armies[1].get("in_battle", false)),
        "A save containing an active battle must restore both combat locks."
    )
    _check(
        diplomacy_manager.offer_peace("GER", "POL"),
        "A country at war must be able to accept an immediate peace offer in this prototype."
    )
    _check(
        not diplomacy_combat.is_at_war("GER", "POL")
        and not bool(diplomacy_armies[0].get("in_battle", true))
        and not bool(diplomacy_armies[1].get("in_battle", true)),
        "Peace must update the combat engine and release both armies from their battle lock."
    )
    _check(
        diplomacy_provinces.get_frontlines().is_empty(),
        "Ending a war must also remove the corresponding frontline from the province graph."
    )
    _check(
        diplomacy_manager.get_relation("GER", "POL") == -65
        and diplomacy_manager.get_truce_days("GER", "POL") == 30,
        "Peace must improve relations and establish the configured 30-day truce."
    )
    _check(
        not diplomacy_manager.declare_war("GER", "POL"),
        "A new war must be blocked while the truce is active."
    )
    _check(
        diplomacy_manager.improve_relations("GER", "POL")
        and diplomacy_manager.get_relation("POL", "GER") == -55,
        "Bilateral relations must improve symmetrically during peace."
    )
    for day_index in range(30):
        diplomacy_manager.advance_day(day_index + 1, 10, 1939)
    _check(
        diplomacy_manager.get_truce_days("GER", "POL") == 0,
        "The truce must expire after the configured number of game days."
    )
    _check(
        diplomacy_manager.get_status_summary("GER", "POL").begins_with("صلح"),
        "The diplomatic status must return to peace when the truce timer expires."
    )
    _check(
        diplomacy_manager.declare_war("GER", "POL")
        and diplomacy_combat.is_at_war("GER", "POL"),
        "A new war must be able to begin after the truce expires."
    )
    _check(
        diplomacy_provinces.get_frontlines().size() >= 2,
        "A new declaration of war must restore the operational frontlines."
    )
    _check(
        not diplomacy_manager.declare_war("GER", "GER")
        and not diplomacy_manager.improve_relations("GER", "UNKNOWN"),
        "Diplomatic actions must reject self-targets and unknown countries."
    )
    _check(
        diplomacy_manager.offer_peace("GER", "POL"),
        "The diplomacy snapshot must include a live truce for persistence tests."
    )

    var save_clock = GameClock.new()
    _check(
        save_clock.load_save_state({
            "day": 12,
            "month": 10,
            "year": 1939,
            "speed": 4
        }),
        "A valid scenario clock state must be restorable."
    )
    var save_payload: Dictionary = {
        "clock": save_clock.get_save_state(),
        "armies": movement_manager.get_save_state(),
        "combat": diplomacy_combat.get_save_state(),
        "provinces": province_manager_test.get_save_state(),
        "economy": economy_test.get_save_state(),
        "ai": ai_manager.get_save_state(),
        "air_naval": air_naval_test.get_save_state(),
        "diplomacy": diplomacy_manager.get_save_state(),
        "selected_country_id": "GER"
    }
    var save_manager = SaveManager.new("user://grand-conquest-save-test.json")
    _check(save_manager.save_game(save_payload), "The save manager must write a versioned local JSON file.")
    _check(save_manager.has_save(), "A successful save must be discoverable.")
    var load_result: Dictionary = save_manager.load_game()
    _check(bool(load_result.get("ok", false)), "The saved game must load and pass format validation.")
    var restored_state: Dictionary = load_result.get("state", {})
    _check(
        restored_state.get("selected_country_id", "") == "GER"
        and restored_state.get("clock", {}).get("day", 0) == 12,
        "The save file must preserve the selected country and scenario date."
    )

    var restored_clock = GameClock.new()
    _check(
        restored_clock.load_save_state(restored_state.get("clock", {}))
        and restored_clock.day == 12
        and restored_clock.month == 10
        and restored_clock.year == 1939
        and restored_clock.speed == 4,
        "A fresh clock manager must restore date and game speed."
    )

    var restored_armies = ArmyManager.new()
    _check(
        restored_armies.load_save_state(restored_state.get("armies", {})),
        "A fresh army manager must restore saved units."
    )
    var restored_selected_unit := restored_armies.get_selected_unit()
    _check(
        not restored_selected_unit.is_empty()
        and restored_armies.selected_id == "GER-INF-1"
        and bool(restored_selected_unit.get("moving", false)),
        "The save must retain selected unit and its active route movement."
    )

    var restored_combat = CombatManager.new(historical_countries, restored_armies.armies)
    _check(
        restored_combat.load_save_state(restored_state.get("combat", {}))
        and not restored_combat.is_at_war("GER", "POL"),
        "A fresh combat manager must restore the saved peace state."
    )
    var restored_provinces = ProvinceManager.new(
        historical_countries,
        restored_armies.armies,
        Callable(restored_combat, "is_at_war")
    )
    _check(
        restored_provinces.load_save_state(restored_state.get("provinces", {}))
        and restored_provinces.get_controller("POL-WEST") == "GER",
        "A fresh province manager must restore operational-area controllers."
    )

    var restored_economy = EconomyManager.new(historical_countries)
    _check(
        restored_economy.load_save_state(restored_state.get("economy", {})),
        "A fresh economy manager must restore country stockpiles."
    )
    var restored_german_stock: Dictionary = restored_economy.get_country_economy("GER").get("stockpiles", {})
    var saved_german_stock: Dictionary = economy_test.get_country_economy("GER").get("stockpiles", {})
    _check(
        is_equal_approx(
            float(restored_german_stock.get("supplies", -1.0)),
            float(saved_german_stock.get("supplies", -2.0))
        ),
        "Saved national supplies must match after restoration."
    )

    var restored_ai = AIManager.new(
        restored_armies.armies,
        Callable(restored_combat, "is_at_war"),
        Callable(restored_provinces, "get_movement_route")
    )
    _check(
        restored_ai.load_save_state(restored_state.get("ai", {})),
        "A fresh AI manager must restore its decision cadence."
    )

    var restored_diplomacy = DiplomacyManager.new(
        historical_countries,
        Callable(restored_combat, "is_at_war"),
        Callable(restored_combat, "set_country_war_state")
    )
    _check(
        restored_diplomacy.load_save_state(restored_state.get("diplomacy", {}))
        and restored_diplomacy.get_truce_days("GER", "POL") == 30,
        "A fresh diplomacy manager must restore bilateral relations and active truces."
    )

    var restored_air_naval = AirNavalManager.new(Callable(restored_combat, "is_at_war"))
    _check(
        restored_air_naval.load_save_state(restored_state.get("air_naval", {})),
        "A fresh air/naval manager must restore patrols and fleet state."
    )
    var restored_german_air := _find_unit(restored_air_naval.air_wings, "GER-AIR-1")
    _check(
        str(restored_german_air.get("mission", "")) == "patrol",
        "An active air patrol mission must survive save and restore."
    )
    _check(
        save_manager.delete_save() and not save_manager.has_save(),
        "The persistence test must clean up its temporary save file."
    )
    var corrupt_save_manager = SaveManager.new("user://grand-conquest-corrupt-save-test.json")
    var corrupt_file := FileAccess.open(
        "user://grand-conquest-corrupt-save-test.json",
        FileAccess.WRITE
    )
    _check(corrupt_file != null, "The corrupt-save test file must be writable.")
    corrupt_file.store_string("{ this is not valid JSON")
    corrupt_file.close()
    _check(
        str(corrupt_save_manager.load_game().get("error", "")) == "save_invalid_json",
        "Corrupt save files must be rejected with an explicit validation error."
    )
    _check(corrupt_save_manager.delete_save(), "The corrupt test file must be removable.")

    var incompatible_save_manager = SaveManager.new("user://grand-conquest-incompatible-save-test.json")
    var incompatible_file := FileAccess.open(
        "user://grand-conquest-incompatible-save-test.json",
        FileAccess.WRITE
    )
    _check(incompatible_file != null, "The incompatible-save test file must be writable.")
    incompatible_file.store_string(JSON.stringify({
        "game_id": "grand-conquest",
        "format_version": 99,
        "state": save_payload
    }))
    incompatible_file.close()
    _check(
        str(incompatible_save_manager.load_game().get("error", "")) == "save_version_unsupported",
        "Unknown save format versions must be rejected instead of partially loaded."
    )
    _check(incompatible_save_manager.delete_save(), "The incompatible test file must be removable.")
    print("Checkpoint: versioned save file, clock, armies, combat, provinces, economy, AI, diplomacy and air/naval state restored successfully")

    if _test_failures > 0:
        push_error("Gameplay smoke tests failed: %d assertion(s)." % _test_failures)
        quit(1)
        return
    print("Gameplay smoke tests passed: historical map, polygon holes, land combat and movement, AI, economy, logistics, air/naval operations, diplomacy and full save/load round trip.")
    quit(0)


func _check(condition: bool, message: String = "") -> void:
    if condition:
        return
    _test_failures += 1
    push_error("ASSERTION FAILED: %s" % message)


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
