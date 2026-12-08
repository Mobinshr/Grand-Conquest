extends SceneTree

const WorldMap = preload("res://scripts/world_map.gd")


func _initialize() -> void:
    call_deferred("_run_tests")


func _expect(condition: bool, message: String) -> bool:
    if condition:
        return true
    push_error(message)
    quit(1)
    return false


func _run_tests() -> void:
    var atlas: Texture2D = ResourceLoader.load("res://data/world_1939_map.png") as Texture2D
    if not _expect(
        atlas != null and atlas.get_width() == 4096 and atlas.get_height() == 2048,
        "The generated 4K country atlas must be available to the game."
    ):
        return

    var map_options_test = WorldMap.new()
    map_options_test.set_display_options({
        "show_country_labels": false,
        "show_capital_markers": false,
        "show_frontlines": false,
        "show_unit_markers": false
    })
    if not _expect(
        not map_options_test.show_country_labels
        and not map_options_test.show_capital_markers
        and not map_options_test.show_frontlines
        and not map_options_test.show_unit_markers,
        "Map visibility settings must be applied to the live map renderer."
    ):
        return
    map_options_test.free()

    var map_cache_test = WorldMap.new()
    map_cache_test.size = Vector2(1000.0, 500.0)
    map_cache_test.set_countries([{
        "id": "TST",
        "color": "#71869a",
        "polygons": [{
            "outer": [[100, 100], [300, 100], [200, 250]],
            "holes": []
        }]
    }])
    map_cache_test._ensure_render_geometry_cache()
    if not _expect(
        map_cache_test._geometry_cache_rebuild_count == 1
        and map_cache_test._cached_country_geometry.size() == 3,
        "The static world geometry must be cached once for the three horizontal wrap positions."
    ):
        return
    var cached_outer: PackedVector2Array = map_cache_test._cached_country_geometry[1]["shapes"][0]["polygons"][0]["outer"]
    if not _expect(
        cached_outer.size() == 3 and cached_outer[0] == Vector2(100.0, 100.0),
        "The country atlas cache must preserve the original map-space geometry."
    ):
        return
    map_cache_test._ensure_render_geometry_cache()
    map_cache_test.set_country_controllers({"TST": "GER"})
    if not _expect(
        map_cache_test._occupied_country_shapes.size() == 1
        and str(map_cache_test._occupied_country_shapes[0].get("id", "")) == "TST",
        "Only countries whose controller changed may enter the dynamic border layer."
    ):
        return
    map_cache_test.zoom_by(1.2)
    map_cache_test._ensure_render_geometry_cache()
    map_cache_test._pan(Vector2(18.0, 12.0))
    map_cache_test._ensure_render_geometry_cache()
    if not _expect(
        map_cache_test._geometry_cache_rebuild_count == 1,
        "Panning and zooming must never rebuild the static country geometry cache."
    ):
        return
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
    if not _expect(
        visible_province_indices.size() == 1 and visible_province_indices[0] == 0,
        "Spatial culling must return only the provinces that share visible map cells."
    ):
        return
    if not _expect(
        province_spatial_test._get_visible_province_indices(
            Rect2(Vector2(800.0, 400.0), Vector2(20.0, 20.0))
        ).is_empty(),
        "Province indexing must return no geometry for empty distant map regions."
    ):
        return
    province_spatial_test.free()

    var map_camera_test = WorldMap.new()
    map_camera_test.size = Vector2(1000.0, 500.0)
    var zoom_anchor := Vector2(350.0, 180.0)
    var map_point_before_zoom := map_camera_test._screen_to_map(zoom_anchor)
    map_camera_test.zoom_by(2.0, zoom_anchor)
    var map_point_after_zoom := map_camera_test._screen_to_map(zoom_anchor)
    if not _expect(
        is_equal_approx(map_camera_test._zoom, 2.0)
        and map_point_before_zoom.distance_to(map_point_after_zoom) < 0.01,
        "Zooming must preserve the map coordinate beneath the focal point."
    ):
        return
    map_camera_test.zoom_by(100.0)
    if not _expect(
        is_equal_approx(map_camera_test._zoom, 24.0),
        "Map zoom must reach the 24x upper limit."
    ):
        return
    map_camera_test.zoom_by(0.00001)
    if not _expect(
        is_equal_approx(map_camera_test._zoom, 0.65),
        "Map zoom must respect its lower limit."
    ):
        return
    map_camera_test.reset_view()
    map_camera_test._pan(Vector2(300.0, 180.0))
    if not _expect(
        map_camera_test._camera_offset.length() < 0.01,
        "A map that already fits the viewport must not pan beyond its visible bounds."
    ):
        return
    map_camera_test.zoom_by(2.0)
    map_camera_test._pan(Vector2(10000.0, 10000.0))
    if not _expect(
        absf(map_camera_test._camera_offset.x) <= 250.01
        and absf(map_camera_test._camera_offset.y) <= 125.01,
        "At 2x zoom, camera panning must stop at the map edges."
    ):
        return

    map_camera_test.reset_view()
    if not _expect(
        map_camera_test._handle_zoom_control_tap(map_camera_test._zoom_in_button_rect().get_center())
        and map_camera_test._zoom > 1.0,
        "The on-map plus control must zoom in when tapped."
    ):
        return
    var zoom_after_plus: float = map_camera_test._zoom
    if not _expect(
        map_camera_test._handle_zoom_control_tap(map_camera_test._zoom_out_button_rect().get_center())
        and map_camera_test._zoom < zoom_after_plus,
        "The on-map minus control must reduce the zoom level."
    ):
        return
    map_camera_test.zoom_by(2.0)
    if not _expect(
        map_camera_test._handle_zoom_control_tap(map_camera_test._zoom_badge_rect().get_center())
        and is_equal_approx(map_camera_test._zoom, 1.0)
        and map_camera_test._camera_offset.length() < 0.01,
        "Tapping the zoom percentage must reset the map camera."
    ):
        return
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
    if not _expect(
        map_camera_test._zoom > zoom_before_pinch,
        "Moving two fingers apart must zoom the map in."
    ):
        return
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
    if not _expect(
        map_camera_test._touch_points.is_empty()
        and not map_camera_test._touch_gesture_active,
        "A completed pinch must release its touch state cleanly."
    ):
        return
    map_camera_test.free()

    print("Map camera smoke tests passed: atlas, geometry cache, 24x zoom, anchored zoom, edge clamping and pinch.")
    quit(0)
