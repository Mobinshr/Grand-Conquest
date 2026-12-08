from __future__ import annotations

import math
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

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


    def test_known_historical_country_names_are_localized(self) -> None:
        outer = [
            web_mercator(-10.0, 10.0),
            web_mercator(10.0, 10.0),
            web_mercator(10.0, -10.0),
            web_mercator(-10.0, -10.0),
            web_mercator(-10.0, 10.0),
        ]
        feature = {
            "properties": {
                "cntry_name": "Afghanistan",
                "gwcode": 700,
                "caplong": 69.2,
                "caplat": 34.5,
            },
            "geometry": {"type": "Polygon", "coordinates": [outer]},
        }
        country = builder.convert_feature(feature, {})
        self.assertIsNotNone(country)
        self.assertEqual(country["name"], "افغانستان")
        self.assertEqual(country["short"], "افغانستان")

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
                with Image.open(output) as atlas:
                    self.assertEqual(atlas.mode, "RGBA")
                    self.assertEqual(atlas.size, (512, 256))
                    self.assertEqual(atlas.getpixel((500, 128)), (255, 0, 0, 255))
                    self.assertEqual(
                        atlas.getpixel((504, 128))[3],
                        0,
                        "Polygon holes must stay transparent.",
                    )
                    self.assertEqual(atlas.getpixel((256, 128))[3], 0)
        finally:
            (
                builder.MAP_IMAGE_WIDTH,
                builder.MAP_IMAGE_HEIGHT,
                builder.MAP_IMAGE_SCALE,
            ) = original_size


if __name__ == "__main__":
    unittest.main(verbosity=2)
