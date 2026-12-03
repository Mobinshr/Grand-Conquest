from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def required(pattern: str, source: str, label: str) -> str:
    match = re.search(pattern, source, re.MULTILINE)
    if not match:
        raise SystemExit(f"Could not read {label}")
    return match.group(1)


def readme_code_value(readme_text: str, label: str) -> str:
    prefix = f"**{label}:**"
    for line in readme_text.splitlines():
        candidate = line.strip()
        if candidate.startswith(prefix):
            value = candidate[len(prefix):].strip()
            if len(value) >= 2 and value[0] == chr(96) and value[-1] == chr(96):
                return value[1:-1]
    raise SystemExit(f"Could not read README {label}")


project = (ROOT / "project.godot").read_text(encoding="utf-8")
preset = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
main_script = (ROOT / "scripts" / "main.gd").read_text(encoding="utf-8")
menu_script = (ROOT / "scripts" / "main_menu.gd").read_text(encoding="utf-8")
updater_script = (ROOT / "scripts" / "app_updater.gd").read_text(encoding="utf-8")
settings_script = (ROOT / "scripts" / "game_settings.gd").read_text(encoding="utf-8")
map_script = (ROOT / "scripts" / "world_map.gd").read_text(encoding="utf-8")
army_script = (ROOT / "scripts" / "army_manager.gd").read_text(encoding="utf-8")
air_naval_script = (ROOT / "scripts" / "air_naval_manager.gd").read_text(encoding="utf-8")
readme = (ROOT / "README.md").read_text(encoding="utf-8")

project_version = required(r'^config/version="([^"]+)"$', project, "project.godot version")
export_version = required(r'^version/name="([^"]+)"$', preset, "Android export version")
export_code = required(r'^version/code=(\d+)$', preset, "Android version code")
ui_version = required(r'^const VERSION_TEXT := "([^"]+)"$', main_script, "in-game version")
menu_version = required(r'^const VERSION_TEXT := "([^"]+)"$', menu_script, "main menu version")
menu_code = required(r'^const VERSION_CODE := (\d+)$', menu_script, "Android version code in Settings")
readme_version = required(r'^## وضعیت نسخهٔ ([0-9.]+)', readme, "README version")
readme_release_tag = readme_code_value(readme, "Release tag")
readme_apk = readme_code_value(readme, "Release APK")

digit_map = str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789")
ui_version = ui_version.translate(digit_map)
menu_version = menu_version.translate(digit_map)

versions = {
    "project.godot": project_version,
    "Android export preset": export_version,
    "in-game UI": ui_version,
    "main menu UI": menu_version,
    "README": readme_version,
}
if len(set(versions.values())) != 1:
    details = ", ".join(f"{name}={value}" for name, value in versions.items())
    raise SystemExit(f"Version mismatch: {details}")

if int(export_code) != int(menu_code):
    raise SystemExit(f"Version code mismatch: export preset={export_code}, Settings={menu_code}")

expected_tag = f"v{project_version}"
expected_apk = f"grand-conquest-v{project_version}.apk"
if readme_release_tag != expected_tag:
    raise SystemExit(f"README release tag mismatch: expected {expected_tag}, got {readme_release_tag}")
if readme_apk != expected_apk:
    raise SystemExit(f"README APK filename mismatch: expected {expected_apk}, got {readme_apk}")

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
]
for setting in required_settings:
    if setting not in settings_script:
        raise SystemExit(f"Missing persisted game setting: {setting}")

if "RELEASE_API_URL" not in updater_script or "grand-conquest-v%s.apk" not in updater_script:
    raise SystemExit("The in-app updater must check the official GitHub release and matching APK asset")
if int(export_code) < 1:
    raise SystemExit("Android version code must be a positive integer")

stretch_aspect = required(r'^window/stretch/aspect="([^"]+)"
print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}); Android updater permissions and ten settings are present.")
, project, "Android viewport aspect")
if stretch_aspect != "expand":
    raise SystemExit("The Android viewport must expand to fill ultrawide landscape screens")
if "WORLD_CHECK_INTERVAL" not in main_script:
    raise SystemExit("World simulation checks must be throttled below display refresh rate")
if "_prepared_country_shapes" not in map_script or "_polygon_is_visible" not in map_script:
    raise SystemExit("World map geometry must be preprocessed and culled before redraw")
if "VISUAL_UPDATE_INTERVAL" not in army_script or "VISUAL_UPDATE_INTERVAL" not in air_naval_script:
    raise SystemExit("Moving unit map updates must be throttled for mobile performance")

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}); Android updater permissions and ten settings are present.")
