#!/usr/bin/env python3
"""Validate the generated September 1939 geometry and raster atlas."""
from __future__ import annotations

import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
JSON_PATH = ROOT / "data" / "world_1939.json"
PNG_PATH = ROOT / "data" / "world_1939_map.png"


def fail(message: str) -> None:
    raise SystemExit(f"Historical map validation failed: {message}")


if not JSON_PATH.is_file() or JSON_PATH.stat().st_size < 10_000:
    fail("world_1939.json is missing or unexpectedly small")
if not PNG_PATH.is_file() or PNG_PATH.stat().st_size < 50_000:
    fail("world_1939_map.png is missing or unexpectedly small")

with JSON_PATH.open("r", encoding="utf-8") as handle:
    payload = json.load(handle)

if payload.get("scenario_date") != "1939-09-01":
    fail("scenario date must remain 1939-09-01")
countries = payload.get("countries")
if not isinstance(countries, list) or len(countries) < 40:
    fail("the historical map must contain at least 40 countries")

ids = [str(country.get("id", "")) for country in countries]
if len(ids) != len(set(ids)) or any(not country_id for country_id in ids):
    fail("country IDs must be present and unique")
for required_id in ("GER", "POL", "GBR", "FRA", "SOV"):
    if required_id not in ids:
        fail(f"required scenario country {required_id} is missing")

polygon_count = 0
vertex_count = 0
for country in countries:
    polygons = country.get("polygons", [])
    if not isinstance(polygons, list) or not polygons:
        fail(f"{country.get('id')} has no polygons")
    for polygon in polygons:
        outer = polygon.get("outer", [])
        if not isinstance(outer, list) or len(outer) < 3:
            fail(f"{country.get('id')} has an invalid outer ring")
        for ring in [outer, *polygon.get("holes", [])]:
            if not isinstance(ring, list) or len(ring) < 3:
                fail(f"{country.get('id')} has an invalid interior ring")
            for point in ring:
                if not isinstance(point, list) or len(point) != 2:
                    fail(f"{country.get('id')} has a malformed coordinate")
                x, y = float(point[0]), float(point[1])
                if not math.isfinite(x) or not math.isfinite(y):
                    fail(f"{country.get('id')} has a non-finite coordinate")
                if not (-0.01 <= x <= 1000.01 and -0.01 <= y <= 500.01):
                    fail(f"{country.get('id')} has a coordinate outside the world map")
                vertex_count += 1
        polygon_count += 1

with PNG_PATH.open("rb") as handle:
    header = handle.read(29)
if len(header) != 29 or header[:8] != b"\x89PNG\r\n\x1a\n":
    fail("atlas is not a valid PNG header")
width, height, bit_depth, color_type = struct.unpack(">IIBB", header[16:26])
if (width, height, bit_depth, color_type) != (4096, 2048, 8, 6):
    fail("atlas must be a 4096x2048 RGBA PNG")

print(
    f"Historical map validated: {len(countries)} countries, "
    f"{polygon_count} polygons, {vertex_count} vertices, {width}x{height} RGBA atlas."
)
