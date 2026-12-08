#!/usr/bin/env python3
"""Build a lightweight equirectangular historical country map valid on 1939-09-01.

The boundary data comes from CShapes 2.0 (CC BY-NC-SA 4.0).
This script downloads only the dated features needed by the game and writes
a simplified JSON file to data/world_1939.json.
"""
from __future__ import annotations

import argparse
import colorsys
import hashlib
import json
import math
import os
import sys
import struct
import zlib
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

from shapely.affinity import translate
from shapely.geometry import Polygon, box
from shapely.validation import make_valid

ROOT = Path(__file__).resolve().parents[1]
SEED_FILE = ROOT / "data" / "countries.json"
OUTPUT_FILE = ROOT / "data" / "world_1939.json"
OUTPUT_MAP_IMAGE = ROOT / "data" / "world_1939_map.png"
FEATURE_SERVER = (
    "https://services1.arcgis.com/DIcffHalFljSYvfk/arcgis/rest/services/"
    "Map_uten_landegrenser_WFL1/FeatureServer/18/query"
)
OFFICIAL_SOURCE = "https://icr.ethz.ch/data/cshapes/"
CITATION = (
    "Schvitz, Guy, Seraina Rüegger, Luc Girardin, Lars-Erik Cederman, "
    "Nils Weidmann, and Kristian Skrede Gleditsch (2022), "
    "'Mapping The International System, 1886-2017: The CShapes 2.0 Dataset', "
    "Journal of Conflict Resolution 66(1): 144-161."
)

ALIASES = {
    "canada": "CAN",
    "united states": "USA",
    "united states of america": "USA",
    "mexico": "MEX",
    "brazil": "BRA",
    "argentina": "ARG",
    "united kingdom": "GBR",
    "great britain": "GBR",
    "britain": "GBR",
    "united kingdom of great britain and ireland": "GBR",
    "united kingdom of great britain and northern ireland": "GBR",
    "france": "FRA",
    "french republic": "FRA",
    "germany": "GER",
    "germany (prussia)": "GER",
    "german empire": "GER",
    "german reich": "GER",
    "deutsches reich": "GER",
    "poland": "POL",
    "polish republic": "POL",
    "republic of poland": "POL",
    "poland (second republic)": "POL",
    "second polish republic": "POL",
    "soviet union": "SOV",
    "ussr": "SOV",
    "u.s.s.r.": "SOV",
    "union of soviet socialist republics": "SOV",
    "russia (soviet union)": "SOV",
    "italy": "ITA",
    "italy/sardinia": "ITA",
    "kingdom of italy": "ITA",
    "spain": "ESP",
    "sweden": "SWE",
    "turkey": "TUR",
    "turkey (ottoman empire)": "TUR",
    "republic of turkey": "TUR",
    "iran": "IRN",
    "iran (persia)": "IRN",
    "persia": "IRN",
    "china": "CHN",
    "republic of china": "CHN",
    "india": "IND",
    "british india": "IND",
    "india, british": "IND",
    "japan": "JPN",
    "empire of japan": "JPN",
    "egypt": "EGY",
    "kingdom of egypt": "EGY",
    "south africa": "SAF",
    "union of south africa": "SAF",
    "australia": "AUS",
}
MAJOR_IDS = {
    "CAN", "USA", "MEX", "BRA", "ARG", "GBR", "FRA", "GER", "POL",
    "SOV", "ITA", "ESP", "SWE", "TUR", "IRN", "CHN", "IND", "JPN",
    "EGY", "SAF", "AUS",
}
WIDTH = 1000.0
HEIGHT = 500.0
MAX_MERCATOR_LAT = 85.05112878
MAP_IMAGE_WIDTH = 4096
MAP_IMAGE_HEIGHT = 2048
MAP_IMAGE_SCALE = MAP_IMAGE_WIDTH / WIDTH
SIMPLIFY_TOLERANCE = 0.65


def normalize_name(value: str) -> str:
    return " ".join(value.strip().lower().replace("&", "and").split())


def stable_id(name: str, gwcode: Any) -> str:
    alias = ALIASES.get(normalize_name(name))
    if alias:
        return alias
    try:
        if gwcode is not None and str(gwcode).strip():
            return f"GW{int(float(gwcode))}"
    except (TypeError, ValueError):
        pass
    digest = hashlib.sha1(name.encode("utf-8")).hexdigest()[:8].upper()
    return f"X{digest}"


def project(lon: float, lat: float) -> tuple[float, float]:
    """Project longitude/latitude or EPSG:3857 coordinates to a 2:1 world map."""
    if abs(lon) > 180.0 or abs(lat) > 90.0:
        radius = 6378137.0
        lon = math.degrees(lon / radius)
        mercator_y = max(-math.pi, min(math.pi, lat / radius))
        lat = math.degrees(2.0 * math.atan(math.exp(mercator_y)) - math.pi / 2.0)

    lat = max(-90.0, min(90.0, lat))
    x = (lon + 180.0) / 360.0 * WIDTH
    y = (90.0 - lat) / 180.0 * HEIGHT
    return x, y


def unwrap_ring(raw: list[list[float]]) -> list[tuple[float, float]]:
    """Convert EPSG:3857 rings to equirectangular map space and unwrap the dateline."""
    radius = 6378137.0
    world_half = math.pi * radius
    world_width = world_half * 2.0
    points: list[tuple[float, float]] = []

    for coordinate in raw:
        if not isinstance(coordinate, (list, tuple)) or len(coordinate) < 2:
            continue

        x_m = float(coordinate[0])
        y_m = max(-world_half, min(world_half, float(coordinate[1])))
        x = ((x_m + world_half) % world_width) / world_width * WIDTH
        if points:
            previous_x = points[-1][0]
            while x - previous_x > WIDTH * 0.5:
                x -= WIDTH
            while x - previous_x < -WIDTH * 0.5:
                x += WIDTH

        latitude = math.degrees(
            2.0 * math.atan(math.exp(y_m / radius)) - math.pi / 2.0
        )
        y = (90.0 - latitude) / 180.0 * HEIGHT
        points.append((x, y))

    # GeoJSON rings repeat their first coordinate at the end. Shapely closes
    # rings itself, so drop the duplicate while preserving the unwrapped path.
    if len(points) > 1 and math.dist(points[0], points[-1]) < 1e-8:
        points.pop()
    return points


def iter_polygons(geometry):
    """Yield Polygon members from Polygon/MultiPolygon/GeometryCollection."""
    if geometry.is_empty:
        return
    if geometry.geom_type == "Polygon":
        yield geometry
        return
    if hasattr(geometry, "geoms"):
        for member in geometry.geoms:
            yield from iter_polygons(member)


def ring_to_json(ring) -> list[list[float]]:
    # Exclude Shapely's repeated closing coordinate; Godot closes outlines.
    coordinates = list(ring.coords)
    if len(coordinates) > 1 and coordinates[0] == coordinates[-1]:
        coordinates.pop()
    return [[round(float(x), 2), round(float(y), 2)] for x, y in coordinates]


def perpendicular_distance_sq(point, start, end) -> float:
    dx = end[0] - start[0]
    dy = end[1] - start[1]
    if dx == 0.0 and dy == 0.0:
        return (point[0] - start[0]) ** 2 + (point[1] - start[1]) ** 2
    t = ((point[0] - start[0]) * dx + (point[1] - start[1]) * dy) / (dx * dx + dy * dy)
    t = max(0.0, min(1.0, t))
    nearest_x = start[0] + t * dx
    nearest_y = start[1] + t * dy
    return (point[0] - nearest_x) ** 2 + (point[1] - nearest_y) ** 2


def simplify(points: list[tuple[float, float]], tolerance: float) -> list[list[float]]:
    if len(points) < 4:
        return [[round(x, 2), round(y, 2)] for x, y in points]
    keep = {0, len(points) - 1}
    stack = [(0, len(points) - 1)]
    threshold = tolerance * tolerance
    while stack:
        first, last = stack.pop()
        maximum = threshold
        index = -1
        for candidate in range(first + 1, last):
            distance = perpendicular_distance_sq(points[candidate], points[first], points[last])
            if distance > maximum:
                maximum = distance
                index = candidate
        if index >= 0:
            keep.add(index)
            stack.append((first, index))
            stack.append((index, last))
    result = [[round(points[i][0], 2), round(points[i][1], 2)] for i in sorted(keep)]
    if result and result[0] != result[-1]:
        result.append(result[0])
    return result


def polygon_area(ring: list[list[float]]) -> float:
    if len(ring) < 3:
        return 0.0
    area = 0.0
    for index in range(len(ring)):
        next_index = (index + 1) % len(ring)
        x1, y1 = ring[index]
        x2, y2 = ring[next_index]
        area += x1 * y2 - x2 * y1
    return abs(area) * 0.5


def fallback_center(polygons: list[dict[str, Any]]) -> list[float]:
    largest = max(polygons, key=lambda item: polygon_area(item["outer"]), default=None)
    if not largest:
        return [WIDTH / 2.0, HEIGHT / 2.0]
    points = largest["outer"]
    xs = [point[0] for point in points]
    ys = [point[1] for point in points]
    return [round((min(xs) + max(xs)) / 2.0, 2), round((min(ys) + max(ys)) / 2.0, 2)]


def country_color(name: str) -> str:
    digest = hashlib.sha1(name.encode("utf-8")).digest()
    hue = int.from_bytes(digest[:2], "big") / 65535.0
    red, green, blue = colorsys.hsv_to_rgb(hue, 0.30, 0.72)
    return "#{:02x}{:02x}{:02x}".format(
        round(red * 255), round(green * 255), round(blue * 255)
    )


def fetch_features(map_date: str) -> list[dict[str, Any]]:
    where = (
        f"gwsdate <= date '{map_date}' AND "
        f"(gwedate >= date '{map_date}' OR gwedate IS NULL)"
    )
    headers = {
        "User-Agent": "GrandConquest-HistoricalMapBuilder/0.6.0",
        "Accept": "application/geo+json, application/json",
    }

    # Fetch IDs first, then request geometry in small batches. A single
    # world-sized GeoJSON response repeatedly timed out in CI before the game
    # could even import the map. Batched requests cap response size and allow
    # ArcGIS to simplify each polygon before it is transferred.
    id_params = {
        "where": where,
        "returnIdsOnly": "true",
        "f": "json",
    }
    id_url = FEATURE_SERVER + "?" + urllib.parse.urlencode(id_params)
    id_request = urllib.request.Request(id_url, headers=headers)
    with urllib.request.urlopen(id_request, timeout=60) as response:
        id_payload = json.loads(response.read().decode("utf-8-sig"))

    if isinstance(id_payload, dict) and id_payload.get("error"):
        raise RuntimeError(f"ArcGIS ID query failed: {id_payload['error']}")
    object_ids = id_payload.get("objectIds", []) if isinstance(id_payload, dict) else []
    if not object_ids:
        raise RuntimeError(
            "The historical boundary query returned no feature IDs. "
            "The build refuses to replace it with a modern or approximate map."
        )

    batch_size = 25
    features: list[dict[str, Any]] = []
    print(
        f"Fetching {len(object_ids)} dated CShapes features "
        f"in batches of {batch_size}..."
    )
    for offset in range(0, len(object_ids), batch_size):
        batch_ids = object_ids[offset:offset + batch_size]
        params = {
            "objectIds": ",".join(str(value) for value in batch_ids),
            "outFields": "FID,cntry_name,area,capname,caplong,caplat,gwcode,gwsdate,gwedate",
            "returnGeometry": "true",
            "outSR": "3857",
            "geometryPrecision": "2",
            "maxAllowableOffset": "5000",
            "f": "geojson",
        }
        url = FEATURE_SERVER + "?" + urllib.parse.urlencode(params)
        request = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(request, timeout=60) as response:
            payload = json.loads(response.read().decode("utf-8-sig"))

        if isinstance(payload, dict) and payload.get("error"):
            raise RuntimeError(f"ArcGIS geometry batch failed: {payload['error']}")
        batch_features = payload.get("features", []) if isinstance(payload, dict) else []
        if len(batch_features) != len(batch_ids):
            raise RuntimeError(
                f"ArcGIS returned {len(batch_features)} of {len(batch_ids)} "
                f"requested country features in batch starting at {offset}."
            )
        features.extend(batch_features)
        print(f"Fetched {len(features)} / {len(object_ids)} CShapes features.")

    return features

def load_seed() -> dict[str, dict[str, Any]]:
    if not SEED_FILE.exists():
        return {}
    with SEED_FILE.open("r", encoding="utf-8") as file:
        data = json.load(file)
    return {
        str(country.get("id")): country
        for country in data.get("countries", [])
        if isinstance(country, dict) and country.get("id")
    }


def convert_feature(feature: dict[str, Any], seeds: dict[str, dict[str, Any]]) -> dict[str, Any] | None:
    props = feature.get("properties") or {}
    source_name = str(props.get("cntry_name") or "").strip()
    if not source_name:
        return None

    country_id = stable_id(source_name, props.get("gwcode"))
    geometry = feature.get("geometry") or {}
    geometry_type = geometry.get("type")
    coordinates = geometry.get("coordinates") or []
    if geometry_type == "Polygon":
        source_polygons = [coordinates]
    elif geometry_type == "MultiPolygon":
        source_polygons = coordinates
    else:
        return None

    world_clip = box(0.0, 0.0, WIDTH, HEIGHT)
    converted_polygons: list[dict[str, Any]] = []
    total_area = 0.0

    for source_polygon in source_polygons:
        if not source_polygon:
            continue

        outer_points = unwrap_ring(source_polygon[0])
        if len(outer_points) < 3:
            continue
        outer_center_x = sum(point[0] for point in outer_points) / len(outer_points)

        hole_points: list[list[tuple[float, float]]] = []
        for source_hole in source_polygon[1:]:
            hole = unwrap_ring(source_hole)
            if len(hole) < 3:
                continue
            hole_center_x = sum(point[0] for point in hole) / len(hole)
            shift_x = round((outer_center_x - hole_center_x) / WIDTH) * WIDTH
            hole_points.append([(x + shift_x, y) for x, y in hole])

        try:
            polygon = Polygon(outer_points, hole_points)
            if not polygon.is_valid:
                polygon = make_valid(polygon)

            # Split dateline-crossing geometry into clean fragments on the
            # left and right map edges instead of drawing it across the world.
            for world_shift in (-WIDTH, 0.0, WIDTH):
                candidate = translate(polygon, xoff=world_shift)
                clipped = candidate.intersection(world_clip)
                if clipped.is_empty:
                    continue
                if not clipped.is_valid:
                    clipped = make_valid(clipped)
                clean_geometry = clipped.simplify(
                    SIMPLIFY_TOLERANCE,
                    preserve_topology=True
                )
                if not clean_geometry.is_valid:
                    clean_geometry = make_valid(clean_geometry)

                for clean_polygon in iter_polygons(clean_geometry):
                    if clean_polygon.area < 0.025:
                        continue
                    outer = ring_to_json(clean_polygon.exterior)
                    if len(outer) < 3:
                        continue
                    holes = [
                        ring_to_json(interior)
                        for interior in clean_polygon.interiors
                        if len(interior.coords) >= 4
                    ]
                    converted_polygons.append({"outer": outer, "holes": holes})
                    total_area += clean_polygon.area
        except Exception as error:
            print(
                f"Skipping invalid polygon for {source_name}: {error}",
                file=sys.stderr,
            )
            continue

    if not converted_polygons:
        return None

    seed = seeds.get(country_id, {})
    capital_name = str(props.get("capname") or seed.get("capital") or "")
    capital_position = None
    try:
        cap_lon = float(props.get("caplong"))
        cap_lat = float(props.get("caplat"))
        if math.isfinite(cap_lon) and math.isfinite(cap_lat):
            capital_position = list(project(cap_lon, cap_lat))
    except (TypeError, ValueError):
        pass

    label_position = capital_position or fallback_center(converted_polygons)
    name = str(seed.get("name") or source_name)
    short_name = str(seed.get("short") or source_name)
    color = str(seed.get("color") or country_color(source_name))
    return {
        "id": country_id,
        "name": name,
        "source_name": source_name,
        "short": short_name,
        "capital": str(seed.get("capital") or capital_name),
        "capital_source_name": capital_name,
        "capital_position": capital_position or [],
        "label": label_position,
        "map_label": country_id in MAJOR_IDS or total_area >= 4200.0,
        "area": round(total_area, 2),
        "color": color,
        "gwcode": props.get("gwcode"),
        "valid_from": props.get("gwsdate"),
        "valid_to": props.get("gwedate"),
        "polygons": converted_polygons,
    }


def _convert_features(
    source_features: list[dict[str, Any]],
    seeds: dict[str, dict[str, Any]],
) -> list[dict[str, Any]]:
    countries_by_id: dict[str, dict[str, Any]] = {}
    for feature in source_features:
        converted = convert_feature(feature, seeds)
        if converted is None:
            continue
        country_id = converted["id"]
        if country_id not in countries_by_id:
            countries_by_id[country_id] = converted
        else:
            existing = countries_by_id[country_id]
            existing["polygons"].extend(converted["polygons"])
            existing["area"] = round(
                float(existing.get("area", 0.0)) + float(converted.get("area", 0.0)), 2
            )
            if not existing.get("capital_position") and converted.get("capital_position"):
                existing["capital_position"] = converted["capital_position"]
                existing["label"] = converted["label"]
    return sorted(
        countries_by_id.values(),
        key=lambda item: float(item.get("area", 0.0)),
        reverse=True,
    )


def _png_chunk(chunk_type: bytes, payload: bytes) -> bytes:
    checksum = zlib.crc32(chunk_type + payload) & 0xFFFFFFFF
    return struct.pack(">I", len(payload)) + chunk_type + payload + struct.pack(">I", checksum)


def build_country_map_image(
    countries: list[dict[str, Any]],
    output_path: Path = OUTPUT_MAP_IMAGE,
) -> None:
    """Rasterize the static 4K RGBA map with only Python's standard library."""
    width, height = MAP_IMAGE_WIDTH, MAP_IMAGE_HEIGHT
    pixels = bytearray(width * height * 4)

    def pixel_ring(ring: list[list[float]]) -> list[tuple[float, float]]:
        return [
            (max(0.0, min(float(width), float(p[0]) * MAP_IMAGE_SCALE)),
             max(0.0, min(float(height), float(p[1]) * MAP_IMAGE_SCALE)))
            for p in ring
        ]

    def paint_polygon(ring: list[list[float]], color: tuple[int, int, int, int]) -> None:
        points = pixel_ring(ring)
        if len(points) < 3:
            return

        # Active-edge scan conversion: visit each polygon edge once, then update
        # only the edges that cross the current scanline. This avoids re-walking
        # every vertex for every row of a large country.
        edge_table: dict[int, list[tuple[float, float, int]]] = {}
        y_min = height
        y_max = -1

        previous = points[-1]
        for current in points:
            x1, y1 = previous
            x2, y2 = current
            previous = current

            if abs(y2 - y1) < 1e-9:
                continue

            if y1 < y2:
                low_x, low_y, high_x, high_y = x1, y1, x2, y2
            else:
                low_x, low_y, high_x, high_y = x2, y2, x1, y1

            first_y = max(0, math.ceil(low_y - 0.5))
            end_y = min(height, math.ceil(high_y - 0.5))
            if end_y <= first_y:
                continue

            slope = (high_x - low_x) / (high_y - low_y)
            first_scan_y = first_y + 0.5
            first_x = low_x + (first_scan_y - low_y) * slope
            edge_table.setdefault(first_y, []).append((first_x, slope, end_y))
            y_min = min(y_min, first_y)
            y_max = max(y_max, end_y)

        if y_max <= y_min:
            return

        active_edges: list[list[float | int]] = []
        rgba = bytes(color)
        for y in range(y_min, y_max):
            for first_x, slope, end_y in edge_table.get(y, []):
                active_edges.append([first_x, slope, end_y])

            active_edges = [edge for edge in active_edges if int(edge[2]) > y]
            if not active_edges:
                continue

            active_edges.sort(key=lambda edge: float(edge[0]))
            row_offset = y * width * 4
            for index in range(0, len(active_edges) - 1, 2):
                start_x = max(0, math.ceil(float(active_edges[index][0]) - 0.5))
                end_x = min(width, math.ceil(float(active_edges[index + 1][0]) - 0.5))
                if end_x > start_x:
                    start = row_offset + start_x * 4
                    end = row_offset + end_x * 4
                    pixels[start:end] = rgba * (end_x - start_x)

            for edge in active_edges:
                edge[0] = float(edge[0]) + float(edge[1])
    def draw_line(ring: list[list[float]], color: tuple[int, int, int, int]) -> None:
        points = pixel_ring(ring)
        if len(points) < 2:
            return
        rgba = bytes(color)
        for index, point in enumerate(points):
            nxt = points[(index + 1) % len(points)]
            x0, y0 = round(point[0]), round(point[1])
            x1, y1 = round(nxt[0]), round(nxt[1])
            dx, dy = abs(x1 - x0), -abs(y1 - y0)
            sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
            error = dx + dy
            while True:
                for oy in (-1, 0, 1):
                    py = y0 + oy
                    if not 0 <= py < height:
                        continue
                    for ox in (-1, 0, 1):
                        px = x0 + ox
                        if 0 <= px < width:
                            offset = (py * width + px) * 4
                            pixels[offset:offset + 4] = rgba
                if x0 == x1 and y0 == y1:
                    break
                twice = 2 * error
                if twice >= dy:
                    error += dy
                    x0 += sx
                if twice <= dx:
                    error += dx

    def parse_color(value: str) -> tuple[int, int, int, int]:
        raw = str(value).strip().lstrip("#")
        try:
            if len(raw) != 6:
                raise ValueError("invalid color")
            return (int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16), 255)
        except ValueError:
            return (113, 134, 154, 255)

    for country in countries:
        fill = parse_color(str(country.get("color", "#71869a")))
        for polygon in country.get("polygons", []):
            paint_polygon(polygon.get("outer", []), fill)
            for hole in polygon.get("holes", []):
                paint_polygon(hole, (0, 0, 0, 0))

    for country in countries:
        for polygon in country.get("polygons", []):
            draw_line(polygon.get("outer", []), (9, 24, 39, 238))

    output_path.parent.mkdir(parents=True, exist_ok=True)
    compressor = zlib.compressobj(level=9)
    with output_path.open("wb") as file:
        file.write(b"\x89PNG\r\n\x1a\n")
        header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
        file.write(_png_chunk(b"IHDR", header))
        for y in range(height):
            start = y * width * 4
            row = b"\x00" + bytes(pixels[start:start + width * 4])
            compressed = compressor.compress(row)
            if compressed:
                file.write(_png_chunk(b"IDAT", compressed))
        file.write(_png_chunk(b"IDAT", compressor.flush()))
        file.write(_png_chunk(b"IEND", b""))


def build(map_date: str) -> dict[str, Any]:
    seeds = load_seed()
    source_features = fetch_features(map_date)
    countries = _convert_features(source_features, seeds)
    ids = {country["id"] for country in countries}
    boundary_date = map_date
    historical_note = "Country boundaries valid on the scenario start date."

    # Some historical sovereignty tables record Poland's last pre-invasion
    # boundary interval as ending on 31 August. If so, use the eve-of-invasion
    # snapshot for the whole political map and state this explicitly.
    if "GER" not in ids or "POL" not in ids:
        from datetime import date, timedelta
        previous_date = (date.fromisoformat(map_date) - timedelta(days=1)).isoformat()
        previous_countries = _convert_features(fetch_features(previous_date), seeds)
        previous_ids = {country["id"] for country in previous_countries}
        if "GER" in previous_ids and "POL" in previous_ids:
            countries = previous_countries
            ids = previous_ids
            boundary_date = previous_date
            historical_note = (
                "The full boundary snapshot uses the eve-of-invasion date "
                f"{previous_date}; the playable scenario begins on {map_date}."
            )

    if "GER" not in ids or "POL" not in ids:
        names = sorted({
            str((feature.get("properties") or {}).get("cntry_name", ""))
            for feature in source_features
        })
        raise RuntimeError(
            "The dated data did not resolve Germany and Poland to GER/POL. "
            f"Resolved IDs include: {', '.join(sorted(ids)[:30])}. "
            f"Source names include: {', '.join(names[:90])}"
        )
    if len(countries) < 40:
        raise RuntimeError(
            f"Only {len(countries)} country features were returned; refusing to publish an incomplete map."
        )

    return {
        "scenario_date": map_date,
        "boundary_date": boundary_date,
        "historical_note": historical_note,
        "projection": "Equirectangular (longitude/latitude; antimeridian split)",
        "source": "CShapes 2.0",
        "source_url": OFFICIAL_SOURCE,
        "citation": CITATION,
        "license": "CC BY-NC-SA 4.0 (data only; project code remains MIT)",
        "country_count": len(countries),
        "countries": countries,
    }

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--date", default=os.environ.get("MAP_DATE", "1939-09-01"))
    parser.add_argument(
        "--refresh",
        action="store_true",
        help="Fetch a fresh dated snapshot from CShapes instead of using the pinned local snapshot.",
    )
    args = parser.parse_args()
    if len(args.date) != 10 or args.date[4] != "-" or args.date[7] != "-":
        parser.error("--date must use YYYY-MM-DD format")

    try:
        payload = None
        if OUTPUT_FILE.exists() and not args.refresh:
            try:
                cached_payload = json.loads(OUTPUT_FILE.read_text(encoding="utf-8"))
                cached_countries = cached_payload.get("countries", [])
                cached_ids = {str(country.get("id", "")) for country in cached_countries}
                if (
                    cached_payload.get("scenario_date") == args.date
                    and cached_payload.get("source") == "CShapes 2.0"
                    and len(cached_countries) >= 40
                    and {"GER", "POL"}.issubset(cached_ids)
                ):
                    payload = cached_payload
                    print(
                        f"Using pinned CShapes 2.0 snapshot: "
                        f"{len(cached_countries)} countries for {args.date}."
                    )
            except (OSError, json.JSONDecodeError, AttributeError, TypeError):
                payload = None

        if payload is None:
            payload = build(args.date)

        OUTPUT_FILE.parent.mkdir(parents=True, exist_ok=True)
        with OUTPUT_FILE.open("w", encoding="utf-8") as file:
            json.dump(payload, file, ensure_ascii=False, separators=(",", ":"))
        size_kb = OUTPUT_FILE.stat().st_size / 1024.0
        build_country_map_image(payload["countries"])
        image_kb = OUTPUT_MAP_IMAGE.stat().st_size / 1024.0
        print(
            f"Built data/world_1939.json: {payload['country_count']} countries, "
            f"{size_kb:.1f} KiB, boundary snapshot {payload['boundary_date']} "
            f"for scenario {args.date}."
        )
        print(
            f"Built data/world_1939_map.png: {MAP_IMAGE_WIDTH}x{MAP_IMAGE_HEIGHT}, "
            f"{image_kb:.1f} KiB."
        )
        print(payload["historical_note"])
        print("Resolved major countries:", ", ".join(
            c["source_name"] for c in payload["countries"] if c["id"] in MAJOR_IDS
        ))
        return 0
    except Exception as error:
        print(f"Historical map build failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
