extends Control

const SaveManager = preload("res://scripts/save_manager.gd")
const GameSettings = preload("res://scripts/game_settings.gd")
const GAME_SCENE: PackedScene = preload("res://scenes/game.tscn")
const VERSION_TEXT := "۱.۰.۴"

const SPEED_OPTIONS: Array[Dictionary] = [
    {"label": "توقف پس از ورود", "speed": 0},
    {"label": "۱× — عادی", "speed": 1},
    {"label": "۲× — سریع", "speed": 2},
    {"label": "۴× — خیلی سریع", "speed": 4},
    {"label": "۸× — حداکثر", "speed": 8}
]

var _save_manager
var _settings
var _content: VBoxContainer
var _footer_label: Label
var _speed_picker: OptionButton
var _auto_save_toggle: CheckBox
var _confirm_new_game_toggle: CheckBox


func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _save_manager = SaveManager.new()
    _settings = GameSettings.new()
    _build_interface()
    _show_home()


func _build_interface() -> void:
    var background := ColorRect.new()
    background.color = Color("#071321")
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(background)

    var top_glow := ColorRect.new()
    top_glow.color = Color("#102b43")
    top_glow.anchor_right = 1.0
    top_glow.offset_bottom = 5.0
    top_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(top_glow)

    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 28)
    margin.add_theme_constant_override("margin_top", 22)
    margin.add_theme_constant_override("margin_right", 28)
    margin.add_theme_constant_override("margin_bottom", 18)
    add_child(margin)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 14)
    margin.add_child(layout)

    var header := _make_panel(Color("#10263a"), Color("#3d5c74"))
    header.custom_minimum_size = Vector2(0, 58)
    layout.add_child(header)

    var header_margin := MarginContainer.new()
    header_margin.add_theme_constant_override("margin_left", 16)
    header_margin.add_theme_constant_override("margin_right", 16)
    header.add_child(header_margin)

    var header_row := HBoxContainer.new()
    header_row.add_theme_constant_override("separation", 8)
    header_margin.add_child(header_row)

    var brand := _make_label("MOBIN APPS", 10, Color("#d6b77d"))
    brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header_row.add_child(brand)

    var edition := _make_label("GRAND CONQUEST  •  WWII STRATEGY", 10, Color("#9cb2c4"))
    edition.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    header_row.add_child(edition)

    var body := HBoxContainer.new()
    body.size_flags_vertical = Control.SIZE_EXPAND_FILL
    body.add_theme_constant_override("separation", 16)
    layout.add_child(body)

    var hero_panel := _make_panel(Color("#0d2032"), Color("#36536b"))
    hero_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    hero_panel.size_flags_stretch_ratio = 1.18
    body.add_child(hero_panel)

    var hero_margin := MarginContainer.new()
    hero_margin.add_theme_constant_override("margin_left", 28)
    hero_margin.add_theme_constant_override("margin_top", 22)
    hero_margin.add_theme_constant_override("margin_right", 28)
    hero_margin.add_theme_constant_override("margin_bottom", 22)
    hero_panel.add_child(hero_margin)

    var hero := VBoxContainer.new()
    hero.alignment = BoxContainer.ALIGNMENT_CENTER
    hero.add_theme_constant_override("separation", 8)
    hero_margin.add_child(hero)

    var emblem := TextureRect.new()
    emblem.texture = load("res://assets/grand-conquest-icon.png")
    emblem.custom_minimum_size = Vector2(128, 128)
    emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    hero.add_child(emblem)

    var title := _make_label("GRAND CONQUEST", 30, Color("#f3f5f7"))
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hero.add_child(title)

    var subtitle := _make_label("استراتژی کلان جنگ جهانی دوم", 15, Color("#d8c49c"))
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hero.add_child(subtitle)

    var scenario := _make_label("سناریوی آغازین  •  ۱ سپتامبر ۱۹۳۹", 11, Color("#9eb3c3"))
    scenario.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hero.add_child(scenario)

    var divider := HSeparator.new()
    divider.add_theme_color_override("separator", Color("#39556c"))
    hero.add_child(divider)

    var description := _make_label(
        "فرماندهی یک کشور را بر عهده بگیر، ارتش‌ها را هدایت کن، خطوط تدارکات را حفظ کن و سرنوشت جنگ را تغییر بده.",
        12,
        Color("#c1cfda")
    )
    description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    description.custom_minimum_size = Vector2(0, 54)
    hero.add_child(description)

    var theater := _make_label("WORLD MAP  •  LAND  •  AIR  •  NAVAL", 9, Color("#7f9aaf"))
    theater.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hero.add_child(theater)

    var menu_panel := _make_panel(Color("#10263a"), Color("#486782"))
    menu_panel.custom_minimum_size = Vector2(420, 0)
    menu_panel.size_flags_horizontal = Control.SIZE_FILL
    body.add_child(menu_panel)

    var menu_margin := MarginContainer.new()
    menu_margin.add_theme_constant_override("margin_left", 24)
    menu_margin.add_theme_constant_override("margin_top", 20)
    menu_margin.add_theme_constant_override("margin_right", 24)
    menu_margin.add_theme_constant_override("margin_bottom", 20)
    menu_panel.add_child(menu_margin)

    _content = VBoxContainer.new()
    _content.add_theme_constant_override("separation", 10)
    menu_margin.add_child(_content)

    var footer := HBoxContainer.new()
    footer.add_theme_constant_override("separation", 10)
    layout.add_child(footer)

    _footer_label = _make_label("برای شروع، یکی از گزینه‌های فرماندهی را انتخاب کنید.", 9, Color("#8ba2b5"))
    _footer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    footer.add_child(_footer_label)

    var version := _make_label("VERSION " + VERSION_TEXT, 9, Color("#71889c"))
    version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    footer.add_child(version)


func _show_home(status_message: String = "") -> void:
    _clear_content()
    _add_section_title("منوی اصلی", "به Grand Conquest خوش آمدید")

    _add_menu_button("شروع بازی جدید", Callable(self, "_start_new_game"), true)
    var continue_button := _make_menu_button("ادامهٔ بازی", Callable(self, "_continue_game"))
    continue_button.disabled = not _has_valid_save()

    _add_menu_button("تنظیمات", Callable(self, "_show_settings"))
    _add_menu_button("دربارهٔ بازی", Callable(self, "_show_about"))
    _add_menu_button("خروج", Callable(self, "_exit_game"))

    if not status_message.is_empty():
        _footer_label.text = status_message
    elif continue_button.disabled:
        _footer_label.text = "ذخیرهٔ معتبر برای ادامه پیدا نشد؛ می‌توانید بازی جدیدی آغاز کنید."
    else:
        _footer_label.text = "یک ذخیرهٔ معتبر پیدا شد؛ می‌توانید بازی را از همان‌جا ادامه دهید."


func _show_settings() -> void:
    _clear_content()
    _add_section_title("تنظیمات", "گزینه‌ها روی اجرای بازی اثر می‌گذارند.")

    var speed_row := HBoxContainer.new()
    speed_row.add_theme_constant_override("separation", 8)
    _content.add_child(speed_row)

    var speed_label := _make_label("سرعت پیش‌فرض بازی", 11, Color("#e0e8ee"))
    speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    speed_row.add_child(speed_label)

    _speed_picker = OptionButton.new()
    _speed_picker.custom_minimum_size = Vector2(190, 38)
    _speed_picker.add_theme_font_size_override("font_size", 10)
    for option in SPEED_OPTIONS:
        _speed_picker.add_item(str(option["label"]), int(option["speed"]))
    var saved_speed := int(_settings.get_value("default_speed", 0))
    for index in range(_speed_picker.get_item_count()):
        if _speed_picker.get_item_id(index) == saved_speed:
            _speed_picker.select(index)
            break
    speed_row.add_child(_speed_picker)

    _auto_save_toggle = CheckBox.new()
    _auto_save_toggle.text = "ذخیرهٔ خودکار در پایان هر روز بازی"
    _auto_save_toggle.button_pressed = bool(_settings.get_value("auto_save", true))
    _style_checkbox(_auto_save_toggle)
    _content.add_child(_auto_save_toggle)

    var auto_save_note := _make_label(
        "در صورت فعال بودن، آخرین وضعیت بازی روزانه در همان یک خانهٔ ذخیره ثبت می‌شود.",
        9,
        Color("#91a7b8")
    )
    auto_save_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _content.add_child(auto_save_note)

    _confirm_new_game_toggle = CheckBox.new()
    _confirm_new_game_toggle.text = "پیش از شروع بازی جدید تأیید بگیر"
    _confirm_new_game_toggle.button_pressed = bool(_settings.get_value("confirm_new_game", true))
    _style_checkbox(_confirm_new_game_toggle)
    _content.add_child(_confirm_new_game_toggle)

    var spacer := Control.new()
    spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _content.add_child(spacer)

    _add_menu_button("ذخیرهٔ تنظیمات", Callable(self, "_save_settings"), true)
    _add_menu_button("بازگشت", Callable(self, "_show_home"))


func _show_about() -> void:
    _clear_content()
    _add_section_title("دربارهٔ بازی", "Grand Conquest  •  نسخهٔ " + VERSION_TEXT)

    var about := _make_label(
        "یک بازی استراتژی کلان دوبعدی با محوریت جنگ جهانی دوم. سناریوی فعلی از ۱ سپتامبر ۱۹۳۹ آغاز می‌شود.\n\n" +
        "قابلیت‌ها:\n" +
        "• نقشهٔ جهانی و انتخاب کشورها\n" +
        "• فرمان حرکت ارتش‌ها و تصرف مناطق عملیاتی\n" +
        "• نبرد زمینی، هوایی و دریایی\n" +
        "• اقتصاد، تدارکات و دیپلماسی\n" +
        "• ذخیره و ادامهٔ بازی\n\n" +
        "توسعه: Mobin Apps\n" +
        "منبع مرزهای تاریخی: CShapes 2.0\n" +
        "مجوز دادهٔ نقشه: CC BY-NC-SA 4.0\n" +
        "مجوز کد بازی: MIT",
        10,
        Color("#c7d3dd")
    )
    about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    about.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _content.add_child(about)

    _add_menu_button("بازگشت", Callable(self, "_show_home"))


func _show_new_game_confirmation() -> void:
    _clear_content()
    _add_section_title("شروع بازی جدید", "آماده‌اید فرماندهی را آغاز کنید؟")

    var warning_text := "سناریو از ۱ سپتامبر ۱۹۳۹ آغاز می‌شود."
    if _save_manager.has_save():
        warning_text += "\n\nذخیرهٔ قبلی در تنها خانهٔ ذخیره حذف خواهد شد."
    var warning := _make_label(warning_text, 12, Color("#e2c99b"))
    warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    warning.custom_minimum_size = Vector2(0, 80)
    _content.add_child(warning)

    var spacer := Control.new()
    spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _content.add_child(spacer)

    _add_menu_button("تأیید و شروع", Callable(self, "_begin_new_game"), true)
    _add_menu_button("بازگشت", Callable(self, "_show_home"))


func _start_new_game() -> void:
    if bool(_settings.get_value("confirm_new_game", true)):
        _show_new_game_confirmation()
    else:
        _begin_new_game()


func _begin_new_game() -> void:
    if _save_manager.has_save() and not _save_manager.delete_save():
        _show_home("ذخیرهٔ قبلی حذف نشد؛ بازی جدید آغاز نشد.")
        return
    _launch_game(false)


func _continue_game() -> void:
    if not _has_valid_save():
        _show_home("ذخیره پیدا نشد یا قابل بازیابی نیست.")
        return
    _launch_game(true)


func _launch_game(continue_saved_game: bool) -> void:
    get_tree().root.set_meta("grand_conquest_continue", continue_saved_game)
    var error := get_tree().change_scene_to_packed(GAME_SCENE)
    if error != OK:
        get_tree().root.remove_meta("grand_conquest_continue")
        _footer_label.text = "ورود به بازی انجام نشد؛ صحنهٔ بازی بارگذاری نشد."


func _save_settings() -> void:
    _settings.set_value("default_speed", _speed_picker.get_selected_id())
    _settings.set_value("auto_save", _auto_save_toggle.button_pressed)
    _settings.set_value("confirm_new_game", _confirm_new_game_toggle.button_pressed)
    if _settings.save():
        _show_home("تنظیمات ذخیره شد.")
    else:
        _footer_label.text = "ذخیرهٔ تنظیمات انجام نشد."


func _has_valid_save() -> bool:
    if not _save_manager.has_save():
        return false
    var result: Dictionary = _save_manager.load_game()
    if not bool(result.get("ok", false)):
        return false
    var state = result.get("state", {})
    if not state is Dictionary:
        return false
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
    for section in required_sections:
        if not state.get(section, null) is Dictionary:
            return false
    return true


func _clear_content() -> void:
    for child in _content.get_children():
        _content.remove_child(child)
        child.queue_free()


func _add_section_title(title: String, subtitle: String) -> void:
    var heading := _make_label(title, 18, Color("#f1f4f6"))
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _content.add_child(heading)

    var subheading := _make_label(subtitle, 9, Color("#9db2c2"))
    subheading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _content.add_child(subheading)

    var divider := HSeparator.new()
    divider.add_theme_color_override("separator", Color("#39566e"))
    _content.add_child(divider)


func _add_menu_button(value: String, action: Callable, primary: bool = false) -> Button:
    var button := Button.new()
    button.text = value
    button.custom_minimum_size = Vector2(0, 50)
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.focus_mode = Control.FOCUS_NONE
    button.add_theme_font_size_override("font_size", 12)
    button.add_theme_color_override("font_color", Color("#f0f4f7"))
    button.add_theme_color_override("font_hover_color", Color("#ffffff"))
    button.add_theme_color_override("font_pressed_color", Color("#ffe4ab"))
    var normal := Color("#725a34") if primary else Color("#1b354b")
    var hover := Color("#8b7044") if primary else Color("#2a4b64")
    var border := Color("#d6b77d") if primary else Color("#496a83")
    button.add_theme_stylebox_override("normal", _button_style(normal, border))
    button.add_theme_stylebox_override("hover", _button_style(hover, Color("#d4bd91") if primary else Color("#87a6bd")))
    button.add_theme_stylebox_override("pressed", _button_style(Color("#425f77"), Color("#f0c77b")))
    button.add_theme_stylebox_override("disabled", _button_style(Color("#142638"), Color("#2a4053")))
    button.pressed.connect(action)
    _content.add_child(button)
    return button


func _make_label(value: String, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = value
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", color)
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.clip_text = true
    return label


func _make_panel(background: Color, border: Color) -> PanelContainer:
    var panel := PanelContainer.new()
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(1)
    style.border_width_bottom = 2
    style.set_corner_radius_all(12)
    style.shadow_color = Color("#020812", 0.34)
    style.shadow_size = 8
    style.shadow_offset = Vector2(0.0, 2.0)
    panel.add_theme_stylebox_override("panel", style)
    return panel


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(1)
    style.border_width_bottom = 2
    style.set_corner_radius_all(9)
    style.shadow_color = Color("#020812", 0.25)
    style.shadow_size = 3
    style.shadow_offset = Vector2(0.0, 1.0)
    style.content_margin_left = 12
    style.content_margin_right = 12
    style.content_margin_top = 5
    style.content_margin_bottom = 5
    return style


func _style_checkbox(check_box: CheckBox) -> void:
    check_box.add_theme_font_size_override("font_size", 10)
    check_box.add_theme_color_override("font_color", Color("#dce5eb"))
    check_box.add_theme_color_override("font_hover_color", Color("#ffffff"))


func _exit_game() -> void:
    get_tree().quit()