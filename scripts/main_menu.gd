extends Control

const SaveManager = preload("res://scripts/save_manager.gd")
const GameSettings = preload("res://scripts/game_settings.gd")
const AppUpdater = preload("res://scripts/app_updater.gd")
const GAME_SCENE: PackedScene = preload("res://scenes/game.tscn")
const VERSION_TEXT := "۱.۱.۳"
const VERSION_CODE := 26

const SPEED_OPTIONS: Array[Dictionary] = [
    {"label": "توقف پس از ورود", "speed": 0},
    {"label": "۱× — عادی", "speed": 1},
    {"label": "۲× — سریع", "speed": 2},
    {"label": "۴× — خیلی سریع", "speed": 4},
    {"label": "۸× — حداکثر", "speed": 8}
]

var _save_manager
var _settings
var _updater
var _content: VBoxContainer
var _footer_label: Label
var _setting_pickers: Dictionary = {}
var _setting_checkboxes: Dictionary = {}
var _update_status_label: Label
var _update_changes_label: Label
var _check_update_button: Button
var _install_update_button: Button
var _update_status_message := "برای بررسی نسخهٔ جدید به اینترنت متصل شوید."
var _update_check_requested := false
var _update_action_state := "idle"


func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _save_manager = SaveManager.new()
    _settings = GameSettings.new()
    _updater = AppUpdater.new()
    add_child(_updater)
    _updater.status_changed.connect(_on_update_status_changed)
    _updater.download_state_changed.connect(_on_update_download_state_changed)
    _updater.update_available.connect(_on_update_available)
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

    var content_scroll := ScrollContainer.new()
    content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    content_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
    menu_margin.add_child(content_scroll)

    _content = VBoxContainer.new()
    _content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _content.add_theme_constant_override("separation", 10)
    content_scroll.add_child(_content)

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
    var continue_button := _add_menu_button("ادامهٔ بازی", Callable(self, "_continue_game"))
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
    _content.add_theme_constant_override("separation", 8)
    _setting_pickers.clear()
    _setting_checkboxes.clear()
    _update_status_label = null
    _check_update_button = null
    _install_update_button = null
    _add_section_title("تنظیمات", "۱۱ گزینهٔ قابل ذخیره و اعمال در بازی")

    _add_settings_group_title("زمان و ذخیره‌سازی")
    _add_setting_picker(
        "سرعت پیش‌فرض بازی",
        "default_speed",
        [
            {"label": "توقف", "value": 0},
            {"label": "۱× — عادی", "value": 1},
            {"label": "۲× — سریع", "value": 2},
            {"label": "۴× — خیلی سریع", "value": 4},
            {"label": "۸× — حداکثر", "value": 8}
        ]
    )
    _add_setting_checkbox("ذخیرهٔ خودکار بازی", "auto_save")
    _add_setting_picker(
        "فاصلهٔ ذخیرهٔ خودکار",
        "auto_save_interval_days",
        [
            {"label": "هر روز بازی", "value": 1},
            {"label": "هر ۳ روز بازی", "value": 3},
            {"label": "هر ۷ روز بازی", "value": 7}
        ]
    )
    _add_setting_checkbox("پیش از شروع بازی جدید تأیید بگیر", "confirm_new_game")
    _add_setting_checkbox("پیش از بازگشت به منوی اصلی تأیید بگیر", "confirm_return_to_menu")

    _add_settings_group_title("نمایش نقشه")
    _add_setting_checkbox("نمایش نام کشورها روی نقشه", "show_country_labels")
    _add_setting_checkbox("نمایش نشان پایتخت‌ها", "show_capital_markers")
    _add_setting_checkbox("نمایش خطوط جبهه", "show_frontlines")
    _add_setting_checkbox("نمایش نشان یگان‌های زمینی، هوایی و دریایی", "show_unit_markers")
    _add_setting_checkbox("نمایش شمارندهٔ FPS در گوشهٔ صفحه", "show_fps")

    _add_settings_group_title("رویدادها")
    _add_setting_checkbox("نمایش گزارش نبردها و رویدادها", "battle_notifications")

    _add_update_panel()

    _add_menu_button("ذخیرهٔ تنظیمات", Callable(self, "_save_settings"), true)
    _add_menu_button("بازگشت", Callable(self, "_show_home"))

    if not _update_check_requested:
        _check_for_updates()


func _add_settings_group_title(value: String) -> void:
    var label := _make_label(value, 14, Color("#d6b77d"))
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    label.custom_minimum_size = Vector2(0, 30)
    _content.add_child(label)


func _add_setting_checkbox(title: String, key: String) -> void:
    var check_box := CheckBox.new()
    check_box.text = title
    check_box.button_pressed = bool(_settings.get_value(key, true))
    check_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    check_box.custom_minimum_size = Vector2(0, 44)
    _style_checkbox(check_box)
    _content.add_child(check_box)
    _setting_checkboxes[key] = check_box


func _add_setting_picker(title: String, key: String, options: Array[Dictionary]) -> void:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 10)
    row.custom_minimum_size = Vector2(0, 48)
    _content.add_child(row)

    var label := _make_label(title, 13, Color("#e0e8ee"))
    label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(label)

    var picker := OptionButton.new()
    picker.custom_minimum_size = Vector2(188, 46)
    picker.add_theme_font_size_override("font_size", 15)
    for option in options:
        picker.add_item(str(option["label"]), int(option["value"]))
    var saved_value := int(_settings.get_value(key, int(options[0]["value"])))
    for index in range(picker.get_item_count()):
        if picker.get_item_id(index) == saved_value:
            picker.select(index)
            break
    row.add_child(picker)
    _setting_pickers[key] = picker


func _add_update_panel() -> void:
    var panel := _make_panel(Color("#0c1d2d"), Color("#b08e57"))
    _content.add_child(panel)

    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 6)
    panel.add_child(box)

    var title := _make_label("تغییرات نسخهٔ جدید", 13, Color("#f0d7a4"))
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    box.add_child(title)

    _update_changes_label = _make_label("", 10, Color("#d7e1e8"))
    _update_changes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _update_changes_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _update_changes_label.visible = false
    box.add_child(_update_changes_label)

    _update_status_label = _make_label(_update_status_message, 9, Color("#9eb3c3"))
    _update_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _update_status_label.custom_minimum_size = Vector2(0, 34)
    _update_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    box.add_child(_update_status_label)

    var buttons := HBoxContainer.new()
    buttons.add_theme_constant_override("separation", 7)
    box.add_child(buttons)

    _check_update_button = Button.new()
    _check_update_button.text = "بررسی نسخهٔ جدید"
    _check_update_button.custom_minimum_size = Vector2(0, 44)
    _check_update_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _style_action_button(_check_update_button, false)
    _check_update_button.pressed.connect(_check_for_updates)
    buttons.add_child(_check_update_button)

    _install_update_button = Button.new()
    _install_update_button.text = "دریافت و نصب"
    _install_update_button.custom_minimum_size = Vector2(0, 44)
    _install_update_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _style_action_button(_install_update_button, true)
    _install_update_button.disabled = not _updater.has_available_update()
    _refresh_update_action_button()
    _install_update_button.pressed.connect(_download_or_install_update)
    buttons.add_child(_install_update_button)


func _check_for_updates() -> void:
    _update_check_requested = true
    if is_instance_valid(_check_update_button):
        _check_update_button.disabled = true
    _updater.check_for_updates(_to_ascii_digits(VERSION_TEXT))


func _download_or_install_update() -> void:
    _updater.download_or_install_update()


func _on_update_status_changed(message: String) -> void:
    _update_status_message = message
    if is_instance_valid(_update_status_label):
        _update_status_label.text = message
        _update_status_label.visible = not (
            _update_action_state == "available" and _updater.has_available_update()
        )
    if is_instance_valid(_check_update_button):
        _check_update_button.disabled = _update_action_state == "checking"
    _refresh_update_action_button()


func _on_update_download_state_changed(state: String) -> void:
    _update_action_state = state
    _refresh_update_action_button()


func _refresh_update_action_button() -> void:
    if not is_instance_valid(_install_update_button):
        return
    var has_update: bool = _updater.has_available_update()
    match _update_action_state:
        "checking":
            _install_update_button.text = "در حال بررسی…"
            _install_update_button.disabled = true
        "downloading":
            _install_update_button.text = "در حال دانلود…"
            _install_update_button.disabled = true
        "ready_to_install":
            _install_update_button.text = "نصب به‌روزرسانی"
            _install_update_button.disabled = false
        "awaiting_permission":
            _install_update_button.text = "در انتظار مجوز نصب…"
            _install_update_button.disabled = true
        "installing":
            _install_update_button.text = "در حال باز کردن نصب‌کننده…"
            _install_update_button.disabled = true
        "up_to_date":
            _install_update_button.text = "بازی به‌روز است"
            _install_update_button.disabled = true
        "external_download":
            _install_update_button.text = "صفحهٔ دریافت باز شد"
            _install_update_button.disabled = not has_update
        "failed":
            _install_update_button.text = "تلاش دوباره برای دریافت"
            _install_update_button.disabled = not has_update
        _:
            _install_update_button.text = "دریافت به‌روزرسانی"
            _install_update_button.disabled = not has_update

func _on_update_available(_version: String) -> void:
    if is_instance_valid(_update_changes_label):
        _update_changes_label.text = _updater.get_latest_release_notes()
        _update_changes_label.visible = not _update_changes_label.text.strip_edges().is_empty()
    if is_instance_valid(_update_status_label):
        _update_status_label.visible = false
    if is_instance_valid(_install_update_button):
        _install_update_button.disabled = false


func _to_ascii_digits(value: String) -> String:
    var result := value
    var persian := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
    for index in range(persian.size()):
        result = result.replace(persian[index], str(index))
    return result


func _to_persian_digits(value: String) -> String:
    var result := value
    var persian := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
    for index in range(persian.size()):
        result = result.replace(str(index), persian[index])
    return result


func _save_settings() -> void:
    for key in _setting_pickers.keys():
        var picker: OptionButton = _setting_pickers[key]
        _settings.set_value(str(key), picker.get_selected_id())
    for key in _setting_checkboxes.keys():
        var check_box: CheckBox = _setting_checkboxes[key]
        _settings.set_value(str(key), check_box.button_pressed)

    if not _settings.save():
        _footer_label.text = "ذخیرهٔ تنظیمات انجام نشد."
        return
    _show_home("۱۱ تنظیم بازی با موفقیت ذخیره شد.")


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
    button.custom_minimum_size = Vector2(0, 54)
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.focus_mode = Control.FOCUS_NONE
    button.add_theme_font_size_override("font_size", 14)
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
    label.add_theme_font_size_override("font_size", font_size + 2)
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



func _style_action_button(button: Button, primary: bool) -> void:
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


func _style_checkbox(check_box: CheckBox) -> void:
    check_box.add_theme_font_size_override("font_size", 15)
    check_box.add_theme_color_override("font_color", Color("#dce5eb"))
    check_box.add_theme_color_override("font_hover_color", Color("#ffffff"))


func _exit_game() -> void:
    get_tree().quit()