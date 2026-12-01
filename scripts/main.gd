extends Control

const WorldMap = preload("res://scripts/world_map.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const ArmyManager = preload("res://scripts/army_manager.gd")
const CombatManager = preload("res://scripts/combat_manager.gd")
const ProvinceManager = preload("res://scripts/province_manager.gd")

const MONTH_NAMES: Array[String] = [
	"", "ژانویه", "فوریه", "مارس", "آوریل", "مه", "ژوئن",
	"ژوئیه", "اوت", "سپتامبر", "اکتبر", "نوامبر", "دسامبر"
]

var _countries: Array = []
var _country_by_id: Dictionary = {}
var _selected_country_id: String = "GER"
var _clock
var _army_manager
var _combat_manager
var _province_manager
var _world_map
var _date_label: Label
var _speed_label: Label
var _country_name_label: Label
var _capital_label: Label
var _province_name_label: Label
var _province_control_label: Label
var _army_name_label: Label
var _army_details_label: Label
var _command_label: Label
var _battle_log_label: Label
var _speed_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_country_data()
	_clock = GameClock.new()
	_army_manager = ArmyManager.new()
	_combat_manager = CombatManager.new(_countries, _army_manager.armies)
	_province_manager = ProvinceManager.new(_countries, _army_manager.armies, Callable(_combat_manager, "is_at_war"))
	_province_manager.provinces_changed.connect(_on_provinces_changed)
	_province_manager.province_captured.connect(_on_province_captured)
	_clock.date_changed.connect(_on_date_changed)
	_clock.date_changed.connect(_combat_manager.advance_day)
	_army_manager.armies_changed.connect(_on_armies_changed)
	_combat_manager.combat_event.connect(_on_combat_event)
	_combat_manager.country_captured.connect(_on_country_captured)
	_build_interface()
	_on_date_changed(_clock.day, _clock.month, _clock.year)
	_select_country(_selected_country_id)
	_update_army_panel()


func _process(delta: float) -> void:
	_clock.tick(delta)
	var game_delta := delta * float(_clock.speed)
	_army_manager.tick(game_delta)
	_combat_manager.check_for_battles()
	_province_manager.check_captures()
	_combat_manager.check_conquests()


func _load_country_data() -> void:
	var file := FileAccess.open("res://data/countries.json", FileAccess.READ)
	if file == null:
		push_error("Could not open data/countries.json")
		return

	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("Country data JSON is invalid.")
		return

	_countries = parsed.get("countries", [])
	for country in _countries:
		_country_by_id[str(country.get("id", ""))] = country


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = Color("#0b1420")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 9)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 7)
	margin.add_child(layout)

	_build_header(layout)
	_build_map(layout)
	_build_country_info(layout)
	_build_province_info(layout)
	_build_army_panel(layout)
	_build_country_strip(layout)
	_build_status(layout)


func _build_header(parent: VBoxContainer) -> void:
	var panel := _make_panel(Color("#172638"), Color("#30475b"))
	panel.custom_minimum_size = Vector2(0, 58)
	parent.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	panel.add_child(row)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_box)

	title_box.add_child(_make_label("GRAND CONQUEST", 18, Color("#f3f5f7")))
	title_box.add_child(_make_label("جنگ جهانی دوم  •  سناریوی ۱۹۳۹", 11, Color("#9fb3c5")))

	_date_label = _make_label("", 15, Color("#f0d7a1"))
	_date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_date_label)

	var speed_box := HBoxContainer.new()
	speed_box.add_theme_constant_override("separation", 4)
	row.add_child(speed_box)

	_speed_label = _make_label("متوقف", 11, Color("#9fb3c5"))
	speed_box.add_child(_speed_label)

	var speed_options: Array = [
		{"label":"Ⅱ", "speed":0},
		{"label":"۱×", "speed":1},
		{"label":"۲×", "speed":2},
		{"label":"۴×", "speed":4},
		{"label":"۸×", "speed":8}
	]
	for option in speed_options:
		var button := _make_button(str(option["label"]), Vector2(37, 34))
		button.toggle_mode = true
		button.pressed.connect(_on_speed_pressed.bind(int(option["speed"])))
		speed_box.add_child(button)
		_speed_buttons.append(button)


func _build_map(parent: VBoxContainer) -> void:
	var map_frame := PanelContainer.new()
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.custom_minimum_size = Vector2(0, 230)
	map_frame.add_theme_stylebox_override("panel", _panel_style(Color("#101b2a"), Color("#31485b")))
	parent.add_child(map_frame)

	_world_map = WorldMap.new()
	_world_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_world_map.set_countries(_countries)
	_world_map.set_country_controllers(_combat_manager.get_country_controllers())
	_world_map.set_provinces(_province_manager.provinces, _province_manager.get_controllers(), _province_manager.get_frontlines())
	_world_map.set_armies(_army_manager.armies, _army_manager.selected_id)
	_world_map.country_selected.connect(_select_country)
	_world_map.unit_selected.connect(_on_unit_selected)
	_world_map.map_tapped.connect(_on_map_tapped)
	_world_map.province_selected.connect(_on_province_selected)
	map_frame.add_child(_world_map)


func _build_country_info(parent: VBoxContainer) -> void:
	var panel := _make_panel(Color("#172638"), Color("#30475b"))
	panel.custom_minimum_size = Vector2(0, 55)
	parent.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var detail_box := VBoxContainer.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.add_theme_constant_override("separation", 1)
	row.add_child(detail_box)

	detail_box.add_child(_make_label("کشور انتخاب‌شده", 10, Color("#94a9bb")))
	_country_name_label = _make_label("—", 16, Color("#f3f5f7"))
	detail_box.add_child(_country_name_label)

	var capital_box := VBoxContainer.new()
	capital_box.add_theme_constant_override("separation", 1)
	row.add_child(capital_box)
	capital_box.add_child(_make_label("پایتخت", 10, Color("#94a9bb")))
	_capital_label = _make_label("—", 14, Color("#d3dfeb"))
	capital_box.add_child(_capital_label)


func _build_province_info(parent: VBoxContainer) -> void:
	var panel := _make_panel(Color("#152538"), Color("#52677b"))
	panel.custom_minimum_size = Vector2(0, 46)
	parent.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)

	_province_name_label = _make_label("استان انتخاب‌شده: —", 13, Color("#dce8f1"))
	box.add_child(_province_name_label)
	_province_control_label = _make_label("کنترل: —", 10, Color("#a5bacb"))
	box.add_child(_province_control_label)


func _build_army_panel(parent: VBoxContainer) -> void:
	var panel := _make_panel(Color("#1b2b3d"), Color("#826f4c"))
	panel.custom_minimum_size = Vector2(0, 78)
	parent.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 1)
	panel.add_child(outer)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	outer.add_child(row)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 0)
	row.add_child(text_box)

	_army_name_label = _make_label("هیچ یگانی انتخاب نشده", 14, Color("#f3e4c4"))
	text_box.add_child(_army_name_label)
	_army_details_label = _make_label("برای انتخاب، روی نشان یک یگان در نقشه بزنید", 10, Color("#9fb3c5"))
	text_box.add_child(_army_details_label)

	var clear_button := _make_button("لغو انتخاب", Vector2(82, 32))
	clear_button.pressed.connect(_clear_unit_selection)
	row.add_child(clear_button)

	_command_label = _make_label("پس از انتخاب یگان، روی مقصد دلخواه در نقشه بزنید.", 10, Color("#d6bd8b"))
	outer.add_child(_command_label)
	_battle_log_label = _make_label("وضعیت جنگ: آلمان و لهستان در جنگ هستند.", 10, Color("#e5a18e"))
	_battle_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_battle_log_label)


func _build_country_strip(parent: VBoxContainer) -> void:
	var panel := _make_panel(Color("#142234"), Color("#30475b"))
	panel.custom_minimum_size = Vector2(0, 48)
	parent.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	panel.add_child(row)

	var zoom_in := _make_button("+", Vector2(38, 34))
	zoom_in.pressed.connect(func(): _world_map.zoom_by(1.2))
	row.add_child(zoom_in)

	var zoom_out := _make_button("−", Vector2(38, 34))
	zoom_out.pressed.connect(func(): _world_map.zoom_by(0.83))
	row.add_child(zoom_out)

	var reset := _make_button("بازنشانی", Vector2(76, 34))
	reset.pressed.connect(_world_map.reset_view)
	row.add_child(reset)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 36)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)

	var country_buttons := HBoxContainer.new()
	country_buttons.add_theme_constant_override("separation", 5)
	scroll.add_child(country_buttons)

	for country in _countries:
		var country_id := str(country.get("id", ""))
		var country_name := str(country.get("short", country.get("name", "")))
		var button := _make_button(country_name, Vector2(85, 34))
		button.pressed.connect(_on_country_button_pressed.bind(country_id))
		country_buttons.add_child(button)


func _build_status(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var status := _make_label("نسخهٔ نمونه ۰.۴.۰  •  استان‌ها و جبهه‌ها آزمایشی هستند", 10, Color("#8499ac"))
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(status)
	row.add_child(_make_label("MOBINSHR", 10, Color("#71879b")))


func _select_country(country_id: String) -> void:
	if not _country_by_id.has(country_id):
		return

	_selected_country_id = country_id
	var country: Dictionary = _country_by_id[country_id]
	_country_name_label.text = str(country.get("name", "—"))
	_capital_label.text = str(country.get("capital", "—"))
	if is_instance_valid(_world_map):
		_world_map.set_selected_country(country_id)


func _on_country_button_pressed(country_id: String) -> void:
	_clear_unit_selection()
	_select_country(country_id)


func _on_unit_selected(unit_id: String) -> void:
	_army_manager.select_unit(unit_id)
	var unit: Dictionary = _army_manager.get_selected_unit()
	if not unit.is_empty():
		_select_country(str(unit.get("country_id", "")))
		if bool(unit.get("in_battle", false)):
			_command_label.text = "این یگان در نبرد است؛ تا پایان درگیری حرکت نمی‌کند."
		else:
			_command_label.text = "یگان انتخاب شد؛ برای صدور فرمان، مقصد را روی نقشه لمس کنید."


func _on_map_tapped(map_position: Vector2) -> void:
	if _army_manager.selected_id.is_empty():
		_command_label.text = "ابتدا یکی از نشان‌های یگان را انتخاب کنید."
		return

	var selected_unit: Dictionary = _army_manager.get_selected_unit()
	if not selected_unit.is_empty() and bool(selected_unit.get("in_battle", false)):
		_command_label.text = "این یگان درگیر نبرد است و فعلاً فرمان حرکت نمی‌پذیرد."
		return

	var destination := Vector2(
		clampf(map_position.x, 0.0, 1000.0),
		clampf(map_position.y, 0.0, 500.0)
	)
	if not _army_manager.issue_move(destination):
		_command_label.text = "مقصد خیلی به موقعیت فعلی یگان نزدیک است."
	else:
		_command_label.text = "فرمان حرکت صادر شد؛ یگان در مسیر مستقیم پیشروی می‌کند."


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
			return
		_army_name_label.text = "هیچ یگانی انتخاب نشده"
		_army_details_label.text = "برای انتخاب، روی نشان یک یگان در نقشه بزنید"
		_command_label.text = "پس از انتخاب یگان، روی مقصد دلخواه در نقشه بزنید."
		return

	_army_name_label.text = str(unit.get("name", "یگان"))
	var strength := int(unit.get("strength", 0))
	var unit_country := str(unit.get("country_id", ""))
	var country_name := str(_country_by_id.get(unit_country, {}).get("name", unit_country))
	var strength_text := _to_persian_digits(str(strength))
	var status_text := "در نبرد" if bool(unit.get("in_battle", false)) else ("در حال حرکت" if bool(unit.get("moving", false)) else "منتظر فرمان")
	_army_details_label.text = "%s  •  %s نفر  •  %s" % [country_name, strength_text, status_text]
	if bool(unit.get("in_battle", false)):
		_command_label.text = "یگان درگیر نبرد است؛ نتیجه در گذر روزهای بازی مشخص می‌شود."
	elif bool(unit.get("moving", false)):
		_command_label.text = "یگان در مسیر مستقیم به مقصد تعیین‌شده حرکت می‌کند."


func _on_province_selected(province_id: String) -> void:
	var province: Dictionary = _province_manager.get_province(province_id)
	if province.is_empty():
		return

	var owner_id := str(province.get("country_id", ""))
	var controller_id: String = _province_manager.get_controller(province_id)
	var controller_name := str(_country_by_id.get(controller_id, {}).get("name", controller_id))
	_province_name_label.text = "استان انتخاب‌شده: %s" % str(province.get("name", province_id))
	_province_control_label.text = "کنترل‌کننده: %s" % controller_name
	_world_map.set_selected_province(province_id)
	_select_country(owner_id)


func _on_provinces_changed(provinces: Array, controllers: Dictionary) -> void:
	if is_instance_valid(_world_map):
		_world_map.set_provinces(provinces, controllers, _province_manager.get_frontlines())
	if not _province_manager.is_capital_captured("POL"):
		_province_control_label.text = "جبههٔ فعال: آلمان – لهستان"


func _on_province_captured(province_id: String, province_name: String, controller_id: String) -> void:
	var controller_name := str(_country_by_id.get(controller_id, {}).get("name", controller_id))
	_battle_log_label.text = "استان %s به کنترل %s درآمد." % [province_name, controller_name]
	_on_province_selected(province_id)
	_on_provinces_changed(_province_manager.provinces, _province_manager.get_controllers())


func _on_combat_event(message: String) -> void:
	_battle_log_label.text = message
	_on_armies_changed(_army_manager.armies, _army_manager.selected_id)


func _on_country_captured(country_id: String, _controller_id: String, controllers: Dictionary) -> void:
	_world_map.set_country_controllers(controllers)
	_select_country(country_id)


func _clear_unit_selection() -> void:
	_army_manager.clear_selection()


func _on_speed_pressed(speed: int) -> void:
	_clock.set_speed(speed)
	if speed == 0:
		_speed_label.text = "متوقف"
	else:
		_speed_label.text = "%s×" % _to_persian_digits(str(speed))

	for index in range(_speed_buttons.size()):
		var button := _speed_buttons[index]
		var speeds: Array[int] = [0, 1, 2, 4, 8]
		button.button_pressed = speeds[index] == speed


func _on_date_changed(day: int, month: int, year: int) -> void:
	_date_label.text = "%s %s %s" % [
		_to_persian_digits(str(day)),
		MONTH_NAMES[clampi(month, 1, 12)],
		_to_persian_digits(str(year))
	]


func _make_label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _make_button(value: String, minimum_size: Vector2) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", Color("#e5edf4"))
	button.add_theme_stylebox_override("normal", _panel_style(Color("#24384b"), Color("#3d566c")))
	button.add_theme_stylebox_override("hover", _panel_style(Color("#304b63"), Color("#65829b")))
	button.add_theme_stylebox_override("pressed", _panel_style(Color("#526f87"), Color("#9ab2c5")))
	return button


func _make_panel(background: Color, border: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(background, border))
	return panel


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style


func _to_persian_digits(value: String) -> String:
	var result := value
	var english := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
	var persian := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
	for index in range(10):
		result = result.replace(english[index], persian[index])
	return result
