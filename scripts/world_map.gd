extends Control

signal country_selected(country_id: String)
signal unit_selected(unit_id: String)
signal map_tapped(map_position: Vector2)
signal province_selected(province_id: String)
signal special_force_selected(force_type: String, force_id: String)
signal special_force_destination_tapped(map_position: Vector2)

const MAP_SIZE := Vector2(1000.0, 500.0)
const MAX_MAP_ZOOM: float = 12.0
const PROVINCE_DETAIL_ZOOM: float = 2.0
const PROVINCE_GRID_SIZE: float = 50.0
const PROVINCE_GRID_COLUMNS: int = 20
const PROVINCE_GRID_ROWS: int = 10
const PROVINCE_LABEL_ZOOM: float = 2.4
const COUNTRY_MAP_TEXTURE_PATH := "res://data/world_1939_map.png"
const WRAP_OFFSETS: Array[float] = [-1000.0, 0.0, 1000.0]
const OCEAN_COLOR := Color("#091827")

var _countries: Array = []
var _prepared_country_shapes: Array = []
var _country_shape_lookup: Dictionary = {}
var _country_map_texture: Texture2D
var _country_colors: Dictionary = {}
var _armies: Array = []
var _country_controllers: Dictionary = {}
var _provinces: Array = []
var _province_controllers: Dictionary = {}
var _frontlines: Array = []
var _air_wings: Array = []
var _fleets: Array = []

var selected_province_id: String = ""
var selected_country_id: String = "GER"
var selected_unit_id: String = ""
var selected_force_type: String = ""
var selected_force_id: String = ""

var show_country_labels: bool = true
var show_capital_markers: bool = true
var show_frontlines: bool = true
var show_unit_markers: bool = true

var _zoom: float = 1.0
var _camera_offset := Vector2.ZERO
var _dragging: bool = false
var _drag_distance: float = 0.0
var _touch_points: Dictionary = {}
var _pinch_distance: float = 0.0
var _pinch_center := Vector2.ZERO
var _touch_gesture_active: bool = false

# Cache references to map-space polygons and cull by their bounds. Camera movement
# changes only the CanvasItem transform; it never rebuilds thousands of vertices.
var _geometry_cache_revision: int = 0
var _geometry_cache_built_revision: int = -1
var _geometry_cache_rebuild_count: int = 0
var _cached_country_geometry: Array = []
var _cached_province_geometry: Array = []
var _province_spatial_index: Dictionary = {}


func _ready() -> void:
    _country_map_texture = load(COUNTRY_MAP_TEXTURE_PATH) as Texture2D
    mouse_filter = Control.MOUSE_FILTER_STOP
    custom_minimum_size = Vector2(0, 300)
    queue_redraw()


func set_countries(value: Array) -> void:
    _countries = value
    _prepared_country_shapes.clear()
    _country_shape_lookup.clear()
    _country_colors.clear()

    # Parse GeoJSON coordinates once. The army animation updates the map many
    # times per second, so converting nested JSON arrays on every redraw is
    # needlessly expensive on mobile GPUs and CPUs.
    for country in _countries:
        if not country is Dictionary:
            continue

        var country_id := str(country.get("id", ""))
        var base_color := Color.from_string(
            str(country.get("color", "#71869a")),
            Color("#71869a")
        )
        _country_colors[country_id] = base_color
        var prepared_polygons: Array = []

        for polygon_data in country.get("polygons", []):
            var outer_raw: Array = []
            var holes_raw: Array = []
            if polygon_data is Dictionary:
                outer_raw = polygon_data.get("outer", [])
                holes_raw = polygon_data.get("holes", [])
            elif polygon_data is Array:
                outer_raw = polygon_data

            var outer := _polygon_from_data(outer_raw)
            if outer.size() < 3:
                continue

            var closed_outer := outer.duplicate()
            closed_outer.append(outer[0])
            var prepared_holes: Array = []
            for hole_raw in holes_raw:
                var hole := _polygon_from_data(hole_raw)
                if hole.size() >= 3:
                    prepared_holes.append({
                        "points": hole,
                        "bounds": _polygon_bounds(hole)
                    })

            prepared_polygons.append({
                "outer": outer,
                "closed_outer": closed_outer,
                "bounds": _polygon_bounds(outer),
                "holes": prepared_holes
            })

        var prepared_shape := {
            "id": country_id,
            "base_color": base_color,
            "polygons": prepared_polygons
        }
        _prepared_country_shapes.append(prepared_shape)
        _country_shape_lookup[country_id] = prepared_shape

    _invalidate_render_geometry_cache()
    queue_redraw()

func set_country_controllers(value: Dictionary) -> void:
    _country_controllers = value.duplicate(true)
    queue_redraw()


func set_provinces(value: Array, controllers: Dictionary, frontlines: Array) -> void:
    _provinces = value
    _province_controllers = controllers.duplicate(true)
    _frontlines = frontlines
    _cached_province_geometry.clear()
    _province_spatial_index.clear()

    # Province polygons are static between ownership updates. Keep their original
    # map-space vertices instead of transforming and allocating them on every pan.
    for province in _provinces:
        if not province is Dictionary:
            continue
        var polygon: PackedVector2Array = province.get(
            "polygon_points",
            PackedVector2Array()
        )
        if polygon.is_empty():
            var raw_polygon = province.get("polygon", [])
            if raw_polygon is Array:
                polygon = _polygon_from_data(raw_polygon)
        if polygon.size() < 3:
            continue

        var closed_polygon := polygon.duplicate()
        closed_polygon.append(polygon[0])
        var province_index := _cached_province_geometry.size()
        var province_bounds := _polygon_bounds(polygon)
        _cached_province_geometry.append({
            "id": str(province.get("id", "")),
            "owner_id": str(province.get("country_id", "")),
            "polygon": polygon,
            "closed_polygon": closed_polygon,
            "bounds": province_bounds,
            "center": province.get("center", Vector2.ZERO),
            "label": str(province.get("name", province.get("id", ""))).replace("استان ", "")
        })

        var first_cell_x := clampi(floori(province_bounds.position.x / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_COLUMNS - 1)
        var last_cell_x := clampi(floori(province_bounds.end.x / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_COLUMNS - 1)
        var first_cell_y := clampi(floori(province_bounds.position.y / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_ROWS - 1)
        var last_cell_y := clampi(floori(province_bounds.end.y / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_ROWS - 1)
        for cell_y in range(first_cell_y, last_cell_y + 1):
            for cell_x in range(first_cell_x, last_cell_x + 1):
                var cell_key := Vector2i(cell_x, cell_y)
                if not _province_spatial_index.has(cell_key):
                    _province_spatial_index[cell_key] = []
                _province_spatial_index[cell_key].append(province_index)
    queue_redraw()


func set_selected_province(province_id: String) -> void:
    selected_province_id = province_id
    queue_redraw()


func set_armies(value: Array, selected_id: String) -> void:
    _armies = value
    selected_unit_id = selected_id
    if not selected_id.is_empty():
        selected_force_type = ""
        selected_force_id = ""
    queue_redraw()


func set_air_naval_forces(
    air_wings: Array,
    fleets: Array,
    force_type: String,
    force_id: String
) -> void:
    _air_wings = air_wings
    _fleets = fleets
    selected_force_type = force_type
    selected_force_id = force_id
    queue_redraw()


func set_selected_country(country_id: String) -> void:
    selected_country_id = country_id
    queue_redraw()


func set_display_options(options: Dictionary) -> void:
    show_country_labels = bool(options.get("show_country_labels", true))
    show_capital_markers = bool(options.get("show_capital_markers", true))
    show_frontlines = bool(options.get("show_frontlines", true))
    show_unit_markers = bool(options.get("show_unit_markers", true))
    queue_redraw()


func zoom_by(factor: float, focal_point: Vector2 = Vector2(-1.0, -1.0)) -> void:
    if factor <= 0.0:
        return

    var anchor := focal_point
    if anchor.x < 0.0 or anchor.y < 0.0:
        anchor = size * 0.5

    # Keep the map coordinate under the pointer/fingers stationary while zooming.
    var map_anchor := _screen_to_map(anchor)
    var previous_zoom := _zoom
    _zoom = clampf(_zoom * factor, 0.65, MAX_MAP_ZOOM)
    if is_equal_approx(previous_zoom, _zoom):
        return

    var scale := _unit_scale()
    var origin := (size - MAP_SIZE * scale) * 0.5
    _camera_offset = ((anchor - origin) / scale) - map_anchor
    _clamp_camera_offset()
    queue_redraw()


func reset_view() -> void:
    _zoom = 1.0
    _camera_offset = Vector2.ZERO
    queue_redraw()


func _draw() -> void:
    if size.x <= 1.0 or size.y <= 1.0:
        return

    _ensure_render_geometry_cache()
    var camera_interacting := _is_camera_interacting()
    _draw_ocean_atmosphere()
    # During touch movement, render only the essential map layer. Decorative
    # grids, labels, borders and unit details return as soon as the gesture ends.
    if not camera_interacting:
        _draw_graticule()
        _draw_ocean_currents()
        _draw_ocean_labels()
    _draw_country_fills()
    if not camera_interacting:
        _draw_country_borders()
        _draw_country_labels()
        _draw_provinces()
        if show_frontlines:
            _draw_frontlines()
        if show_unit_markers:
            _draw_armies()
            _draw_air_naval_forces()
    _draw_cartography_hud()


func _is_camera_interacting() -> bool:
    return _dragging or _touch_gesture_active



func _invalidate_render_geometry_cache() -> void:
    _geometry_cache_revision += 1


func _ensure_render_geometry_cache() -> void:
    # Country data is immutable between scenario changes. Cache references once;
    # panning and zooming must never rebuild thousands of polygon dictionaries.
    if _geometry_cache_built_revision == _geometry_cache_revision:
        return

    _cached_country_geometry.clear()
    for wrap_offset in WRAP_OFFSETS:
        _cached_country_geometry.append({
            "offset": wrap_offset,
            "shapes": _prepared_country_shapes
        })

    _geometry_cache_built_revision = _geometry_cache_revision
    _geometry_cache_rebuild_count += 1



# ---------------------------------------------------------------------------
# Cartographic finish: subtle ocean currents and fixed screen-space controls.
# These overlays are purely visual and do not affect map coordinates or input.
# ---------------------------------------------------------------------------

func _draw_ocean_currents() -> void:
    var current_color := Color("#9fc6d7", 0.075)
    var base_rows: Array[float] = [118.0, 286.0, 418.0]
    for row_index in range(base_rows.size()):
        var points := PackedVector2Array()
        for sample in range(61):
            var map_x := float(sample) / 60.0 * MAP_SIZE.x
            var phase := float(row_index) * 1.37
            var map_y := base_rows[row_index] + (
                sin(map_x * 0.012 + phase) * 5.5
                + cos(map_x * 0.026 + phase * 0.7) * 2.2
            )
            points.append(_map_to_screen(Vector2(map_x, map_y)))
        draw_polyline(points, current_color, 1.2, true)


func _draw_cartography_hud() -> void:
    _draw_map_frame()
    _draw_map_titleplate()
    _draw_compass()
    _draw_map_legend()
    _draw_zoom_badge()


func _draw_map_frame() -> void:
    draw_rect(
        Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)),
        Color("#8da9bb", 0.24),
        false,
        1.0,
        true
    )
    var corner_color := Color("#e2c58f", 0.72)
    var corners: Array[Vector2] = [
        Vector2(8.0, 8.0),
        Vector2(size.x - 8.0, 8.0),
        Vector2(8.0, size.y - 8.0),
        Vector2(size.x - 8.0, size.y - 8.0)
    ]
    for corner in corners:
        var horizontal := 1.0 if corner.x < size.x * 0.5 else -1.0
        var vertical := 1.0 if corner.y < size.y * 0.5 else -1.0
        draw_line(
            corner,
            corner + Vector2(horizontal * 13.0, 0.0),
            corner_color,
            1.7,
            true
        )
        draw_line(
            corner,
            corner + Vector2(0.0, vertical * 13.0),
            corner_color,
            1.7,
            true
        )


func _draw_hud_plate(rect: Rect2, accent: Color) -> void:
    var plate := StyleBoxFlat.new()
    plate.bg_color = Color("#071522", 0.91)
    plate.border_color = Color("#6f899d", 0.62)
    plate.set_border_width_all(1)
    plate.set_corner_radius_all(6)
    plate.shadow_color = Color("#020812", 0.32)
    plate.shadow_size = 4
    plate.shadow_offset = Vector2(0.0, 2.0)
    draw_style_box(plate, rect)
    draw_rect(
        Rect2(rect.position + Vector2(6.0, 7.0), Vector2(2.0, rect.size.y - 14.0)),
        accent
    )


func _draw_map_titleplate() -> void:
    var rect := Rect2(Vector2(12.0, 12.0), Vector2(158.0, 44.0))
    _draw_hud_plate(rect, Color("#d9b879"))
    draw_string(
        ThemeDB.fallback_font,
        Vector2(23.0, 31.0),
        "WORLD MAP",
        HORIZONTAL_ALIGNMENT_LEFT,
        128.0,
        11,
        Color("#f1f5f7")
    )
    draw_string(
        ThemeDB.fallback_font,
        Vector2(23.0, 45.0),
        "STRATEGIC OVERVIEW",
        HORIZONTAL_ALIGNMENT_LEFT,
        128.0,
        8,
        Color("#9bb0c0")
    )


func _draw_compass() -> void:
    var center := Vector2(size.x - 37.0, 38.0)
    draw_circle(center + Vector2(0.0, 1.5), 18.0, Color("#020a12", 0.42))
    draw_circle(center, 17.0, Color("#071522", 0.88))
    draw_arc(center, 16.0, 0.0, TAU, 40, Color("#91aabd", 0.72), 1.0, true)
    draw_arc(center, 11.0, 0.0, TAU, 40, Color("#587388", 0.45), 0.7, true)
    draw_line(
        center + Vector2(0.0, 10.0),
        center + Vector2(0.0, -10.0),
        Color("#d7e1e8", 0.8),
        1.2,
        true
    )
    draw_line(
        center + Vector2(-9.0, 0.0),
        center + Vector2(9.0, 0.0),
        Color("#91aabd", 0.55),
        0.8,
        true
    )
    var north := PackedVector2Array([
        center + Vector2(0.0, -13.0),
        center + Vector2(4.0, 0.0),
        center + Vector2(0.0, -2.0),
        center + Vector2(-4.0, 0.0)
    ])
    draw_colored_polygon(north, Color("#e4c487"))
    draw_colored_polygon(
        PackedVector2Array([
            center + Vector2(0.0, 13.0),
            center + Vector2(4.0, 0.0),
            center + Vector2(0.0, 2.0),
            center + Vector2(-4.0, 0.0)
        ]),
        Color("#8ca5b8")
    )
    draw_string(
        ThemeDB.fallback_font,
        center + Vector2(-3.0, -21.0),
        "N",
        HORIZONTAL_ALIGNMENT_CENTER,
        6.0,
        8,
        Color("#f0d7a4")
    )


func _draw_map_legend() -> void:
    if size.x < 310.0 or size.y < 90.0:
        return
    var rect := Rect2(Vector2(12.0, size.y - 40.0), Vector2(282.0, 28.0))
    _draw_hud_plate(rect, Color("#8ca5b8"))
    var mid_y := rect.position.y + 14.0

    # Infantry cross
    var icon_x := rect.position.x + 19.0
    draw_circle(Vector2(icon_x, mid_y), 5.0, Color("#14283a"))
    draw_line(Vector2(icon_x, mid_y - 3.2), Vector2(icon_x, mid_y + 3.2), Color("#f0eee6"), 1.3, true)
    draw_line(Vector2(icon_x - 3.2, mid_y), Vector2(icon_x + 3.2, mid_y), Color("#f0eee6"), 1.3, true)
    draw_string(ThemeDB.fallback_font, Vector2(icon_x + 9.0, mid_y + 3.0), "پیاده", HORIZONTAL_ALIGNMENT_LEFT, 35.0, 8, Color("#dce5eb"))

    # Armor tracks and hull
    icon_x = rect.position.x + 91.0
    draw_rect(Rect2(Vector2(icon_x - 5.0, mid_y - 4.0), Vector2(10.0, 8.0)), Color("#263b30"))
    draw_rect(Rect2(Vector2(icon_x - 3.0, mid_y - 2.0), Vector2(6.0, 4.0)), Color("#e0e6df"))
    draw_string(ThemeDB.fallback_font, Vector2(icon_x + 9.0, mid_y + 3.0), "زرهی", HORIZONTAL_ALIGNMENT_LEFT, 32.0, 8, Color("#dce5eb"))

    # Air-wing diamond
    icon_x = rect.position.x + 158.0
    draw_colored_polygon(
        PackedVector2Array([
            Vector2(icon_x, mid_y - 5.0),
            Vector2(icon_x + 5.0, mid_y),
            Vector2(icon_x, mid_y + 5.0),
            Vector2(icon_x - 5.0, mid_y)
        ]),
        Color("#63b7d7")
    )
    draw_string(ThemeDB.fallback_font, Vector2(icon_x + 9.0, mid_y + 3.0), "هوایی", HORIZONTAL_ALIGNMENT_LEFT, 34.0, 8, Color("#dce5eb"))

    # Fleet marker
    icon_x = rect.position.x + 228.0
    draw_circle(Vector2(icon_x, mid_y), 5.0, Color("#55b9a2"))
    draw_line(Vector2(icon_x - 3.0, mid_y), Vector2(icon_x + 3.0, mid_y), Color("#102b2b"), 1.2, true)
    draw_string(ThemeDB.fallback_font, Vector2(icon_x + 9.0, mid_y + 3.0), "دریایی", HORIZONTAL_ALIGNMENT_LEFT, 39.0, 8, Color("#dce5eb"))


func _draw_zoom_badge() -> void:
    var zoom_out_rect := _zoom_out_button_rect()
    var zoom_in_rect := _zoom_in_button_rect()
    var badge_rect := _zoom_badge_rect()

    _draw_zoom_button(zoom_out_rect, "−")
    _draw_zoom_button(zoom_in_rect, "+")
    _draw_hud_plate(badge_rect, Color("#8ca5b8"))

    var zoom_text := "%d%%" % roundi(_zoom * 100.0)
    draw_string(
        ThemeDB.fallback_font,
        badge_rect.position + Vector2(20.0, 16.5),
        zoom_text,
        HORIZONTAL_ALIGNMENT_CENTER,
        46.0,
        9,
        Color("#dce5eb")
    )


func _draw_zoom_button(rect: Rect2, label: String) -> void:
    var button_style := StyleBoxFlat.new()
    button_style.bg_color = Color("#10263a", 0.96)
    button_style.border_color = Color("#8099aa", 0.72)
    button_style.set_border_width_all(1)
    button_style.set_corner_radius_all(5)
    draw_style_box(button_style, rect)
    draw_string(
        ThemeDB.fallback_font,
        rect.position + Vector2(0.0, 16.0),
        label,
        HORIZONTAL_ALIGNMENT_CENTER,
        rect.size.x,
        15,
        Color("#f0d7a4")
    )


func _zoom_out_button_rect() -> Rect2:
    return Rect2(Vector2(size.x - 157.0, size.y - 37.0), Vector2(27.0, 25.0))


func _zoom_in_button_rect() -> Rect2:
    return Rect2(Vector2(size.x - 124.0, size.y - 37.0), Vector2(27.0, 25.0))


func _zoom_badge_rect() -> Rect2:
    return Rect2(Vector2(size.x - 92.0, size.y - 37.0), Vector2(80.0, 25.0))


func _draw_ocean_atmosphere() -> void:
    draw_rect(Rect2(Vector2.ZERO, size), OCEAN_COLOR)
    draw_rect(
        Rect2(Vector2(0.0, size.y * 0.18), Vector2(size.x, size.y * 0.64)),
        Color("#17344a", 0.12)
    )
    draw_rect(
        Rect2(Vector2(0.0, 0.0), Vector2(size.x, 3.0)),
        Color("#6c91aa", 0.32)
    )

    # Quiet depth bands give the sea some atmosphere without competing with
    # the country colors or adding texture assets to the mobile build.
    for band in range(1, 7):
        var y := size.y * float(band) / 7.0
        draw_line(
            Vector2(0.0, y),
            Vector2(size.x, y),
            Color("#7fa4bb", 0.045),
            1.0,
            true
        )


func _draw_ocean_labels() -> void:
    _draw_ocean_label(Vector2(205.0, 242.0), "ATLANTIC OCEAN")
    _draw_ocean_label(Vector2(690.0, 348.0), "INDIAN OCEAN")
    _draw_ocean_label(Vector2(78.0, 236.0), "PACIFIC OCEAN")


func _draw_ocean_label(map_position: Vector2, value: String) -> void:
    var point := _map_to_screen(map_position)
    draw_string(
        ThemeDB.fallback_font,
        point,
        value,
        HORIZONTAL_ALIGNMENT_CENTER,
        150.0,
        9,
        Color("#a7c0d0", 0.34)
    )


func _draw_graticule() -> void:
    var grid_color := Color(0.48, 0.66, 0.78, 0.12)
    for longitude_step in range(0, 360, 30):
        var x := float(longitude_step) / 360.0 * MAP_SIZE.x
        draw_line(
            _map_to_screen(Vector2(x, 0.0)),
            _map_to_screen(Vector2(x, MAP_SIZE.y)),
            grid_color,
            1.0,
            true
        )
    var latitude_rows: Array[float] = [0.0, 96.0, 184.0, 250.0, 316.0, 404.0, 500.0]
    for y in latitude_rows:
        draw_line(
            _map_to_screen(Vector2(0.0, y)),
            _map_to_screen(Vector2(MAP_SIZE.x, y)),
            grid_color,
            1.0,
            true
        )


func _draw_country_fills() -> void:
    var scale := _unit_scale()
    var visible_map_rect := _get_visible_map_rect()

    for wrap_group in _cached_country_geometry:
        var wrap_offset := float(wrap_group.get("offset", 0.0))
        if not _polygon_is_visible(Rect2(Vector2.ZERO, MAP_SIZE), wrap_offset, visible_map_rect):
            continue

        draw_set_transform(_map_draw_origin(wrap_offset), 0.0, Vector2.ONE * scale)

        if _country_map_texture != null:
            # One pre-rendered 4K atlas replaces thousands of per-frame polygon
            # draw calls. The texture contains only land, so ocean overlays remain visible.
            draw_texture_rect(_country_map_texture, Rect2(Vector2.ZERO, MAP_SIZE), false)

            # At close zoom levels, redraw only the visible country fragments
            # from vectors so coastlines remain crisp beyond the atlas resolution.
            if _zoom >= 2.5 and not _is_camera_interacting():
                for shape in _prepared_country_shapes:
                    var country_id := str(shape.get("id", ""))
                    var controller_id := str(_country_controllers.get(country_id, country_id))
                    var fill: Color = _country_colors.get(country_id, Color("#71869a"))
                    if controller_id != country_id:
                        fill = _country_color(controller_id).darkened(0.05)
                    if country_id == selected_country_id:
                        fill = fill.lightened(0.14)

                    for polygon_data in shape.get("polygons", []):
                        if not _polygon_is_visible(
                            polygon_data.get("bounds", Rect2()),
                            wrap_offset,
                            visible_map_rect
                        ):
                            continue
                        var outer: PackedVector2Array = polygon_data.get("outer", PackedVector2Array())
                        if outer.size() >= 3:
                            draw_colored_polygon(outer, fill)
                            for hole_data in polygon_data.get("holes", []):
                                var hole: PackedVector2Array = hole_data.get(
                                    "points",
                                    PackedVector2Array()
                                )
                                if hole.size() >= 3:
                                    draw_colored_polygon(hole, OCEAN_COLOR)
        else:
            # Safe fallback for editor sessions before the historical atlas is generated.
            for shape in _prepared_country_shapes:
                var country_id := str(shape.get("id", ""))
                var controller_id := str(_country_controllers.get(country_id, country_id))
                var fill: Color = _country_colors.get(country_id, Color("#71869a"))
                if controller_id != country_id:
                    fill = _country_color(controller_id).darkened(0.05)
                if country_id == selected_country_id:
                    fill = fill.lightened(0.14)

                for polygon_data in shape.get("polygons", []):
                    if not _polygon_is_visible(
                        polygon_data.get("bounds", Rect2()),
                        wrap_offset,
                        visible_map_rect
                    ):
                        continue
                    var outer: PackedVector2Array = polygon_data.get("outer", PackedVector2Array())
                    if outer.size() >= 3:
                        draw_colored_polygon(outer, fill)
                        for hole_data in polygon_data.get("holes", []):
                            var hole: PackedVector2Array = hole_data.get(
                                "points",
                                PackedVector2Array()
                            )
                            if hole.size() >= 3:
                                draw_colored_polygon(hole, OCEAN_COLOR)

        # Only occupied countries need a dynamic fill overlay. Normal country
        # colors and boundaries are already baked into the static texture.
        if _country_map_texture != null:
            for shape in _prepared_country_shapes:
                var country_id := str(shape.get("id", ""))
                var controller_id := str(_country_controllers.get(country_id, country_id))
                if controller_id == country_id:
                    continue
                var occupying_fill := _country_color(controller_id)
                occupying_fill.a = 0.34
                for polygon_data in shape.get("polygons", []):
                    if not _polygon_is_visible(
                        polygon_data.get("bounds", Rect2()),
                        wrap_offset,
                        visible_map_rect
                    ):
                        continue
                    var outer: PackedVector2Array = polygon_data.get("outer", PackedVector2Array())
                    if outer.size() >= 3:
                        draw_colored_polygon(outer, occupying_fill)

    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)



func _draw_country_borders() -> void:
    var scale := maxf(_unit_scale(), 0.001)
    var visible_map_rect := _get_visible_map_rect()
    var draw_all_borders := _country_map_texture == null or _zoom >= 2.5

    for wrap_group in _cached_country_geometry:
        var wrap_offset := float(wrap_group.get("offset", 0.0))
        if not _polygon_is_visible(Rect2(Vector2.ZERO, MAP_SIZE), wrap_offset, visible_map_rect):
            continue

        draw_set_transform(_map_draw_origin(wrap_offset), 0.0, Vector2.ONE * scale)
        for shape in wrap_group.get("shapes", []):
            var country_id := str(shape.get("id", ""))
            var controller_id := str(_country_controllers.get(country_id, country_id))
            var is_selected := country_id == selected_country_id
            var is_occupied := controller_id != country_id
            if not draw_all_borders and not is_selected and not is_occupied:
                continue

            var border_segments := PackedVector2Array()
            for polygon_data in shape.get("polygons", []):
                if not _polygon_is_visible(
                    polygon_data.get("bounds", Rect2()),
                    wrap_offset,
                    visible_map_rect
                ):
                    continue
                var closed: PackedVector2Array = polygon_data.get(
                    "closed_outer",
                    PackedVector2Array()
                )
                for point_index in range(closed.size() - 1):
                    border_segments.append(closed[point_index])
                    border_segments.append(closed[point_index + 1])

            if border_segments.is_empty():
                continue

            var border_color := Color("#b8c8d4", 0.86)
            var line_width := 0.85
            if is_occupied:
                border_color = Color("#f0c77b", 0.98)
                line_width = 1.7
            if is_selected:
                draw_multiline(
                    border_segments,
                    Color("#07121d", 0.82),
                    (line_width + 2.4) / scale,
                    true
                )
                border_color = Color("#ffe4a3")
                line_width = 2.5
            draw_multiline(border_segments, border_color, line_width / scale, true)

    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)



func _draw_country_labels() -> void:
    if not show_country_labels:
        if show_capital_markers and _zoom >= 1.25:
            _draw_capital_markers()
        return

    for country in _countries:
        if not country is Dictionary:
            continue
        var country_id := str(country.get("id", ""))
        var area := float(country.get("area", 0.0))
        var show_label := bool(country.get("map_label", false))
        if _zoom >= 1.45 and area >= 170.0:
            show_label = true
        if country_id == selected_country_id:
            show_label = true
        if not show_label:
            continue

        var raw_label: Array = country.get("label", [])
        if raw_label.size() < 2:
            continue
        var label_point := Vector2(float(raw_label[0]), float(raw_label[1]))
        var label_text := str(country.get("short", country.get("name", "")))
        if label_text.is_empty():
            continue

        var screen_point := _map_to_screen(label_point)
        var map_center := _screen_to_map(size * 0.5)
        if label_point.x - map_center.x > MAP_SIZE.x * 0.5:
            screen_point.x -= _unit_scale() * MAP_SIZE.x
        elif map_center.x - label_point.x > MAP_SIZE.x * 0.5:
            screen_point.x += _unit_scale() * MAP_SIZE.x

        var font_size := clampi(roundi(11.0 * minf(_zoom, 1.5)), 8, 15)
        var text_width := clampf(12.0 + label_text.length() * 7.0, 42.0, 105.0)
        var label_rect := Rect2(
            screen_point - Vector2(text_width * 0.5, 9.0),
            Vector2(text_width, 18.0)
        )
        _draw_map_chip(
            label_rect,
            label_text,
            Color("#f4f7fa"),
            font_size,
            country_id == selected_country_id
        )

    if show_capital_markers and _zoom >= 1.25:
        _draw_capital_markers()


func _draw_capital_markers() -> void:
    for country in _countries:
        if not country is Dictionary:
            continue
        var position: Array = country.get("capital_position", [])
        if position.size() < 2:
            continue
        var point := Vector2(float(position[0]), float(position[1]))
        point = _map_to_screen(point)
        draw_circle(point, 7.0, Color("#f5d69c", 0.12))
        draw_arc(point, 7.0, 0.0, TAU, 24, Color("#f5d69c", 0.42), 0.8, true)
        var capital_star := PackedVector2Array()
        for vertex in range(10):
            var angle := -PI * 0.5 + float(vertex) * PI / 5.0
            var radius := 4.4 if vertex % 2 == 0 else 2.0
            capital_star.append(point + Vector2(cos(angle), sin(angle)) * radius)
        draw_colored_polygon(capital_star, Color("#f5d69c"))
        draw_polyline(
            PackedVector2Array([
                capital_star[0], capital_star[1], capital_star[2],
                capital_star[3], capital_star[4], capital_star[5],
                capital_star[6], capital_star[7], capital_star[8],
                capital_star[9], capital_star[0]
            ]),
            Color("#fff1d2"),
            0.7,
            true
        )


func _country_color(country_id: String) -> Color:
    return _country_colors.get(country_id, Color("#a0b0c0"))

func _country_contains(map_point: Vector2, country_shape: Dictionary) -> bool:
    for polygon_data in country_shape.get("polygons", []):
        var outer: PackedVector2Array = polygon_data.get("outer", PackedVector2Array())
        if outer.size() < 3:
            continue
        var bounds: Rect2 = polygon_data.get("bounds", Rect2())
        var holes: Array = polygon_data.get("holes", [])
        for wrap_offset in WRAP_OFFSETS:
            var test_point := map_point - Vector2(wrap_offset, 0.0)
            if not bounds.has_point(test_point):
                continue
            if not Geometry2D.is_point_in_polygon(test_point, outer):
                continue
            var inside_hole := false
            for hole in holes:
                if hole is PackedVector2Array and hole.size() >= 3:
                    if Geometry2D.is_point_in_polygon(test_point, hole):
                        inside_hole = true
                        break
            if not inside_hole:
                return true
    return false



func _get_visible_province_indices(visible_map_rect: Rect2) -> Array[int]:
    if not Rect2(Vector2.ZERO, MAP_SIZE).intersects(visible_map_rect):
        return []

    var first_cell_x := clampi(floori(visible_map_rect.position.x / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_COLUMNS - 1)
    var last_cell_x := clampi(floori(visible_map_rect.end.x / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_COLUMNS - 1)
    var first_cell_y := clampi(floori(visible_map_rect.position.y / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_ROWS - 1)
    var last_cell_y := clampi(floori(visible_map_rect.end.y / PROVINCE_GRID_SIZE), 0, PROVINCE_GRID_ROWS - 1)

    var visible_indices: Array[int] = []
    var visited: Dictionary = {}
    for cell_y in range(first_cell_y, last_cell_y + 1):
        for cell_x in range(first_cell_x, last_cell_x + 1):
            var cell_key := Vector2i(cell_x, cell_y)
            var cell_indices: Array = _province_spatial_index.get(cell_key, [])
            for raw_index in cell_indices:
                var province_index := int(raw_index)
                if visited.has(province_index):
                    continue
                visited[province_index] = true
                visible_indices.append(province_index)

    return visible_indices


func _draw_provinces() -> void:
    # At world scale the static country atlas is the map; skip every province
    # walk until the user actually zooms in far enough to inspect one.
    if _cached_province_geometry.is_empty() or _zoom < PROVINCE_DETAIL_ZOOM:
        return

    var scale := maxf(_unit_scale(), 0.001)
    var visible_map_rect := _get_visible_map_rect()
    var show_labels := _zoom >= PROVINCE_LABEL_ZOOM
    var visible_indices := _get_visible_province_indices(visible_map_rect)
    var province_segments := PackedVector2Array()
    var selected_segments := PackedVector2Array()

    draw_set_transform(_map_draw_origin(), 0.0, Vector2.ONE * scale)
    for province_index in visible_indices:
        var province_data: Dictionary = _cached_province_geometry[province_index]
        var bounds: Rect2 = province_data.get("bounds", Rect2())
        if not bounds.intersects(visible_map_rect):
            continue

        var province_id := str(province_data.get("id", ""))
        var owner_id := str(province_data.get("owner_id", ""))
        var controller_id := str(_province_controllers.get(province_id, owner_id))
        var polygon: PackedVector2Array = province_data.get(
            "polygon",
            PackedVector2Array()
        )
        if polygon.size() < 3:
            continue

        if controller_id != owner_id:
            var occupying_color := _country_color(controller_id)
            occupying_color.a = 0.34
            draw_colored_polygon(polygon, occupying_color)

        var border: PackedVector2Array = province_data.get(
            "closed_polygon",
            PackedVector2Array()
        )
        for point_index in range(border.size() - 1):
            if province_id == selected_province_id:
                selected_segments.append(border[point_index])
                selected_segments.append(border[point_index + 1])
            else:
                province_segments.append(border[point_index])
                province_segments.append(border[point_index + 1])

    if not province_segments.is_empty():
        draw_multiline(province_segments, Color("#f0e2c7", 0.48), 0.8 / scale, true)
    if not selected_segments.is_empty():
        draw_multiline(selected_segments, Color("#ffe4a3"), 2.4 / scale, true)
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

    if show_labels:
        for province_index in visible_indices:
            var province_data: Dictionary = _cached_province_geometry[province_index]
            var bounds: Rect2 = province_data.get("bounds", Rect2())
            if not bounds.intersects(visible_map_rect):
                continue
            var province_id := str(province_data.get("id", ""))
            var label_point := _map_to_screen(province_data.get("center", Vector2.ZERO))
            if not Rect2(Vector2.ZERO, size).has_point(label_point):
                continue
            var label_rect := Rect2(
                label_point + Vector2(-38.0, -9.0),
                Vector2(76.0, 18.0)
            )
            _draw_map_chip(
                label_rect,
                str(province_data.get("label", province_id)),
                Color("#f0f4f7"),
                9,
                province_id == selected_province_id
            )



func _draw_frontlines() -> void:
    for frontline in _frontlines:
        if not frontline is Dictionary:
            continue
        var point_a: Vector2 = frontline.get("from", Vector2.ZERO)
        var point_b: Vector2 = frontline.get("to", Vector2.ZERO)
        var screen_a := _map_to_screen(point_a)
        var screen_b := _map_to_screen(point_b)
        draw_line(screen_a, screen_b, Color("#111c29", 0.92), 7.0, true)
        draw_line(screen_a, screen_b, Color("#e36f58", 0.92), 3.2, true)
        var midpoint := (screen_a + screen_b) * 0.5
        draw_circle(midpoint, 5.2, Color("#111c29"))
        draw_circle(midpoint, 3.4, Color("#ffd18b"))
        draw_arc(midpoint, 8.0, 0.0, TAU, 20, Color("#e99a7c", 0.65), 1.0, true)


func _draw_armies() -> void:
    for unit in _armies:
        if not unit is Dictionary or bool(unit.get("destroyed", false)):
            continue

        var unit_id := str(unit.get("id", ""))
        var position: Vector2 = unit.get("position", Vector2.ZERO)
        var point := _map_to_screen(position)
        var country_color := _country_color(str(unit.get("country_id", "")))

        if bool(unit.get("moving", false)):
            var route: Array = unit.get("route", [])
            var previous_point := position
            for waypoint in route:
                if not waypoint is Vector2:
                    continue
                draw_line(
                    _map_to_screen(previous_point),
                    _map_to_screen(waypoint),
                    Color("#f0d18a", 0.82),
                    2.0,
                    true
                )
                previous_point = waypoint

            var target: Vector2 = unit.get("target", previous_point)
            draw_circle(_map_to_screen(target), 7.0, Color(0.94, 0.79, 0.48, 0.18))
            draw_arc(_map_to_screen(target), 7.0, 0.0, TAU, 24, Color("#f0d18a"), 1.4, true)

        if unit_id == selected_unit_id:
            draw_circle(point, 22.0, Color(0.96, 0.83, 0.55, 0.13))
            draw_arc(point, 21.0, 0.0, TAU, 40, Color("#ffdf9a", 0.92), 2.0, true)
            for tick in range(4):
                var direction := Vector2(cos(float(tick) * PI * 0.5), sin(float(tick) * PI * 0.5))
                draw_line(
                    point + direction * 24.0,
                    point + direction * 29.0,
                    Color("#ffe4aa", 0.94),
                    1.5,
                    true
                )

        draw_circle(point + Vector2(0.0, 2.5), 15.0, Color("#020911", 0.48))
        draw_circle(point, 13.5, Color("#07131f"))
        draw_circle(point, 11.0, country_color)
        draw_arc(point, 11.0, 0.0, TAU, 32, Color("#f2f6f8", 0.94), 1.5, true)
        draw_arc(point, 8.0, 0.0, TAU, 32, Color("#081522", 0.55), 0.9, true)
        if bool(unit.get("in_battle", false)):
            draw_circle(point + Vector2(9.0, -9.0), 5.0, Color("#07131f"))
            draw_circle(point + Vector2(9.0, -9.0), 3.4, Color("#f07865"))

        if bool(unit.get("supply_covered", false)):
            var supply_level := clampf(float(unit.get("supply_level", 1.0)), 0.0, 1.0)
            var supply_start := point + Vector2(-7.0, 15.0)
            draw_line(
                supply_start,
                supply_start + Vector2(14.0, 0.0),
                Color("#26394a"),
                2.5,
                true
            )
            if supply_level > 0.0:
                var supply_color := Color("#79c9a4") if supply_level >= 0.65 else Color("#e1ad69")
                draw_line(
                    supply_start,
                    supply_start + Vector2(14.0 * supply_level, 0.0),
                    supply_color,
                    2.5,
                    true
                )

        var unit_type := str(unit.get("type", "infantry"))
        if unit_type == "armor":
            # Compact tank silhouette: twin tracks, hull, turret and gun.
            draw_rect(Rect2(point + Vector2(-6.0, -4.0), Vector2(12.0, 8.0)), Color("#172a24"))
            draw_rect(Rect2(point + Vector2(-3.8, -2.5), Vector2(7.6, 5.0)), Color("#e5e9dd"))
            draw_rect(Rect2(point + Vector2(-2.2, -1.7), Vector2(4.4, 3.4)), Color("#283c31"))
            draw_line(point + Vector2(0.0, -0.5), point + Vector2(7.0, -4.0), Color("#f5f0e5"), 1.3, true)
            draw_circle(point + Vector2(-0.4, 0.0), 1.0, Color("#f5f0e5"))
        else:
            # Infantry cross with a small central boss for better legibility.
            draw_line(point + Vector2(0.0, -5.0), point + Vector2(0.0, 5.0), Color("#f5f0e5"), 1.5, true)
            draw_line(point + Vector2(-4.0, 0.0), point + Vector2(4.0, 0.0), Color("#f5f0e5"), 1.5, true)
            draw_circle(point, 1.2, Color("#f0d39a"))

        if _zoom >= 0.86:
            var label := str(unit.get("short", unit.get("name", "")))
            var label_rect := Rect2(point + Vector2(14.0, -10.0), Vector2(58.0, 19.0))
            _draw_map_chip(label_rect, label, Color("#f4f7fa"), 9, unit_id == selected_unit_id)



func _draw_air_naval_forces() -> void:
    _draw_special_force_list(_air_wings, "air")
    _draw_special_force_list(_fleets, "naval")


func _draw_special_force_list(forces: Array, force_type: String) -> void:
    var marker_color := Color("#63b7d7") if force_type == "air" else Color("#55b9a2")
    var symbol := "A" if force_type == "air" else "N"

    for force in forces:
        if not force is Dictionary or bool(force.get("destroyed", false)):
            continue

        var force_id := str(force.get("id", ""))
        var position: Vector2 = force.get("position", Vector2.ZERO)
        var point := _map_to_screen(position)

        if bool(force.get("moving", false)):
            var target: Vector2 = force.get("target", position)
            draw_line(point, _map_to_screen(target), marker_color.lightened(0.25), 2.0, true)
            draw_circle(
                _map_to_screen(target),
                7.0,
                Color(marker_color.r, marker_color.g, marker_color.b, 0.18)
            )

        if force_type == selected_force_type and force_id == selected_force_id:
            draw_circle(point, 19.0, Color(0.96, 0.83, 0.55, 0.24))
            draw_arc(point, 19.0, 0.0, TAU, 32, Color("#ffdf9a"), 2.0, true)

        var marker := PackedVector2Array([
            point + Vector2(0.0, -13.0),
            point + Vector2(12.0, 0.0),
            point + Vector2(0.0, 13.0),
            point + Vector2(-12.0, 0.0)
        ])
        var inner_marker := PackedVector2Array([
            point + Vector2(0.0, -9.0),
            point + Vector2(8.5, 0.0),
            point + Vector2(0.0, 9.0),
            point + Vector2(-8.5, 0.0)
        ])
        draw_colored_polygon(
            PackedVector2Array([
                marker[0] + Vector2(0.0, 2.0),
                marker[1] + Vector2(0.0, 2.0),
                marker[2] + Vector2(0.0, 2.0),
                marker[3] + Vector2(0.0, 2.0)
            ]),
            Color("#020911", 0.48)
        )
        draw_colored_polygon(marker, Color("#071522"))
        draw_colored_polygon(inner_marker, marker_color)
        draw_polyline(PackedVector2Array([marker[0], marker[1], marker[2], marker[3], marker[0]]), Color("#e9f1f5", 0.88), 1.2, true)
        draw_circle(point, 2.4, Color("#f1f5f7", 0.72))
        draw_string(
            ThemeDB.fallback_font,
            point + Vector2(-4.0, 4.0),
            symbol,
            HORIZONTAL_ALIGNMENT_LEFT,
            10.0,
            10,
            Color("#10202d")
        )

        if _zoom >= 0.9:
            var label := str(force.get("short", force.get("name", "")))
            var label_rect := Rect2(point + Vector2(14.0, -9.0), Vector2(66.0, 18.0))
            _draw_map_chip(label_rect, label, Color("#f4f7fa"), 9, force_id == selected_force_id)


func _draw_map_chip(rect: Rect2, value: String, text_color: Color, font_size: int, emphasized: bool = false) -> void:
    var chip := StyleBoxFlat.new()
    chip.bg_color = Color("#071522", 0.90)
    chip.border_color = Color("#7894a8", 0.62) if not emphasized else Color("#f0c77b", 0.94)
    chip.set_border_width_all(1)
    chip.set_corner_radius_all(4)
    draw_style_box(chip, rect)
    draw_string(
        ThemeDB.fallback_font,
        rect.position + Vector2(0.0, rect.size.y * 0.70),
        value,
        HORIZONTAL_ALIGNMENT_CENTER,
        rect.size.x,
        font_size + 2,
        text_color
    )


func _polygon_bounds(points: PackedVector2Array) -> Rect2:
    if points.is_empty():
        return Rect2()

    var minimum := points[0]
    var maximum := points[0]
    for point in points:
        minimum.x = minf(minimum.x, point.x)
        minimum.y = minf(minimum.y, point.y)
        maximum.x = maxf(maximum.x, point.x)
        maximum.y = maxf(maximum.y, point.y)
    return Rect2(minimum, maximum - minimum)


func _get_visible_map_rect() -> Rect2:
    var top_left := _screen_to_map(Vector2.ZERO)
    var bottom_right := _screen_to_map(size)
    return Rect2(top_left, bottom_right - top_left).grow(2.0)


func _polygon_is_visible(bounds: Rect2, wrap_offset: float, visible_rect: Rect2) -> bool:
    var shifted_bounds := Rect2(
        bounds.position + Vector2(wrap_offset, 0.0),
        bounds.size
    )
    return shifted_bounds.intersects(visible_rect)


func _polygon_from_data(raw_points: Array) -> PackedVector2Array:
    var result := PackedVector2Array()
    for raw_point in raw_points:
        if raw_point is Array and raw_point.size() >= 2:
            result.append(Vector2(float(raw_point[0]), float(raw_point[1])))
    return result


func _offset_polygon(points: PackedVector2Array, offset_x: float) -> PackedVector2Array:
    var result := PackedVector2Array()
    for point in points:
        result.append(point + Vector2(offset_x, 0.0))
    return result


func _map_draw_origin(wrap_offset: float = 0.0) -> Vector2:
    var scale := _unit_scale()
    return (
        (size - MAP_SIZE * scale) * 0.5
        + (_camera_offset + Vector2(wrap_offset, 0.0)) * scale
    )


func _map_to_screen(point: Vector2) -> Vector2:
    var scale := _unit_scale()
    var map_pixel_size := MAP_SIZE * scale
    var origin := (size - map_pixel_size) * 0.5
    return origin + (point + _camera_offset) * scale


func _screen_to_map(point: Vector2) -> Vector2:
    var scale := _unit_scale()
    var origin := (size - MAP_SIZE * scale) * 0.5
    return ((point - origin) / scale) - _camera_offset


func _unit_scale() -> float:
    var fit_scale := minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y)
    return maxf(fit_scale, 0.001) * _zoom


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
            zoom_by(1.12, event.position)
            accept_event()
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
            zoom_by(0.89, event.position)
            accept_event()
        elif event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed:
                _dragging = true
                _drag_distance = 0.0
            else:
                _dragging = false
                if _drag_distance < 8.0:
                    _handle_map_tap(event.position)
                queue_redraw()
            accept_event()

    elif event is InputEventMouseMotion and _dragging:
        _pan(event.relative)
        _drag_distance += event.relative.length()
        accept_event()

    elif event is InputEventScreenTouch:
        _handle_screen_touch(event)
        accept_event()

    elif event is InputEventScreenDrag:
        _handle_screen_drag(event)
        accept_event()

    elif event is InputEventMagnifyGesture:
        zoom_by(event.factor, event.position)
        accept_event()


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
    var touch_index := event.index
    if event.pressed:
        var previous_count := _touch_points.size()
        _touch_points[touch_index] = event.position
        if previous_count == 0:
            _dragging = true
            _drag_distance = 0.0
            _touch_gesture_active = false
            _pinch_distance = 0.0
        elif previous_count == 1:
            _touch_gesture_active = true
            _dragging = false
            _refresh_pinch_reference()
        else:
            _refresh_pinch_reference()
        return

    var is_tap := (
        _touch_points.has(touch_index)
        and _touch_points.size() == 1
        and not _touch_gesture_active
    )
    _touch_points.erase(touch_index)
    if is_tap:
        _dragging = false
        if _drag_distance < 10.0:
            _handle_map_tap(event.position)

    if _touch_points.size() >= 2:
        _refresh_pinch_reference()
    elif _touch_points.size() == 1:
        # A remaining finger can continue panning after a pinch, but must not
        # turn the completed multi-touch gesture into a map-selection tap.
        _pinch_distance = 0.0
        _dragging = true
        _touch_gesture_active = true
    else:
        _dragging = false
        _touch_gesture_active = false
        _pinch_distance = 0.0
    queue_redraw()


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
    var touch_index := event.index
    if _touch_points.size() < 2:
        if not _touch_points.has(touch_index):
            _touch_points[touch_index] = event.position - event.relative
        _touch_points[touch_index] = event.position
        _pan(event.relative)
        _drag_distance += event.relative.length()
        return

    _touch_points[touch_index] = event.position
    var points := _get_two_touch_points()
    if points.size() < 2:
        return

    var current_distance: float = points[0].distance_to(points[1])
    var current_center: Vector2 = (points[0] + points[1]) * 0.5
    if _pinch_distance > 1.0 and current_distance > 1.0:
        var factor := current_distance / _pinch_distance
        if not is_equal_approx(factor, 1.0):
            zoom_by(factor, _pinch_center)
        var center_delta := current_center - _pinch_center
        if center_delta.length_squared() > 0.01:
            _pan(center_delta)

    _pinch_distance = current_distance
    _pinch_center = current_center
    _touch_gesture_active = true


func _get_two_touch_points() -> Array:
    if _touch_points.size() < 2:
        return []
    var indices: Array = _touch_points.keys()
    indices.sort()
    return [
        _touch_points[indices[0]],
        _touch_points[indices[1]]
    ]


func _refresh_pinch_reference() -> void:
    var points := _get_two_touch_points()
    if points.size() < 2:
        _pinch_distance = 0.0
        return
    _pinch_distance = points[0].distance_to(points[1])
    _pinch_center = (points[0] + points[1]) * 0.5


func _clamp_camera_offset() -> void:
    var scale := maxf(_unit_scale(), 0.001)
    var visible_map_size := size / scale
    var maximum_offset := (MAP_SIZE - visible_map_size) * 0.5
    maximum_offset.x = maxf(maximum_offset.x, 0.0)
    maximum_offset.y = maxf(maximum_offset.y, 0.0)
    _camera_offset.x = clampf(_camera_offset.x, -maximum_offset.x, maximum_offset.x)
    _camera_offset.y = clampf(_camera_offset.y, -maximum_offset.y, maximum_offset.y)


func _pan(screen_delta: Vector2) -> void:
    var scale := maxf(_unit_scale(), 0.001)
    _camera_offset += screen_delta / scale
    _clamp_camera_offset()
    queue_redraw()


func _handle_zoom_control_tap(screen_point: Vector2) -> bool:
    if _zoom_in_button_rect().has_point(screen_point):
        zoom_by(1.35, size * 0.5)
        return true
    if _zoom_out_button_rect().has_point(screen_point):
        zoom_by(1.0 / 1.35, size * 0.5)
        return true
    if _zoom_badge_rect().has_point(screen_point):
        reset_view()
        return true
    return false


func _handle_map_tap(screen_point: Vector2) -> void:
    if _handle_zoom_control_tap(screen_point):
        return

    var map_point := _screen_to_map(screen_point)

    if show_unit_markers:
        for index in range(_armies.size() - 1, -1, -1):
            var unit: Dictionary = _armies[index]
            if bool(unit.get("destroyed", false)):
                continue
            var unit_position: Vector2 = unit.get("position", Vector2.ZERO)
            if _map_to_screen(unit_position).distance_to(screen_point) <= 21.0:
                unit_selected.emit(str(unit.get("id", "")))
                return

        for force in _fleets:
            if not force is Dictionary or bool(force.get("destroyed", false)):
                continue
            var fleet_position: Vector2 = force.get("position", Vector2.ZERO)
            if _map_to_screen(fleet_position).distance_to(screen_point) <= 16.0:
                special_force_selected.emit("naval", str(force.get("id", "")))
                return

        for force in _air_wings:
            if not force is Dictionary or bool(force.get("destroyed", false)):
                continue
            var air_position: Vector2 = force.get("position", Vector2.ZERO)
            if _map_to_screen(air_position).distance_to(screen_point) <= 16.0:
                special_force_selected.emit("air", str(force.get("id", "")))
                return

    if not selected_unit_id.is_empty():
        map_tapped.emit(map_point)
        return
    if not selected_force_id.is_empty():
        special_force_destination_tapped.emit(map_point)
        return

    for index in range(_cached_province_geometry.size() - 1, -1, -1):
        var province_data: Dictionary = _cached_province_geometry[index]
        var province_id := str(province_data.get("id", ""))
        var bounds: Rect2 = province_data.get("bounds", Rect2())
        var polygon: PackedVector2Array = province_data.get("polygon", PackedVector2Array())
        if province_id.is_empty() or polygon.size() < 3 or not bounds.has_point(map_point):
            continue
        if Geometry2D.is_point_in_polygon(map_point, polygon):
            selected_province_id = province_id
            province_selected.emit(province_id)
            queue_redraw()
            return

    # Small countries are tested first; their polygons are drawn after large ones.
    for index in range(_countries.size() - 1, -1, -1):
        var country: Dictionary = _countries[index]
        var country_id := str(country.get("id", ""))
        var country_shape: Dictionary = _country_shape_lookup.get(country_id, {})
        if not country_id.is_empty() and _country_contains(map_point, country_shape):
            selected_country_id = country_id
            country_selected.emit(country_id)
            queue_redraw()
            return

    map_tapped.emit(map_point)
