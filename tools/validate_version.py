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

print(f"Grand Conquest version metadata is consistent: {project_version} (versionCode {export_code}).")
