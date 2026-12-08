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
import time
import urllib.parse
import urllib.request
from pathlib import Path
from time import perf_counter
from typing import Any

from PIL import Image, ImageDraw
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

LOCALIZED_NAMES = {
    "afghanistan": "افغانستان",
    "albania": "آلبانی",
    "austria": "اتریش",
    "belgium": "بلژیک",
    "bhutan": "بوتان",
    "bolivia": "بولیوی",
    "bulgaria": "بلغارستان",
    "chile": "شیلی",
    "colombia": "کلمبیا",
    "costa rica": "کاستاریکا",
    "cuba": "کوبا",
    "czechoslovakia": "چکسلواکی",
    "denmark": "دانمارک",
    "dominican republic": "جمهوری دومینیکن",
    "ecuador": "اکوادور",
    "el salvador": "السالوادور",
    "estonia": "استونی",
    "ethiopia": "اتیوپی",
    "finland": "فنلاند",
    "greece": "یونان",
    "guatemala": "گواتمالا",
    "haiti": "هائیتی",
    "honduras": "هندوراس",
    "hungary": "مجارستان",
    "iraq": "عراق",
    "ireland": "ایرلند",
    "latvia": "لتونی",
    "liberia": "لیبریا",
    "lithuania": "لیتوانی",
    "luxembourg": "لوکزامبورگ",
    "mongolia": "مغولستان",
    "nepal": "نپال",
    "netherlands": "هلند",
    "new zealand": "نیوزیلند",
    "nicaragua": "نیکاراگوئه",
    "norway": "نروژ",
    "panama": "پاناما",
    "paraguay": "پاراگوئه",
    "peru": "پرو",
    "philippines": "فیلیپین",
    "portugal": "پرتغال",
    "romania": "رومانی",
    "saudi arabia": "عربستان سعودی",
    "siam": "سیام",
    "switzerland": "سوئیس",
    "tannu tuva": "تانو تووا",
    "thailand": "تایلند",
    "uruguay": "اروگوئه",
    "venezuela": "ونزوئلا",
    "yemen": "یمن",
    "yugoslavia": "یوگسلاوی",
    "dutch east indies": "هند شرقی هلند",
    "french indochina": "هندوچین فرانسه",
    "belgian congo": "کنگوی بلژیک",
    "portuguese timor": "تیمور پرتغال",
    "manchukuo": "مانچوکوئو",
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
    """Download every matching historical feature page, never a partial map."""
    where = (
        f"gwsdate <= date '{map_date}' AND "
        f"(gwedate >= date '{map_date}' OR gwedate IS NULL)"
    )
    page_size = 1000
    headers = {
        "User-Agent": "GrandConquest-HistoricalMapBuilder/0.7.0",
        "Accept": "application/geo+json, application/json",
    }
    all_features: list[dict[str, Any]] = []
    offset = 0
    page_number = 0

    while True:
        params = {
            "where": where,
            "outFields": "FID,cntry_name,area,capname,caplong,caplat,gwcode,gwsdate,gwedate",
            "returnGeometry": "true",
            "outSR": "3857",
            "geometryPrecision": "2",
            "resultRecordCount": str(page_size),
            "resultOffset": str(offset),
            "orderByFields": "FID ASC",
            "f": "geojson",
        }
        url = FEATURE_SERVER + "?" + urllib.parse.urlencode(params)
        request = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(request, timeout=90) as response:
            payload = json.loads(response.read().decode("utf-8-sig"))

        if isinstance(payload, dict) and payload.get("error"):
            raise RuntimeError(f"ArcGIS query failed: {payload['error']}")
        page = payload.get("features", []) if isinstance(payload, dict) else []
        if not page:
            break

        page_number += 1
        all_features.extend(page)
        print(
            f"[map] ArcGIS page {page_number}: {len(page)} features "
            f"(total {len(all_features)})",
            flush=True,
        )
        offset += len(page)
        exceeded = bool(payload.get("exceededTransferLimit", False))
        if not exceeded and len(page) < page_size:
            break
        if page_number >= 20:
            raise RuntimeError("ArcGIS pagination exceeded 20 pages; refusing an incomplete map.")

    if not all_features:
        raise RuntimeError(
            "The historical boundary query returned no features. "
            "The build refuses to replace it with a modern or approximate map."
        )
    return all_features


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
    localized_name = LOCALIZED_NAMES.get(normalize_name(source_name), source_name)
    name = str(seed.get("name") or localized_name)
    short_name = str(seed.get("short") or localized_name)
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


def build_country_map_image(
    countries: list[dict[str, Any]],
    output_path: Path = OUTPUT_MAP_IMAGE,
) -> None:
    """Rasterize the 4K RGBA atlas with Pillow's native drawing implementation."""
    started = perf_counter()
    width, height = MAP_IMAGE_WIDTH, MAP_IMAGE_HEIGHT
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)

    def pixel_ring(ring: list[list[float]]) -> list[tuple[int, int]]:
        return [
            (
                round(max(0.0, min(float(width), float(point[0]) * MAP_IMAGE_SCALE))),
                round(max(0.0, min(float(height), float(point[1]) * MAP_IMAGE_SCALE))),
            )
            for point in ring
        ]

    def parse_color(value: str) -> tuple[int, int, int, int]:
        raw = str(value).strip().lstrip("#")
        try:
            if len(raw) != 6:
                raise ValueError("invalid color")
            return (int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16), 255)
        except ValueError:
            return (113, 134, 154, 255)

    # Fill land first and clear polygon holes to transparent ocean. Drawing to
    # an RGBA image writes the alpha channel directly; this preserves holes.
    for country in countries:
        fill = parse_color(str(country.get("color", "#71869a")))
        for polygon in country.get("polygons", []):
            outer = pixel_ring(polygon.get("outer", []))
            if len(outer) >= 3:
                draw.polygon(outer, fill=fill)
            for raw_hole in polygon.get("holes", []):
                hole = pixel_ring(raw_hole)
                if len(hole) >= 3:
                    draw.polygon(hole, fill=(0, 0, 0, 0))

    # Draw national boundaries after all fills so neighbouring polygons cannot
    # paint over the shared outline.
    border_color = (9, 24, 39, 238)
    for country in countries:
        for polygon in country.get("polygons", []):
            outer = pixel_ring(polygon.get("outer", []))
            if len(outer) >= 2:
                draw.line(outer + [outer[0]], fill=border_color, width=3, joint="curve")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(output_path, format="PNG", optimize=False, compress_level=6)
    print(
        f"[map] Pillow atlas rasterized and compressed in {perf_counter() - started:.1f}s",
        flush=True,
    )

def build(map_date: str) -> dict[str, Any]:
    build_started = perf_counter()
    seeds = load_seed()
    print(f"[map] Fetching CShapes boundaries for {map_date}", flush=True)
    fetch_started = perf_counter()
    source_features = fetch_features(map_date)
    print(
        f"[map] Downloaded {len(source_features)} features in "
        f"{perf_counter() - fetch_started:.1f}s",
        flush=True,
    )
    conversion_started = perf_counter()
    countries = _convert_features(source_features, seeds)
    print(
        f"[map] Converted {len(countries)} countries in "
        f"{perf_counter() - conversion_started:.1f}s",
        flush=True,
    )
    ids = {country["id"] for country in countries}
    boundary_date = map_date
    historical_note = "Country boundaries valid on the scenario start date."

    # Some historical sovereignty tables record Poland's last pre-invasion
    # boundary interval as ending on 31 August. If so, use the eve-of-invasion
    # snapshot for the whole political map and state this explicitly.
    if "GER" not in ids or "POL" not in ids:
        from datetime import date, timedelta
        previous_date = (date.fromisoformat(map_date) - timedelta(days=1)).isoformat()
        print(
            f"[map] Germany/Poland missing for {map_date}; checking the eve-of-invasion snapshot {previous_date}",
            flush=True,
        )
        previous_features = fetch_features(previous_date)
        previous_countries = _convert_features(previous_features, seeds)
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
    print(
        f"[map] Historical geometry validated in {perf_counter() - build_started:.1f}s",
        flush=True,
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
    args = parser.parse_args()
    if len(args.date) != 10 or args.date[4] != "-" or args.date[7] != "-":
        parser.error("--date must use YYYY-MM-DD format")

    try:
        total_started = perf_counter()
        payload = build(args.date)
        OUTPUT_FILE.parent.mkdir(parents=True, exist_ok=True)
        print("[map] Writing validated historical geometry JSON", flush=True)
        with OUTPUT_FILE.open("w", encoding="utf-8") as file:
            json.dump(payload, file, ensure_ascii=False, separators=(",", ":"))
        size_kb = OUTPUT_FILE.stat().st_size / 1024.0
        print("[map] Rendering the 4096x2048 country atlas", flush=True)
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
        print(f"[map] Total build time: {perf_counter() - total_started:.1f}s", flush=True)
        print("Resolved major countries:", ", ".join(
            c["source_name"] for c in payload["countries"] if c["id"] in MAJOR_IDS
        ))
        return 0
    except Exception as error:
        print(f"Historical map build failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
