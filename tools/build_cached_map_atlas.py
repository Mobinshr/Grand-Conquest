#!/usr/bin/env python3
"""Build the 4K atlas from the pinned CShapes snapshot without network access."""
from __future__ import annotations

import json

from build_historical_map import OUTPUT_FILE, OUTPUT_MAP_IMAGE, build_country_map_image


def main() -> int:
    if not OUTPUT_FILE.is_file():
        raise SystemExit("Pinned data/world_1939.json is missing.")
    payload = json.loads(OUTPUT_FILE.read_text(encoding="utf-8"))
    countries = payload.get("countries", [])
    ids = {str(country.get("id", "")) for country in countries}
    if (
        payload.get("source") != "CShapes 2.0"
        or payload.get("scenario_date") != "1939-09-01"
        or len(countries) != 171
        or not {"GER", "POL"}.issubset(ids)
    ):
        raise SystemExit("Pinned 1939 CShapes snapshot failed validation.")

    build_country_map_image(countries)
    print(
        f"Built {OUTPUT_MAP_IMAGE.relative_to(OUTPUT_FILE.parent.parent)} "
        f"from {len(countries)} pinned CShapes countries "
        f"({OUTPUT_MAP_IMAGE.stat().st_size / 1024.0:.1f} KiB).",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
