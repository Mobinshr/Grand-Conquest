from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[1]


def required(pattern: str, source: str, label: str) -> str:
    match = re.search(pattern, source, re.MULTILINE)
    if not match:
        raise SystemExit(f"Could not read {label}")
    return match.group(1)


project = (ROOT / "project.godot").read_text(encoding="utf-8")
preset = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
main_script = (ROOT / "scripts" / "main.gd").read_text(encoding="utf-8")
menu_script = (ROOT / "scripts" / "main_menu.gd").read_text(encoding="utf-8")
updater_script = (ROOT / "scripts" / "app_updater.gd").read_text(encoding="utf-8")
settings_script = (ROOT / "scripts" / "game_settings.gd").read_text(encoding="utf-8")
map_script = (ROOT / "scripts" / "world_map.gd").read_text(encoding="utf-8")
army_script = (ROOT / "scripts" / "army_manager.gd").read_text(encoding="utf-8")
air_naval_script = (ROOT / "scripts" / "air_naval_manager.gd").read_text(encoding="utf-8")

project_version = required(r'^config/version="([^"]+)"$', project, "project.godot version")
export_version = required(r'^version/name="([^"]+)"$', preset, "Android export version")
export_code = required(r'^version/code=(\d+)$', preset, "Android version code")
ui_version = required(r'^const VERSION_TEXT := "([^"]+)"$', main_script, "in-game version")
menu_version = required(r'^const VERSION_TEXT := "([^"]+)"$', menu_script, "main menu version")
menu_code = required(r'^const VERSION_CODE := (\d+)$', menu_script, "Android version code in Settings")

digit_map = str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789")
ui_version = ui_version.translate(digit_map)
menu_version = menu_version.translate(digit_map)

versions = {
    "project.godot": project_version,
    "Android export preset": export_version,
    "in-game UI": ui_version,
    "main menu UI": menu_version,
}
if len(set(versions.values())) != 1:
    details = ", ".join(f"{name}={value}" for name, value in versions.items())
    raise SystemExit(f"Version mismatch: {details}")

if int(export_code) != int(menu_code):
    raise SystemExit(f"Version code mismatch: export preset={export_code}, Settings={menu_code}")

required_manifest_permissions = [
    "permissions/internet=true",
    "android.permission.REQUEST_INSTALL_PACKAGES",
]
for permission in required_manifest_permissions:
    if permission not in preset:
        raise SystemExit(f"Missing Android updater permission: {permission}")

required_settings = [
    '"default_speed"',
    '"auto_save"',
    '"auto_save_interval_days"',
    '"confirm_new_game"',
    '"confirm_return_to_menu"',
    '"show_country_labels"',
    '"show_capital_markers"',
    '"show_frontlines"',
    '"show_unit_markers"',
    '"battle_notifications"',
    '"show_fps"',
]
for setting in required_settings:
    if setting not in settings_script:
        raise SystemExit(f"Missing persisted game setting: {setting}")

if "RELEASE_API_URL" not in updater_script or "grand-conquest-v%s.apk" not in updater_script:
    raise SystemExit("The in-app updater must check the official GitHub release and matching APK asset")
if int(export_code) < 1:
    raise SystemExit("Android version code must be a positive integer")

stretch_aspect = required(r'^window/stretch/aspect="([^"]+)"$', project, "Android viewport aspect")
if stretch_aspect != "expand":
    raise SystemExit("The Android viewport must expand to fill ultrawide landscape screens")
if "WORLD_CHECK_INTERVAL" not in main_script:
    raise SystemExit("World simulation checks must be throttled below display refresh rate")
if "_prepared_country_shapes" not in map_script or "_polygon_is_visible" not in map_script:
    raise SystemExit("World map geometry must be preprocessed and culled before redraw")
if "if not show_detail:" in map_script:
    raise SystemExit("World map references the undefined show_detail variable")
if '"points": hole' not in map_script or 'hole_data.get(' not in map_script:
    raise SystemExit("Country polygon holes must be stored and rendered using their prepared points")
for coordinate_file in ("countries.json", "provinces.json", "armies.json", "air_naval.json"):
    coordinate_path = ROOT / "data" / coordinate_file
    with coordinate_path.open("r", encoding="utf-8") as handle:
        coordinate_data = json.load(handle)
    if coordinate_data.get("coordinate_system") != "equirectangular-1000x500":
        raise SystemExit(f"{coordinate_file} must use the shared equirectangular 1000x500 map coordinate system")
if "VISUAL_UPDATE_INTERVAL" not in army_script or "VISUAL_UPDATE_INTERVAL" not in air_naval_script:
    raise SystemExit("Moving unit map updates must be throttled for mobile performance")

if '"FPS: %d"' not in main_script or '"FPSCounter"' not in main_script:
    raise SystemExit("The in-game FPS monitor must be available.")
if "_is_camera_interacting" not in map_script:
    raise SystemExit("Map dragging must use the lightweight interaction render path.")

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}); FPS monitor, optimized map interaction, fullscreen layout and eleven settings are present.")
