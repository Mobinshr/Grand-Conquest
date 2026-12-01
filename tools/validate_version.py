from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]


def required(pattern: str, source: str, label: str) -> str:
    match = re.search(pattern, source, re.MULTILINE)
    if not match:
        raise SystemExit(f"Could not read {label}")
    return match.group(1)


project = (ROOT / "project.godot").read_text(encoding="utf-8")
preset = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
main_script = (ROOT / "scripts" / "main.gd").read_text(encoding="utf-8")
readme = (ROOT / "README.md").read_text(encoding="utf-8")

project_version = required(r'^config/version="([^"]+)"$', project, "project.godot version")
export_version = required(r'^version/name="([^"]+)"$', preset, "Android export version")
export_code = required(r'^version/code=(\d+)$', preset, "Android version code")
ui_version = required(r'^const VERSION_TEXT := "([^"]+)"$', main_script, "in-game version")
readme_version = required(r'^## وضعیت نسخهٔ ([0-9.]+)', readme, "README version")
readme_release_tag = required(r'^\*\*Release tag:\*\* \x60([^\x60]+)\x60\s*, readme, "README release tag")
readme_apk = required(r'^\*\*Release APK:\*\* \x60([^\x60]+)\x60\s*, readme, "README release APK")

digit_map = str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789")
ui_version = ui_version.translate(digit_map)

versions = {
    "project.godot": project_version,
    "Android export preset": export_version,
    "in-game UI": ui_version,
    "README": readme_version,
}
if len(set(versions.values())) != 1:
    details = ", ".join(f"{name}={value}" for name, value in versions.items())
    raise SystemExit(f"Version mismatch: {details}")

expected_tag = f"v{project_version}"
expected_apk = f"grand-conquest-v{project_version}.apk"
if readme_release_tag != expected_tag:
    raise SystemExit(f"README release tag mismatch: expected {expected_tag}, got {readme_release_tag}")
if readme_apk != expected_apk:
    raise SystemExit(f"README APK filename mismatch: expected {expected_apk}, got {readme_apk}")

if not export_code.isdigit() or int(export_code) < 1:
    raise SystemExit("Android version code must be a positive integer")

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}).")
, readme, "README release tag")
readme_apk = required(r'^\*\*Release APK:\*\* \x60([^\x60]+)\x60$', readme, "README release APK")

digit_map = str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789")
ui_version = ui_version.translate(digit_map)

versions = {
    "project.godot": project_version,
    "Android export preset": export_version,
    "in-game UI": ui_version,
    "README": readme_version,
}
if len(set(versions.values())) != 1:
    details = ", ".join(f"{name}={value}" for name, value in versions.items())
    raise SystemExit(f"Version mismatch: {details}")

expected_tag = f"v{project_version}"
expected_apk = f"grand-conquest-v{project_version}.apk"
if readme_release_tag != expected_tag:
    raise SystemExit(f"README release tag mismatch: expected {expected_tag}, got {readme_release_tag}")
if readme_apk != expected_apk:
    raise SystemExit(f"README APK filename mismatch: expected {expected_apk}, got {readme_apk}")

if not export_code.isdigit() or int(export_code) < 1:
    raise SystemExit("Android version code must be a positive integer")

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}).")
, readme, "README release APK")

digit_map = str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789")
ui_version = ui_version.translate(digit_map)

versions = {
    "project.godot": project_version,
    "Android export preset": export_version,
    "in-game UI": ui_version,
    "README": readme_version,
}
if len(set(versions.values())) != 1:
    details = ", ".join(f"{name}={value}" for name, value in versions.items())
    raise SystemExit(f"Version mismatch: {details}")

expected_tag = f"v{project_version}"
expected_apk = f"grand-conquest-v{project_version}.apk"
if readme_release_tag != expected_tag:
    raise SystemExit(f"README release tag mismatch: expected {expected_tag}, got {readme_release_tag}")
if readme_apk != expected_apk:
    raise SystemExit(f"README APK filename mismatch: expected {expected_apk}, got {readme_apk}")

if not export_code.isdigit() or int(export_code) < 1:
    raise SystemExit("Android version code must be a positive integer")

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}).")
, readme, "README release tag")
readme_apk = required(r'^\*\*Release APK:\*\* \x60([^\x60]+)\x60$', readme, "README release APK")

digit_map = str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789")
ui_version = ui_version.translate(digit_map)

versions = {
    "project.godot": project_version,
    "Android export preset": export_version,
    "in-game UI": ui_version,
    "README": readme_version,
}
if len(set(versions.values())) != 1:
    details = ", ".join(f"{name}={value}" for name, value in versions.items())
    raise SystemExit(f"Version mismatch: {details}")

expected_tag = f"v{project_version}"
expected_apk = f"grand-conquest-v{project_version}.apk"
if readme_release_tag != expected_tag:
    raise SystemExit(f"README release tag mismatch: expected {expected_tag}, got {readme_release_tag}")
if readme_apk != expected_apk:
    raise SystemExit(f"README APK filename mismatch: expected {expected_apk}, got {readme_apk}")

if not export_code.isdigit() or int(export_code) < 1:
    raise SystemExit("Android version code must be a positive integer")

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}).")
