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
if '"points": hole' not in map_script or 'hole_data.get(' not in map_script:
    raise SystemExit("Prepared polygon holes must be read from their points field for drawing and hit testing")
def validate_map_point(point, label: str) -> None:
    if not isinstance(point, list) or len(point) != 2:
        raise SystemExit(f"{label} must be a two-value [x, y] coordinate")
    try:
        x, y = float(point[0]), float(point[1])
    except (TypeError, ValueError):
        raise SystemExit(f"{label} contains a non-numeric coordinate")
    if not (0.0 <= x <= 1000.0 and 0.0 <= y <= 500.0):
        raise SystemExit(f"{label} falls outside the 1000x500 world map: {point}")


coordinate_contracts = {
    "countries.json": {
        "collections": {"countries": ("label", "capital_position")},
        "polygons": {"countries": "polygon"},
    },
    "provinces.json": {
        "collections": {"provinces": ("center",)},
        "polygons": {"provinces": "polygon"},
    },
    "armies.json": {
        "collections": {"armies": ("position",)},
        "polygons": {},
    },
    "air_naval.json": {
        "collections": {
            "air_wings": ("position",),
            "fleets": ("position",),
        },
        "polygons": {},
    },
}

for coordinate_file, contract in coordinate_contracts.items():
    coordinate_path = ROOT / "data" / coordinate_file
    with coordinate_path.open("r", encoding="utf-8") as handle:
        coordinate_data = json.load(handle)
    if coordinate_data.get("coordinate_system") != "equirectangular-1000x500":
        raise SystemExit(
            f"{coordinate_file} must use the shared equirectangular 1000x500 map coordinate system"
        )

    for collection_name, point_fields in contract["collections"].items():
        entries = coordinate_data.get(collection_name, [])
        if not isinstance(entries, list):
            raise SystemExit(f"{coordinate_file}.{collection_name} must be a list")
        for entry in entries:
            if not isinstance(entry, dict):
                raise SystemExit(f"{coordinate_file}.{collection_name} contains an invalid entry")
            for point_field in point_fields:
                if point_field in entry:
                    validate_map_point(
                        entry[point_field],
                        f"{coordinate_file}.{collection_name}.{entry.get('id', '?')}.{point_field}",
                    )

    for collection_name, polygon_field in contract["polygons"].items():
        for entry in coordinate_data.get(collection_name, []):
            for point_index, point in enumerate(entry.get(polygon_field, [])):
                validate_map_point(
                    point,
                    f"{coordinate_file}.{collection_name}.{entry.get('id', '?')}.{polygon_field}[{point_index}]",
                )
# The generated historical boundary map must use the same coordinate
# system as the operational provinces, army counters and seed capital positions.
with (ROOT / "data" / "world_1939.json").open("r", encoding="utf-8") as handle:
    historical_map = json.load(handle)
if historical_map.get("scenario_date") != "1939-09-01":
    raise SystemExit("Generated historical map must use the 1 September 1939 scenario date")
if "equirectangular" not in str(historical_map.get("projection", "")).lower():
    raise SystemExit("Generated historical map must use the shared equirectangular projection")
historical_countries = historical_map.get("countries", [])
if len(historical_countries) != 171:
    raise SystemExit("Generated historical map must contain the pinned 171-country CShapes snapshot")

seed_path = ROOT / "data" / "countries.json"
with seed_path.open("r", encoding="utf-8") as handle:
    seed_data = json.load(handle)
seed_by_id = {str(item.get("id", "")): item for item in seed_data.get("countries", [])}
historical_ids = set()
for country in historical_countries:
    country_id = str(country.get("id", ""))
    if not country_id or country_id in historical_ids:
        raise SystemExit("Generated historical country IDs must be present and unique")
    historical_ids.add(country_id)

    capital = country.get("capital_position", [])
    if capital:
        validate_map_point(capital, f"world_1939.json.{country_id}.capital_position")
        seed_capital = seed_by_id.get(country_id, {}).get("capital_position", [])
        if seed_capital:
            validate_map_point(seed_capital, f"countries.json.{country_id}.capital_position")
            if max(abs(float(capital[i]) - float(seed_capital[i])) for i in range(2)) > 1.0:
                raise SystemExit(
                    f"{country_id} capital coordinates disagree between the historical map and seed data"
                )

    label = country.get("label", [])
    if label:
        validate_map_point(label, f"world_1939.json.{country_id}.label")

    for polygon_index, polygon in enumerate(country.get("polygons", [])):
        for ring_name in ("outer", "holes"):
            rings = [polygon.get(ring_name, [])] if ring_name == "outer" else polygon.get(ring_name, [])
            for ring_index, ring in enumerate(rings):
                for point_index, point in enumerate(ring):
                    validate_map_point(
                        point,
                        f"world_1939.json.{country_id}.polygons[{polygon_index}].{ring_name}[{ring_index}][{point_index}]",
                    )
if not {"GER", "POL", "GBR", "FRA", "SOV"}.issubset(historical_ids):
    raise SystemExit("Generated historical map is missing one or more key 1939 countries")

if "VISUAL_UPDATE_INTERVAL" not in army_script or "VISUAL_UPDATE_INTERVAL" not in air_naval_script:
    raise SystemExit("Moving unit map updates must be throttled for mobile performance")

if '"FPS: %d"' not in main_script or '"FPSCounter"' not in main_script:
    raise SystemExit("The in-game FPS monitor must be available.")
if "_is_camera_interacting" not in map_script:
    raise SystemExit("Map dragging must use the lightweight interaction render path.")

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}); FPS monitor, optimized map interaction, fullscreen layout and eleven settings are present.")
