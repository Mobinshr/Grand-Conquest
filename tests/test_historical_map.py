from __future__ import annotations

import json
import math
import sys
import struct
import tempfile
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools import build_historical_map as builder  # noqa: E402


RADIUS = 6378137.0


def web_mercator(lon: float, lat: float) -> list[float]:
    latitude = math.radians(lat)
    x = RADIUS * math.radians(lon)
    y = RADIUS * math.log(math.tan(math.pi * 0.25 + latitude * 0.5))
    return [x, y]


class HistoricalMapGeometryTests(unittest.TestCase):
    def test_pinned_1939_snapshot_has_valid_country_geometry_and_4k_atlas(self) -> None:
        snapshot_path = ROOT / "data" / "world_1939.json"
        snapshot = json.loads(snapshot_path.read_text(encoding="utf-8"))
        countries = snapshot.get("countries", [])
        self.assertEqual(snapshot.get("source"), "CShapes 2.0")
        self.assertEqual(snapshot.get("scenario_date"), "1939-09-01")
        self.assertEqual(snapshot.get("country_count"), 171)
        self.assertEqual(len(countries), 171)
        self.assertIn("GER", {country.get("id") for country in countries})
        self.assertIn("POL", {country.get("id") for country in countries})

        polygon_count = 0
        for country in countries:
            for polygon_data in country.get("polygons", []):
                polygon_count += 1
                geometry = builder.Polygon(
                    polygon_data.get("outer", []),
                    polygon_data.get("holes", []),
                )
                self.assertTrue(
                    geometry.is_valid,
                    f"Invalid polygon in {country.get('id')}: {geometry.is_valid}",
                )
                min_x, min_y, max_x, max_y = geometry.bounds
                self.assertGreaterEqual(min_x, -1e-6)
                self.assertLessEqual(max_x, builder.WIDTH + 1e-6)
                self.assertGreaterEqual(min_y, -1e-6)
                self.assertLessEqual(max_y, builder.HEIGHT + 1e-6)
        self.assertGreater(polygon_count, 1000)

        atlas_path = ROOT / "data" / "world_1939_map.png"
        self.assertTrue(atlas_path.is_file(), "The 4K country atlas must be generated.")
        png = atlas_path.read_bytes()
        width, height, depth, color_type = struct.unpack(">IIBB", png[16:26])
        self.assertEqual(
            (width, height, depth, color_type),
            (4096, 2048, 8, 6),
        )

    def test_equirectangular_projection_matches_two_to_one_world(self) -> None:
        self.assertEqual(builder.project(0.0, 0.0), (500.0, 250.0))
        self.assertEqual(builder.project(-180.0, 90.0), (0.0, 0.0))
        self.assertEqual(builder.project(180.0, -90.0), (1000.0, 500.0))

    def test_dateline_country_is_split_at_both_map_edges(self) -> None:
        outer = [
            web_mercator(170.0, -10.0),
            web_mercator(-170.0, -10.0),
            web_mercator(-170.0, 10.0),
            web_mercator(170.0, 10.0),
            web_mercator(170.0, -10.0),
        ]
        # This hole is entirely inside the western half of the unwrapped shape.
        hole = [
            web_mercator(174.0, -3.0),
            web_mercator(178.0, -3.0),
            web_mercator(178.0, 3.0),
            web_mercator(174.0, 3.0),
            web_mercator(174.0, -3.0),
        ]
        feature = {
            "properties": {
                "cntry_name": "Dateline Kingdom",
                "gwcode": 9999,
                "caplong": 179.0,
                "caplat": 0.0,
            },
            "geometry": {
                "type": "Polygon",
                "coordinates": [outer, hole],
            },
        }

        country = builder.convert_feature(feature, {})
        self.assertIsNotNone(country)
        self.assertEqual(country["id"], "GW9999")
        self.assertEqual(len(country["polygons"]), 2)

        widths = []
        hole_count = 0
        for polygon in country["polygons"]:
            xs = [point[0] for point in polygon["outer"]]
            ys = [point[1] for point in polygon["outer"]]
            widths.append(max(xs) - min(xs))
            self.assertGreaterEqual(min(xs), -1e-6)
            self.assertLessEqual(max(xs), builder.WIDTH + 1e-6)
            self.assertGreaterEqual(min(ys), -1e-6)
            self.assertLessEqual(max(ys), builder.HEIGHT + 1e-6)
            hole_count += len(polygon["holes"])
        self.assertLess(max(widths), 60.0)
        self.assertEqual(hole_count, 1)
        self.assertGreater(country["area"], 0.0)

    def test_map_atlas_preserves_land_and_transparent_ocean(self) -> None:
        self.assertEqual(
            (builder.MAP_IMAGE_WIDTH, builder.MAP_IMAGE_HEIGHT),
            (4096, 2048),
        )
        country = {
            "id": "TST",
            "color": "#ff0000",
            "polygons": [{
                "outer": [[970.0, 220.0], [1000.0, 220.0], [1000.0, 280.0],
                          [970.0, 280.0]],
                "holes": [[[980.0, 235.0], [990.0, 235.0], [990.0, 265.0],
                           [980.0, 265.0]]],
            }],
        }
        original_size = (
            builder.MAP_IMAGE_WIDTH,
            builder.MAP_IMAGE_HEIGHT,
            builder.MAP_IMAGE_SCALE,
        )
        try:
            builder.MAP_IMAGE_WIDTH = 512
            builder.MAP_IMAGE_HEIGHT = 256
            builder.MAP_IMAGE_SCALE = 512 / builder.WIDTH
            with tempfile.TemporaryDirectory() as directory:
                output = Path(directory) / "map.png"
                builder.build_country_map_image([country], output)
                png = output.read_bytes()
                self.assertEqual(png[:4], bytes([137, 80, 78, 71]))
                width, height, depth, color_type = struct.unpack(">IIBB", png[16:26])
                self.assertEqual((width, height, depth, color_type), (512, 256, 8, 6))
                chunks = []
                cursor = 8
                while cursor < len(png):
                    length = struct.unpack(">I", png[cursor:cursor + 4])[0]
                    chunk_type = png[cursor + 4:cursor + 8]
                    if chunk_type == b"IDAT":
                        chunks.append(png[cursor + 8:cursor + 8 + length])
                    cursor += 12 + length
                    if chunk_type == b"IEND":
                        break
                raw = zlib.decompress(b"".join(chunks))
                stride = width * 4 + 1

                def pixel(x: int, y: int) -> tuple[int, int, int, int]:
                    offset = y * stride + 1 + x * 4
                    return tuple(raw[offset:offset + 4])

                self.assertEqual(pixel(500, 128), (255, 0, 0, 255))
                self.assertEqual(pixel(504, 128)[3], 0, "Polygon holes must stay transparent.")
                self.assertEqual(pixel(256, 128)[3], 0)
        finally:
            (
                builder.MAP_IMAGE_WIDTH,
                builder.MAP_IMAGE_HEIGHT,
                builder.MAP_IMAGE_SCALE,
            ) = original_size


if __name__ == "__main__":
    unittest.main(verbosity=2)
