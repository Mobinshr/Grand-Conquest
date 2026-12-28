extends Control

const WorldMap = preload("res://scripts/world_map.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const ArmyManager = preload("res://scripts/army_manager.gd")
const CombatManager = preload("res://scripts/combat_manager.gd")
const ProvinceManager = preload("res://scripts/province_manager.gd")
const AIManager = preload("res://scripts/ai_manager.gd")
const EconomyManager = preload("res://scripts/economy_manager.gd")
const LogisticsManager = preload("res://scripts/logistics_manager.gd")
const AirNavalManager = preload("res://scripts/air_naval_manager.gd")
const DiplomacyManager = preload("res://scripts/diplomacy_manager.gd")
const SaveManager = preload("res://scripts/save_manager.gd")
const GameSettings = preload("res://scripts/game_settings.gd")

const MONTH_NAMES: Array[String] = [
    "", "ژانویه", "فوریه", "مارس", "آوریل", "مه", "ژوئن",
    "ژوئیه", "اوت", "سپتامبر", "اکتبر", "نوامبر", "دسامبر"
]

const VERSION_TEXT := "۱.۱.۵"

var _countries: Array = []
var _country_by_id: Dictionary = {}
var _selected_country_id: String = "GER"
var _clock
var _army_manager
var _combat_manager
var _province_manager
var _ai_manager
var _economy_manager
var _logistics_manager
var _air_naval_manager
var _diplomacy_manager
var _save_manager
var _game_settings
var _autosave_day_counter: int = 0
var _world_check_elapsed: float = 0.0
const WORLD_CHECK_INTERVAL: float = 0.12
var _world_map
var _fps_panel: PanelContainer
var _fps_label: Label
var _fps_refresh_elapsed: float = 0.0

var _date_label: Label
var _speed_label: Label
var _country_name_label: Label
var _capital_label: Label
var _economy_label: Label
var _diplomacy_label: Label
var _province_name_label: Label
var _province_control_label: Label
var _army_name_label: Label
var _army_details_label: Label
var _command_label: Label
var _battle_log_label: Label

var _country_panel: PanelContainer
var _country_picker_button: Button
var _diplomacy_improve_button: Button
var _diplomacy_war_button: Button
var _save_button: Button
var _load_button: Button
var _speed_buttons: Array[Button] = []
var _army_status_label: Label
var _army_strength_bar: ProgressBar
var _army_supply_bar: ProgressBar
var _army_strength_value_label: Label
var _army_supply_value_label: Label
var _army_supply_row: HBoxContainer


static func is_player_controlled_country(country_id: String, player_country_id: String) -> bool:
    return (
        not country_id.is_empty()
        and not player_country_id.is_empty()
        and country_id == player_country_id
    )


func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var launch_with_save := bool(get_tree().root.get_meta("grand_conquest_continue", false))
    if get_tree().root.has_meta("grand_conquest_continue"):
        get_tree().root.remove_meta("grand_conquest_continue")
    _game_settings = GameSettings.new()
    _load_country_data()

    _clock = GameClock.new()
    _save_manager = SaveManager.new()
    _army_manager = ArmyManager.new()
    _combat_manager = CombatManager.new(_countries, _army_manager.armies)
    _diplomacy_manager = DiplomacyManager.new(
        _countries,
        Callable(_combat_manager, "is_at_war"),
        Callable(_combat_manager, "set_country_war_state")
    )
    _army_manager.set_player_country_id(_diplomacy_manager.player_country_id)
    _province_manager = ProvinceManager.new(
        _countries,
        _army_manager.armies,
        Callable(_combat_manager, "is_at_war")
    )
    _ai_manager = AIManager.new(
        _army_manager.armies,
        Callable(_combat_manager, "is_at_war"),
        Callable(_province_manager, "get_movement_route")
    )
    _economy_manager = EconomyManager.new(_countries)
    _logistics_manager = LogisticsManager.new(
        _army_manager.armies,
        _economy_manager,
        _province_manager
    )
    _air_naval_manager = AirNavalManager.new(
        Callable(_combat_manager, "is_at_war")
    )
    _air_naval_manager.set_player_country_id(_diplomacy_manager.player_country_id)

    _province_manager.provinces_changed.connect(_on_provinces_changed)
    _province_manager.province_captured.connect(_on_province_captured)
    _clock.date_changed.connect(_on_date_changed)
    _clock.date_changed.connect(_diplomacy_manager.advance_day)
    _clock.date_changed.connect(_economy_manager.advance_day)
    _clock.date_changed.connect(_logistics_manager.advance_day)
    _clock.date_changed.connect(_combat_manager.advance_day)
    _clock.date_changed.connect(_ai_manager.advance_day)
    _economy_manager.economy_changed.connect(_on_economy_changed)
    _logistics_manager.logistics_updated.connect(_on_logistics_updated)
    _air_naval_manager.forces_changed.connect(_on_air_naval_forces_changed)
    _air_naval_manager.operation_event.connect(_on_air_naval_event)
    _clock.date_changed.connect(_air_naval_manager.advance_day)
    _clock.date_changed.connect(_on_autosave_day_changed)
    _diplomacy_manager.diplomacy_changed.connect(_on_diplomacy_changed)
    _diplomacy_manager.diplomacy_event.connect(_on_diplomacy_event)
    _army_manager.armies_changed.connect(_on_armies_changed)
    _combat_manager.combat_event.connect(_on_combat_event)
    _combat_manager.country_captured.connect(_on_country_captured)

    _build_interface()
    _build_fps_counter()
    _on_date_changed(_clock.day, _clock.month, _clock.year)
    _select_country(_selected_country_id)
    _update_army_panel()
    _on_speed_pressed(int(_game_settings.get_value("default_speed", 0)))
    _refresh_save_buttons()
    if launch_with_save:
        _on_load_game_pressed()


func _process(delta: float) -> void:
    _clock.tick(delta)
    var game_delta := delta * float(_clock.speed)
    _army_manager.tick(game_delta)
    _air_naval_manager.tick(game_delta)

    # Combat proximity and province capture checks do not need to run at display
    # refresh rate. A short fixed interval keeps tactical responses immediate
    # while avoiding repeated polygon and unit-pair scans every rendered frame.
    _world_check_elapsed += delta
    if _world_check_elapsed >= WORLD_CHECK_INTERVAL:
        _world_check_elapsed = 0.0
        _combat_manager.check_for_battles()
        _province_manager.check_captures()
        _combat_manager.check_conquests()

    if is_instance_valid(_fps_panel) and _fps_panel.visible:
        _fps_refresh_elapsed += delta
        if _fps_refresh_elapsed >= 0.25:
            _fps_refresh_elapsed = 0.0
            var current_fps := Engine.get_frames_per_second()
            _fps_label.text = "FPS: %d" % current_fps
            var fps_color := Color("#82d6a5")
            if current_fps < 30:
                fps_color = Color("#ef8f83")
            elif current_fps < 50:
                fps_color = Color("#f0c77b")
            _fps_label.add_theme_color_override("font_color", fps_color)


func _build_fps_counter() -> void:
    _fps_panel = PanelContainer.new()
    _fps_panel.name = "FPSCounter"
    _fps_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _fps_panel.anchor_left = 1.0
    _fps_panel.anchor_right = 1.0
    _fps_panel.offset_left = -112.0
    _fps_panel.offset_right = -12.0
    _fps_panel.offset_top = 82.0
    _fps_panel.offset_bottom = 116.0
    _fps_panel.z_index = 50
    _fps_panel.visible = bool(_game_settings.get_value("show_fps", true))
    var style := StyleBoxFlat.new()
    style.bg_color = Color("#071522", 0.92)
    style.border_color = Color("#6f899d", 0.72)
    style.set_border_width_all(1)
    style.set_corner_radius_all(7)
    style.content_margin_left = 9.0
    style.content_margin_right = 9.0
    style.content_margin_top = 4.0
    style.content_margin_bottom = 4.0
    _fps_panel.add_theme_stylebox_override("panel", style)
    add_child(_fps_panel)

    _fps_label = Label.new()
    _fps_label.text = "FPS: --"
    _fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _fps_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _fps_label.add_theme_font_size_override("font_size", 14)
    _fps_label.add_theme_color_override("font_color", Color("#82d6a5"))
    _fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _fps_panel.add_child(_fps_label)


func _load_country_data() -> void:
    var seed_file := FileAccess.open("res://data/countries.json", FileAccess.READ)
    if seed_file == null:
        push_error("Could not open data/countries.json")
        return

    var seed_parsed = JSON.parse_string(seed_file.get_as_text())
    if not seed_parsed is Dictionary:
        push_error("Country seed data JSON is invalid.")
        return

    var seed_by_id: Dictionary = {}
    for seed_country in seed_parsed.get("countries", []):
        if seed_country is Dictionary:
            seed_by_id[str(seed_country.get("id", ""))] = seed_country

    var historical_file := FileAccess.open("res://data/world_1939.json", FileAccess.READ)
    if historical_file == null:
        push_error("Historical map is missing. Run tools/build_historical_map.py before launching.")
        _countries = seed_parsed.get("countries", [])
    else:
        var historical_data = JSON.parse_string(historical_file.get_as_text())
        if not historical_data is Dictionary or not historical_data.has("countries"):
            push_error("Historical map JSON is invalid.")
            _countries = seed_parsed.get("countries", [])
        else:
            _countries.clear()
            _country_by_id.clear()
            for source_country in historical_data.get("countries", []):
                if not source_country is Dictionary:
                    continue
                var country: Dictionary = source_country.duplicate(true)
                var country_id := str(country.get("id", ""))
                var seed: Dictionary = seed_by_id.get(country_id, {})
                country["name"] = str(seed.get("name", country.get("name", country_id)))
                country["short"] = str(seed.get("short", country.get("short", country["name"])))
                country["capital"] = str(seed.get("capital", country.get("capital", "")))
                if seed.has("color"):
                    country["color"] = str(seed["color"])
                _countries.append(country)
                _country_by_id[country_id] = country

            # Keep key scenario actors even if a source alias changes later.
            for country_id in ["GER", "POL", "GBR", "FRA", "SOV"]:
                if _country_by_id.has(country_id):
                    continue
                if seed_by_id.has(country_id):
                    var fallback: Dictionary = seed_by_id[country_id].duplicate(true)
                    fallback["polygons"] = []
                    _countries.append(fallback)
                    _country_by_id[country_id] = fallback

    _country_by_id.clear()
    for country in _countries:
        _country_by_id[str(country.get("id", ""))] = country

func _build_interface() -> void:
    var background := ColorRect.new()
    background.color = Color("#071321")
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(background)

    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 12)
    margin.add_theme_constant_override("margin_top", 9)
    margin.add_theme_constant_override("margin_right", 12)
    margin.add_theme_constant_override("margin_bottom", 7)
    add_child(margin)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 6)
    margin.add_child(layout)

    _build_header(layout)
    _build_map(layout)
    _build_country_picker(layout)
    _build_bottom_dock(layout)
    _build_status(layout)


func _build_header(parent: VBoxContainer) -> void:
    var panel := _make_panel(Color("#12263a"), Color("#3d5d78"))
    panel.custom_minimum_size = Vector2(0, 62)
    parent.add_child(panel)

    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 9)
    panel.add_child(row)

    var speed_box := HBoxContainer.new()
    speed_box.add_theme_constant_override("separation", 4)
    row.add_child(speed_box)

    _speed_label = _make_label("متوقف", 10, Color("#a9bdce"))
    _speed_label.custom_minimum_size = Vector2(48, 0)
    _speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    speed_box.add_child(_speed_label)

    var speed_options: Array = [
        {"label": "Ⅱ", "speed": 0},
        {"label": "۱×", "speed": 1},
        {"label": "۲×", "speed": 2},
        {"label": "۴×", "speed": 4},
        {"label": "۸×", "speed": 8}
    ]
    for option in speed_options:
        var button := _make_button(str(option["label"]), Vector2(37, 34))
        button.toggle_mode = true
        button.pressed.connect(_on_speed_pressed.bind(int(option["speed"])))
        speed_box.add_child(button)
        _speed_buttons.append(button)

    _date_label = _make_label("", 16, Color("#f4d79a"))
    _date_label.custom_minimum_size = Vector2(170, 0)
    _date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    row.add_child(_date_label)

    var spacer := Control.new()
    spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(spacer)

    var title_box := VBoxContainer.new()
    title_box.alignment = BoxContainer.ALIGNMENT_CENTER
    title_box.add_theme_constant_override("separation", 0)
    title_box.custom_minimum_size = Vector2(185, 0)
    row.add_child(title_box)

    var title := _make_label("GRAND CONQUEST", 18, Color("#f5f7fa"))
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    title_box.add_child(title)

    var subtitle := _make_label("جنگ جهانی دوم  •  سناریوی ۱۹۳۹", 10, Color("#a8bdce"))
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    title_box.add_child(subtitle)


func _build_map(parent: VBoxContainer) -> void:
    var map_frame := PanelContainer.new()
    map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
    map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    map_frame.custom_minimum_size = Vector2(0, 350)
    map_frame.add_theme_stylebox_override(
        "panel",
        _panel_style(Color("#0c1724"), Color("#334b60"))
    )
    parent.add_child(map_frame)

    var map_host := Control.new()
    map_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    map_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
    map_frame.add_child(map_host)

    _world_map = WorldMap.new()
    _world_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _world_map.set_countries(_countries)
    _world_map.set_display_options(_game_settings.get_all())
    _world_map.set_country_controllers(_combat_manager.get_country_controllers())
    _world_map.set_provinces(
        _province_manager.provinces,
        _province_manager.get_controllers(),
        _province_manager.get_frontlines()
    )
    _world_map.set_armies(_army_manager.armies, _army_manager.selected_id)
    _world_map.set_air_naval_forces(
        _air_naval_manager.air_wings,
        _air_naval_manager.fleets,
        _air_naval_manager.selected_type,
        _air_naval_manager.selected_id
    )
    _world_map.country_selected.connect(_select_country)
    _world_map.unit_selected.connect(_on_unit_selected)
    _world_map.map_tapped.connect(_on_map_tapped)
    _world_map.province_selected.connect(_on_province_selected)
    _world_map.special_force_selected.connect(_on_special_force_selected)
    _world_map.special_force_destination_tapped.connect(_on_special_force_destination_tapped)
    map_host.add_child(_world_map)


func _build_country_picker(parent: VBoxContainer) -> void:
    _country_panel = _make_panel(Color("#11253a"), Color("#466681"))
    _country_panel.custom_minimum_size = Vector2(0, 54)
    _country_panel.visible = false
    parent.add_child(_country_panel)

    var scroll := ScrollContainer.new()
    scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
    scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _country_panel.add_child(scroll)

    var country_buttons := HBoxContainer.new()
    country_buttons.size_flags_vertical = Control.SIZE_EXPAND_FILL
    country_buttons.add_theme_constant_override("separation", 5)
    scroll.add_child(country_buttons)

    for country in _countries:
        var country_id := str(country.get("id", ""))
        var country_name := str(country.get("short", country.get("name", "")))
        var button := _make_button(country_name, Vector2(82, 36))
        button.pressed.connect(_on_country_button_pressed.bind(country_id))
        country_buttons.add_child(button)


func _build_bottom_dock(parent: VBoxContainer) -> void:
    var panel := _make_panel(Color("#102337"), Color("#486782"))
    panel.custom_minimum_size = Vector2(0, 142)
    parent.add_child(panel)

    var outer := VBoxContainer.new()
    outer.add_theme_constant_override("separation", 5)
    panel.add_child(outer)

    var main_row := HBoxContainer.new()
    main_row.add_theme_constant_override("separation", 8)
    main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
    outer.add_child(main_row)

    # Country intelligence card
    var country_card := _make_panel(Color("#0d2032"), Color("#35536c"))
    country_card.custom_minimum_size = Vector2(218, 0)
    main_row.add_child(country_card)

    var country_box := VBoxContainer.new()
    country_box.add_theme_constant_override("separation", 1)
    country_card.add_child(country_box)

    var country_caption := _make_label("اطلاعات کشور", 9, Color("#d6b77d"))
    country_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    country_box.add_child(country_caption)

    _country_name_label = _make_label("—", 16, Color("#f0f3f6"))
    _country_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    country_box.add_child(_country_name_label)

    _capital_label = _make_label("پایتخت: —", 9, Color("#c1d0dc"))
    _capital_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    country_box.add_child(_capital_label)

    _economy_label = _make_label("آذوقه —  •  سوخت —  •  نیروی انسانی —", 8, Color("#9fc4ac"))
    _economy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    country_box.add_child(_economy_label)

    _diplomacy_label = _make_label("رابطهٔ دیپلماتیک: —", 8, Color("#b7c5d6"))
    _diplomacy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    country_box.add_child(_diplomacy_label)

    var divider := VSeparator.new()
    main_row.add_child(divider)

    # Selected unit card with at-a-glance combat and supply indicators
    var army_card := _make_panel(Color("#0d2032"), Color("#35536c"))
    army_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    main_row.add_child(army_card)

    var army_box := VBoxContainer.new()
    army_box.add_theme_constant_override("separation", 2)
    army_card.add_child(army_box)

    var army_header := HBoxContainer.new()
    army_header.add_theme_constant_override("separation", 7)
    army_box.add_child(army_header)

    _army_name_label = _make_label("هیچ یگانی انتخاب نشده", 12, Color("#f0dfbd"))
    _army_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _army_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    army_header.add_child(_army_name_label)

    _army_status_label = _make_label("بدون یگان", 8, Color("#9eb2c2"))
    _army_status_label.custom_minimum_size = Vector2(72, 0)
    _army_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    army_header.add_child(_army_status_label)

    _army_details_label = _make_label("برای انتخاب یگان، نشان آن را روی نقشه لمس کنید", 9, Color("#a9bdce"))
    _army_details_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    army_box.add_child(_army_details_label)

    var strength_row := HBoxContainer.new()
    strength_row.add_theme_constant_override("separation", 6)
    army_box.add_child(strength_row)

    var strength_caption := _make_label("قدرت", 8, Color("#a9bdce"))
    strength_caption.custom_minimum_size = Vector2(36, 0)
    strength_row.add_child(strength_caption)

    _army_strength_bar = _make_progress_bar(Color("#d1ac6e"))
    strength_row.add_child(_army_strength_bar)

    _army_strength_value_label = _make_label("—", 8, Color("#e6d3ad"))
    _army_strength_value_label.custom_minimum_size = Vector2(48, 0)
    _army_strength_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
    strength_row.add_child(_army_strength_value_label)

    _army_supply_row = HBoxContainer.new()
    _army_supply_row.add_theme_constant_override("separation", 6)
    army_box.add_child(_army_supply_row)

    var supply_caption := _make_label("تدارکات", 8, Color("#a9bdce"))
    supply_caption.custom_minimum_size = Vector2(36, 0)
    _army_supply_row.add_child(supply_caption)

    _army_supply_bar = _make_progress_bar(Color("#69b9a2"))
    _army_supply_row.add_child(_army_supply_bar)

    _army_supply_value_label = _make_label("—", 8, Color("#a8d7c6"))
    _army_supply_value_label.custom_minimum_size = Vector2(48, 0)
    _army_supply_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
    _army_supply_row.add_child(_army_supply_value_label)

    # Operations are grouped into two short rows to avoid one crowded toolbar.
    var action_card := _make_panel(Color("#0d2032"), Color("#35536c"))
    action_card.custom_minimum_size = Vector2(360, 0)
    main_row.add_child(action_card)

    var action_column := VBoxContainer.new()
    action_column.add_theme_constant_override("separation", 4)
    action_card.add_child(action_column)

    var action_row_primary := HBoxContainer.new()
    action_row_primary.add_theme_constant_override("separation", 3)
    action_column.add_child(action_row_primary)

    _country_picker_button = _make_button("کشورها", Vector2(62, 32))
    _country_picker_button.toggle_mode = true
    _country_picker_button.pressed.connect(_toggle_country_picker)
    action_row_primary.add_child(_country_picker_button)

    _diplomacy_improve_button = _make_button("بهبود رابطه", Vector2(82, 32))
    _diplomacy_improve_button.pressed.connect(_on_improve_relations_pressed)
    action_row_primary.add_child(_diplomacy_improve_button)

    _diplomacy_war_button = _make_button("اعلان جنگ", Vector2(76, 32))
    _diplomacy_war_button.pressed.connect(_on_toggle_diplomacy_pressed)
    action_row_primary.add_child(_diplomacy_war_button)

    _save_button = _make_button("ذخیره", Vector2(50, 32))
    _save_button.pressed.connect(_on_save_game_pressed)
    action_row_primary.add_child(_save_button)

    _load_button = _make_button("بارگذاری", Vector2(58, 32))
    _load_button.pressed.connect(_on_load_game_pressed)
    action_row_primary.add_child(_load_button)

    var action_row_map := HBoxContainer.new()
    action_row_map.add_theme_constant_override("separation", 4)
    action_column.add_child(action_row_map)

    var clear_button := _make_button("لغو انتخاب", Vector2(76, 32))
    clear_button.pressed.connect(_clear_unit_selection)
    action_row_map.add_child(clear_button)

    var zoom_in := _make_button("+", Vector2(34, 32))
    zoom_in.pressed.connect(func(): _world_map.zoom_by(1.2))
    action_row_map.add_child(zoom_in)

    var zoom_out := _make_button("−", Vector2(34, 32))
    zoom_out.pressed.connect(func(): _world_map.zoom_by(0.83))
    action_row_map.add_child(zoom_out)

    var reset := _make_button("مرکز نقشه", Vector2(76, 32))
    reset.pressed.connect(_world_map.reset_view)
    action_row_map.add_child(reset)

    var main_menu_button := _make_button("منوی اصلی", Vector2(78, 32))
    main_menu_button.pressed.connect(_return_to_main_menu)
    action_row_map.add_child(main_menu_button)

    var status_row := HBoxContainer.new()
    status_row.add_theme_constant_override("separation", 10)
    outer.add_child(status_row)

    _province_name_label = _make_label("استان: —", 9, Color("#c4d2dd"))
    _province_name_label.custom_minimum_size = Vector2(110, 0)
    status_row.add_child(_province_name_label)

    _province_control_label = _make_label("کنترل‌کننده: —", 9, Color("#a8bdce"))
    _province_control_label.custom_minimum_size = Vector2(130, 0)
    status_row.add_child(_province_control_label)

    _command_label = _make_label("برای بررسی نقشه یک کشور، استان یا یگان را انتخاب کنید.", 9, Color("#e0c58f"))
    _command_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _command_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    status_row.add_child(_command_label)

    _battle_log_label = _make_label("جنگ فعال: آلمان – لهستان", 9, Color("#e4a18e"))
    _battle_log_label.custom_minimum_size = Vector2(205, 0)
    _battle_log_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _battle_log_label.visible = bool(_game_settings.get_value("battle_notifications", true))
    status_row.add_child(_battle_log_label)

func _build_status(parent: VBoxContainer) -> void:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 8)
    parent.add_child(row)

    var status := _make_label(
        "نسخهٔ " + VERSION_TEXT + "  •  نقشهٔ تاریخی جهان؛ مناطق عملیاتی اروپا آزمایشی هستند",
        8,
        Color("#8198ab")
    )
    status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(status)

    row.add_child(_make_label("MOBINSHR", 8, Color("#71869a")))


func _toggle_country_picker() -> void:
    _country_panel.visible = not _country_panel.visible
    _country_picker_button.button_pressed = _country_panel.visible
    if _country_panel.visible:
        _country_picker_button.text = "بستن"
    else:
        _country_picker_button.text = "کشورها"


# ---------------------------------------------------------------------------
# Selection and game actions
# ---------------------------------------------------------------------------

func _select_country(country_id: String) -> void:
    if not _country_by_id.has(country_id):
        return

    _selected_country_id = country_id
    var country: Dictionary = _country_by_id[country_id]
    _country_name_label.text = str(country.get("name", "—"))
    _capital_label.text = "پایتخت: " + str(country.get("capital", "—"))
    _update_economy_panel()
    _update_diplomacy_panel()
    if is_instance_valid(_world_map):
        _world_map.set_selected_country(country_id)


func _on_country_button_pressed(country_id: String) -> void:
    _clear_unit_selection()
    _air_naval_manager.clear_selection()
    _country_panel.visible = false
    _country_picker_button.button_pressed = false
    _country_picker_button.text = "کشورها"
    _select_country(country_id)


func _on_unit_selected(unit_id: String) -> void:
    _air_naval_manager.clear_selection()
    _army_manager.select_unit(unit_id)
    var unit: Dictionary = _army_manager.get_selected_unit()
    if not unit.is_empty():
        var unit_country_id := str(unit.get("country_id", ""))
        _select_country(unit_country_id)
        if not is_player_controlled_country(unit_country_id, _diplomacy_manager.player_country_id):
            _command_label.text = "این یگان تحت فرمان شما نیست؛ فقط می‌توانید وضعیت آن را مشاهده کنید."
        elif bool(unit.get("in_battle", false)):
            _command_label.text = "این یگان در نبرد است و تا پایان درگیری حرکت نمی‌کند."
        else:
            _command_label.text = "یگان انتخاب شد؛ برای صدور فرمان، مقصد را روی نقشه لمس کنید."


func _on_special_force_selected(force_type: String, force_id: String) -> void:
    _army_manager.clear_selection()
    if not _air_naval_manager.select_force(force_type, force_id):
        return
    var force: Dictionary = _air_naval_manager.get_selected_force()
    if force.is_empty():
        return
    var force_country_id := str(force.get("country_id", ""))
    _select_country(force_country_id)
    _update_special_force_panel()
    if not is_player_controlled_country(force_country_id, _diplomacy_manager.player_country_id):
        _command_label.text = "این نیرو تحت فرمان شما نیست؛ فقط می‌توانید وضعیت آن را مشاهده کنید."
    else:
        _command_label.text = "یگان انتخاب شد؛ برای اجرای مأموریت گشت، مقصد را روی نقشه لمس کنید."


func _on_special_force_destination_tapped(map_position: Vector2) -> void:
    var force: Dictionary = _air_naval_manager.get_selected_force()
    if force.is_empty():
        _command_label.text = "ابتدا یک یگان هوایی یا دریایی را انتخاب کنید."
        return
    if not is_player_controlled_country(
        str(force.get("country_id", "")),
        _diplomacy_manager.player_country_id
    ):
        _command_label.text = "این نیرو تحت فرمان شما نیست؛ فقط می‌توانید وضعیت آن را مشاهده کنید."
        return

    var destination := Vector2(
        clampf(map_position.x, 0.0, 1000.0),
        clampf(map_position.y, 0.0, 500.0)
    )
    if _air_naval_manager.issue_order(destination):
        var force_type: String = _air_naval_manager.selected_type
        _command_label.text = "مأموریت گشت هوایی ثبت شد." if force_type == "air" else "ناوگان به مقصد دریایی حرکت می‌کند."
    else:
        _command_label.text = "مقصد مأموریت باید از موقعیت فعلی فاصله داشته باشد."


func _on_air_naval_forces_changed(
    air_wings: Array,
    fleets: Array,
    selected_type: String,
    selected_id: String
) -> void:
    if is_instance_valid(_world_map):
        _world_map.set_air_naval_forces(
            air_wings,
            fleets,
            selected_type,
            selected_id
        )
    if not selected_id.is_empty():
        _update_special_force_panel()


func _update_special_force_panel() -> void:
    var force: Dictionary = _air_naval_manager.get_selected_force()
    if force.is_empty():
        return

    var force_type: String = _air_naval_manager.selected_type
    _army_name_label.text = str(force.get("name", "یگان"))
    var quantity := int(force.get("aircraft", 0)) if force_type == "air" else int(force.get("ships", 0))
    var quantity_label := "هواپیما" if force_type == "air" else "شناور"
    var strength := int(force.get("strength", 0))
    var mission := "در حال حرکت" if bool(force.get("moving", false)) else (
        "گشت فعال" if str(force.get("mission", "reserve")) != "reserve" else "ذخیره"
    )

    _army_details_label.text = "%s %s  •  توان رزمی %s" % [
        _to_persian_digits(str(quantity)),
        quantity_label,
        _to_persian_digits(str(strength))
    ]
    _army_status_label.text = mission
    _army_status_label.add_theme_color_override(
        "font_color",
        Color("#e1c17d") if bool(force.get("moving", false)) else Color("#8fc8b5")
    )
    _army_strength_bar.value = clampf(float(strength) / 1200.0 * 100.0, 0.0, 100.0)
    _army_strength_value_label.text = _to_persian_digits(str(strength))
    _army_supply_row.visible = false

func _on_air_naval_event(message: String) -> void:
    if bool(_game_settings.get_value("battle_notifications", true)):
        _battle_log_label.text = message


func _on_map_tapped(map_position: Vector2) -> void:
    if _army_manager.selected_id.is_empty():
        _command_label.text = "ابتدا یک یگان را از روی نقشه انتخاب کنید."
        return

    var selected_unit: Dictionary = _army_manager.get_selected_unit()
    if selected_unit.is_empty():
        _command_label.text = "یگان انتخاب‌شده در دسترس نیست."
        return
    if not is_player_controlled_country(
        str(selected_unit.get("country_id", "")),
        _diplomacy_manager.player_country_id
    ):
        _command_label.text = "این یگان تحت فرمان شما نیست؛ فقط می‌توانید وضعیت آن را مشاهده کنید."
        return
    if bool(selected_unit.get("in_battle", false)):
        _command_label.text = "این یگان درگیر نبرد است و فعلاً فرمان حرکت نمی‌پذیرد."
        return

    var destination := Vector2(
        clampf(map_position.x, 0.0, 1000.0),
        clampf(map_position.y, 0.0, 500.0)
    )
    var route: Array = _province_manager.get_movement_route(
        selected_unit.get("position", Vector2.ZERO),
        destination,
        str(selected_unit.get("country_id", ""))
    )
    if route.is_empty():
        _command_label.text = "مسیر زمینی متصل پیدا نشد؛ مقصد را داخل یکی از مناطق عملیاتی انتخاب کنید."
    elif not _army_manager.issue_move(destination, route):
        _command_label.text = "مقصد به موقعیت فعلی یگان بیش از حد نزدیک است."
    else:
        _command_label.text = "مسیر حرکت از مناطق متصل جبهه تعیین شد."


func _build_save_state() -> Dictionary:
    return {
        "clock": _clock.get_save_state(),
        "armies": _army_manager.get_save_state(),
        "combat": _combat_manager.get_save_state(),
        "provinces": _province_manager.get_save_state(),
        "economy": _economy_manager.get_save_state(),
        "ai": _ai_manager.get_save_state(),
        "air_naval": _air_naval_manager.get_save_state(),
        "diplomacy": _diplomacy_manager.get_save_state(),
        "selected_country_id": _selected_country_id
    }


func _on_autosave_day_changed(_day: int, _month: int, _year: int) -> void:
    if not bool(_game_settings.get_value("auto_save", true)):
        return
    _autosave_day_counter += 1
    var interval := int(_game_settings.get_value("auto_save_interval_days", 1))
    interval = interval if interval in [1, 3, 7] else 1
    if _autosave_day_counter < interval:
        return
    _autosave_day_counter = 0
    if _save_manager.save_game(_build_save_state()):
        _command_label.text = "ذخیرهٔ خودکار پس از %s روز بازی انجام شد." % _to_persian_digits(str(interval))


func _refresh_save_buttons() -> void:
    if is_instance_valid(_load_button):
        _load_button.disabled = not _save_manager.has_save()


func _on_save_game_pressed() -> void:
    if _save_manager.save_game(_build_save_state()):
        _command_label.text = "بازی با موفقیت در حافظهٔ دستگاه ذخیره شد."
    else:
        _command_label.text = "ذخیرهٔ بازی انجام نشد؛ فضای ذخیره‌سازی را بررسی کنید."
    _refresh_save_buttons()


func _on_load_game_pressed() -> void:
    var load_result: Dictionary = _save_manager.load_game()
    if not bool(load_result.get("ok", false)):
        _command_label.text = "بارگذاری ممکن نیست؛ فایل ذخیره وجود ندارد یا معتبر نیست."
        _refresh_save_buttons()
        return

    var state = load_result.get("state", {})
    var required_sections: Array[String] = [
        "clock",
        "armies",
        "combat",
        "provinces",
        "economy",
        "ai",
        "air_naval",
        "diplomacy"
    ]
    if not state is Dictionary:
        _command_label.text = "ساختار فایل ذخیره معتبر نیست."
        return
    for section in required_sections:
        if not state.get(section, null) is Dictionary:
            _command_label.text = "فایل ذخیره ناقص است؛ بازی تغییر نکرد."
            return

    var clock_preview = GameClock.new()
    if not clock_preview.load_save_state(state["clock"]):
        _command_label.text = "تاریخ یا سرعت ذخیره‌شده معتبر نیست؛ بازی تغییر نکرد."
        return

    if not _army_manager.load_save_state(state["armies"]):
        _command_label.text = "اطلاعات یگان‌ها قابل بازیابی نیست."
        return
    if not _combat_manager.load_save_state(state["combat"]):
        _command_label.text = "وضعیت جنگ‌ها قابل بازیابی نیست."
        return
    if not _province_manager.load_save_state(state["provinces"]):
        _command_label.text = "کنترل مناطق عملیاتی قابل بازیابی نیست."
        return
    if not _economy_manager.load_save_state(state["economy"]):
        _command_label.text = "ذخایر اقتصادی قابل بازیابی نیست."
        return
    if not _ai_manager.load_save_state(state["ai"]):
        _command_label.text = "وضعیت هوش مصنوعی قابل بازیابی نیست."
        return
    if not _diplomacy_manager.load_save_state(state["diplomacy"]):
        _command_label.text = "روابط دیپلماتیک قابل بازیابی نیست."
        return
    _army_manager.set_player_country_id(_diplomacy_manager.player_country_id)
    _air_naval_manager.set_player_country_id(_diplomacy_manager.player_country_id)
    if not _air_naval_manager.load_save_state(state["air_naval"]):
        _command_label.text = "وضعیت نیروهای هوایی و دریایی قابل بازیابی نیست."
        return
    if not _clock.load_save_state(state["clock"]):
        _command_label.text = "زمان بازی قابل بازیابی نیست."
        return

    var requested_country := str(state.get(
        "selected_country_id",
        _diplomacy_manager.player_country_id
    ))
    _selected_country_id = requested_country if _country_by_id.has(requested_country) else _diplomacy_manager.player_country_id

    _world_map.set_country_controllers(_combat_manager.get_country_controllers())
    _on_provinces_changed(
        _province_manager.provinces,
        _province_manager.get_controllers()
    )
    _on_armies_changed(_army_manager.armies, _army_manager.selected_id)
    _on_air_naval_forces_changed(
        _air_naval_manager.air_wings,
        _air_naval_manager.fleets,
        _air_naval_manager.selected_type,
        _air_naval_manager.selected_id
    )
    _select_country(_selected_country_id)
    _on_date_changed(_clock.day, _clock.month, _clock.year)
    _on_speed_pressed(_clock.speed)
    _update_army_panel()
    _command_label.text = "بازی از فایل ذخیره با موفقیت بارگذاری شد."
    _refresh_save_buttons()


func _update_diplomacy_panel() -> void:
    if _diplomacy_manager == null or not is_instance_valid(_diplomacy_label):
        return

    var player_country: String = _diplomacy_manager.player_country_id
    var target_country: String = _selected_country_id
    var is_player_country := player_country == target_country
    var at_war: bool = _diplomacy_manager.is_at_war(player_country, target_country)
    var truce_days: int = _diplomacy_manager.get_truce_days(player_country, target_country)

    _diplomacy_label.text = _to_persian_digits(
        _diplomacy_manager.get_status_summary(player_country, target_country)
    )
    _diplomacy_improve_button.disabled = is_player_country or at_war
    _diplomacy_war_button.disabled = is_player_country or (not at_war and truce_days > 0)
    _diplomacy_war_button.text = "پیشنهاد صلح" if at_war else "اعلان جنگ"


func _on_improve_relations_pressed() -> void:
    if _diplomacy_manager.improve_relations(
        _diplomacy_manager.player_country_id,
        _selected_country_id
    ):
        _command_label.text = "روابط دیپلماتیک ۱۰ امتیاز بهتر شد."
    else:
        _command_label.text = "در وضعیت فعلی امکان بهبود روابط وجود ندارد."


func _on_toggle_diplomacy_pressed() -> void:
    var player_country: String = _diplomacy_manager.player_country_id
    var target_country := _selected_country_id
    if _diplomacy_manager.is_at_war(player_country, target_country):
        if _diplomacy_manager.offer_peace(player_country, target_country):
            _command_label.text = "آتش‌بس برقرار شد؛ تا پایان مهلت، اعلان جنگ دوباره ممکن نیست."
        else:
            _command_label.text = "پیشنهاد صلح پذیرفته نشد."
    else:
        if _diplomacy_manager.declare_war(player_country, target_country):
            _command_label.text = "اعلان جنگ ثبت شد."
        else:
            _command_label.text = "اعلان جنگ ممکن نیست؛ کشور یا وضعیت آتش‌بس را بررسی کنید."


func _on_diplomacy_changed(country_a: String, country_b: String, summary: String) -> void:
    var player_country: String = _diplomacy_manager.player_country_id
    var affects_selected_pair := (
        (country_a == player_country and country_b == _selected_country_id)
        or (country_b == player_country and country_a == _selected_country_id)
    )
    if affects_selected_pair:
        _update_diplomacy_panel()


func _on_diplomacy_event(message: String) -> void:
    if bool(_game_settings.get_value("battle_notifications", true)):
        _battle_log_label.text = message
    _on_provinces_changed(
        _province_manager.provinces,
        _province_manager.get_controllers()
    )


func _update_economy_panel() -> void:
    if _economy_manager == null or not is_instance_valid(_economy_label):
        return
    var summary: String = _economy_manager.get_country_summary(_selected_country_id)
    _economy_label.text = _to_persian_digits(summary)


func _on_economy_changed(country_id: String, _stockpiles: Dictionary) -> void:
    if country_id == _selected_country_id:
        _update_economy_panel()


func _on_logistics_updated(armies: Array) -> void:
    _on_armies_changed(armies, _army_manager.selected_id)


func _on_armies_changed(armies: Array, selected_id: String) -> void:
    if is_instance_valid(_world_map):
        _world_map.set_armies(armies, selected_id)
    _update_army_panel()


func _update_army_panel() -> void:
    var unit: Dictionary = _army_manager.get_selected_unit()
    if unit.is_empty():
        if not _army_manager.selected_id.is_empty():
            _army_manager.clear_selection()
            _army_name_label.text = "یگان انتخاب‌شده از بین رفت"
            _army_details_label.text = "این یگان در نبرد منهدم شده است"
            _army_status_label.text = "منهدم‌شده"
            _army_status_label.add_theme_color_override("font_color", Color("#e49b8e"))
            _army_strength_bar.value = 0.0
            _army_supply_bar.value = 0.0
            _army_strength_value_label.text = "۰"
            _army_supply_value_label.text = "۰٪"
            _army_supply_row.visible = true
            return
        _army_name_label.text = "هیچ یگانی انتخاب نشده"
        _army_details_label.text = "برای انتخاب یگان، نشان آن را روی نقشه لمس کنید"
        _army_status_label.text = "بدون یگان"
        _army_status_label.add_theme_color_override("font_color", Color("#9eb2c2"))
        _army_strength_bar.value = 0.0
        _army_supply_bar.value = 0.0
        _army_strength_value_label.text = "—"
        _army_supply_value_label.text = "—"
        _army_supply_row.visible = true
        return

    _army_name_label.text = str(unit.get("name", "یگان"))
    var strength := int(unit.get("strength", 0))
    var unit_country := str(unit.get("country_id", ""))
    var country_name := str(_country_by_id.get(unit_country, {}).get("name", unit_country))
    var status_text := "در نبرد" if bool(unit.get("in_battle", false)) else (
        "در حال حرکت" if bool(unit.get("moving", false)) else "منتظر فرمان"
    )
    var supply_percent := roundi(clampf(float(unit.get("supply_level", 1.0)), 0.0, 1.0) * 100.0)

    _army_details_label.text = "%s  •  %s نفر" % [
        country_name,
        _to_persian_digits(str(strength))
    ]
    _army_status_label.text = status_text
    var status_color := Color("#e49b8e") if bool(unit.get("in_battle", false)) else (
        Color("#e1c17d") if bool(unit.get("moving", false)) else Color("#8fc8b5")
    )
    _army_status_label.add_theme_color_override("font_color", status_color)

    _army_strength_bar.value = clampf(float(strength) / 15000.0 * 100.0, 0.0, 100.0)
    _army_strength_value_label.text = _to_persian_digits(str(strength))
    _army_supply_bar.value = float(supply_percent)
    _army_supply_value_label.text = "%s٪" % _to_persian_digits(str(supply_percent))
    _army_supply_row.visible = true

    if bool(unit.get("in_battle", false)):
        _command_label.text = "یگان درگیر نبرد است؛ نتیجه با گذر روزهای بازی مشخص می‌شود."
    elif bool(unit.get("moving", false)):
        _command_label.text = "یگان در مسیر مناطق عملیاتی به سمت مقصد حرکت می‌کند."

func _on_province_selected(province_id: String) -> void:
    var province: Dictionary = _province_manager.get_province(province_id)
    if province.is_empty():
        return

    var owner_id := str(province.get("country_id", ""))
    var controller_id: String = _province_manager.get_controller(province_id)
    var controller_name := str(_country_by_id.get(controller_id, {}).get("name", controller_id))

    _province_name_label.text = "استان: " + str(province.get("name", province_id))
    _province_control_label.text = "کنترل‌کننده: " + controller_name
    _world_map.set_selected_province(province_id)
    _select_country(owner_id)


func _on_provinces_changed(provinces: Array, controllers: Dictionary) -> void:
    if is_instance_valid(_world_map):
        _world_map.set_provinces(
            provinces,
            controllers,
            _province_manager.get_frontlines()
        )


func _on_province_captured(
    province_id: String,
    province_name: String,
    controller_id: String
) -> void:
    if bool(_game_settings.get_value("battle_notifications", true)):
        var controller_name := str(_country_by_id.get(controller_id, {}).get("name", controller_id))
        _battle_log_label.text = "استان %s به کنترل %s درآمد." % [
            province_name,
            controller_name
        ]
    _on_province_selected(province_id)
    _on_provinces_changed(
        _province_manager.provinces,
        _province_manager.get_controllers()
    )


func _on_combat_event(message: String) -> void:
    _on_armies_changed(_army_manager.armies, _army_manager.selected_id)
    if bool(_game_settings.get_value("battle_notifications", true)):
        _battle_log_label.text = message


func _on_country_captured(
    country_id: String,
    _controller_id: String,
    controllers: Dictionary
) -> void:
    _world_map.set_country_controllers(controllers)
    _select_country(country_id)


func _return_to_main_menu() -> void:
    if bool(_game_settings.get_value("confirm_return_to_menu", true)):
        var dialog := ConfirmationDialog.new()
        dialog.title = "بازگشت به منوی اصلی"
        dialog.dialog_text = "پیشرفت فعلی ذخیره شود و به منوی اصلی برگردید؟"
        dialog.confirmed.connect(_save_and_return_to_main_menu)
        dialog.canceled.connect(dialog.queue_free)
        dialog.confirmed.connect(dialog.queue_free)
        add_child(dialog)
        dialog.popup_centered()
        return
    _save_and_return_to_main_menu()


func _save_and_return_to_main_menu() -> void:
    if not _save_manager.save_game(_build_save_state()):
        _command_label.text = "ذخیرهٔ پیشرفت انجام نشد؛ بازگشت به منو لغو شد."
        return
    var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
    if error != OK:
        _command_label.text = "بازگشت به منوی اصلی انجام نشد."


func _clear_unit_selection() -> void:
    _army_manager.clear_selection()
    _air_naval_manager.clear_selection()


func _on_speed_pressed(speed: int) -> void:
    _clock.set_speed(speed)
    if speed == 0:
        _speed_label.text = "متوقف"
    else:
        _speed_label.text = "%s×" % _to_persian_digits(str(speed))

    var speeds: Array[int] = [0, 1, 2, 4, 8]
    for index in range(_speed_buttons.size()):
        _speed_buttons[index].button_pressed = speeds[index] == speed


func _on_date_changed(day: int, month: int, year: int) -> void:
    _date_label.text = "%s %s %s" % [
        _to_persian_digits(str(day)),
        MONTH_NAMES[clampi(month, 1, 12)],
        _to_persian_digits(str(year))
    ]
    _update_economy_panel()


# ---------------------------------------------------------------------------
# Theme helpers
# ---------------------------------------------------------------------------

func _make_label(value: String, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = value
    label.add_theme_font_size_override("font_size", font_size + 2)
    label.add_theme_color_override("font_color", color)
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.clip_text = true
    return label


func _make_button(value: String, minimum_size: Vector2) -> Button:
    var button := Button.new()
    button.text = value
    button.custom_minimum_size = minimum_size
    button.focus_mode = Control.FOCUS_NONE
    button.add_theme_font_size_override("font_size", 12)
    button.add_theme_color_override("font_color", Color("#e8f0f5"))
    button.add_theme_color_override("font_hover_color", Color("#ffffff"))
    button.add_theme_color_override("font_pressed_color", Color("#ffe2a2"))
    button.add_theme_color_override("font_disabled_color", Color("#72869a"))
    button.add_theme_stylebox_override(
        "normal",
        _button_style(Color("#1b354b"), Color("#3d5c74"))
    )
    button.add_theme_stylebox_override(
        "hover",
        _button_style(Color("#2a4b64"), Color("#7d9bb1"))
    )
    button.add_theme_stylebox_override(
        "pressed",
        _button_style(Color("#425f77"), Color("#f0c77b"))
    )
    button.add_theme_stylebox_override(
        "focus",
        _button_style(Color("#25445c"), Color("#7d9bb1"))
    )
    button.add_theme_stylebox_override(
        "disabled",
        _button_style(Color("#142638"), Color("#2a4053"))
    )
    return button


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(1)
    style.border_width_bottom = 2
    style.set_corner_radius_all(8)
    style.shadow_color = Color("#020812", 0.24)
    style.shadow_size = 3
    style.shadow_offset = Vector2(0.0, 1.0)
    style.content_margin_left = 8
    style.content_margin_right = 8
    style.content_margin_top = 5
    style.content_margin_bottom = 5
    return style


func _make_progress_bar(fill_color: Color) -> ProgressBar:
    var progress := ProgressBar.new()
    progress.min_value = 0.0
    progress.max_value = 100.0
    progress.value = 0.0
    progress.show_percentage = false
    progress.custom_minimum_size = Vector2(90, 8)
    progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL

    var track := StyleBoxFlat.new()
    track.bg_color = Color("#071522")
    track.set_corner_radius_all(4)
    progress.add_theme_stylebox_override("background", track)

    var fill := StyleBoxFlat.new()
    fill.bg_color = fill_color
    fill.set_corner_radius_all(4)
    progress.add_theme_stylebox_override("fill", fill)
    return progress


func _make_panel(background: Color, border: Color) -> PanelContainer:
    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel", _panel_style(background, border))
    return panel


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(1)
    style.border_width_bottom = 2
    style.set_corner_radius_all(11)
    style.shadow_color = Color("#020812", 0.34)
    style.shadow_size = 8
    style.shadow_offset = Vector2(0.0, 2.0)
    style.content_margin_left = 11
    style.content_margin_right = 11
    style.content_margin_top = 7
    style.content_margin_bottom = 7
    return style


func _to_persian_digits(value: String) -> String:
    var result := value
    var english_digits := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
    var persian_digits := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
    for index in range(10):
        result = result.replace(english_digits[index], persian_digits[index])
    return result

