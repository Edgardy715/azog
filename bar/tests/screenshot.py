#!/usr/bin/env python3
"""Pure screenshot path, filename and geometry contracts; no desktop access."""
from datetime import datetime
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location(
    "screenshot", Path(__file__).resolve().parents[1] / "services/screenshot.py")
screenshot = importlib.util.module_from_spec(spec)
spec.loader.exec_module(screenshot)


class ScreenshotTests(unittest.TestCase):
    def test_picture_directory_and_home_fallback(self):
        self.assertEqual(screenshot.screenshot_dir("/tmp/Pictures with spaces", "/tmp/home"),
                         Path("/tmp/Pictures with spaces/Screenshots"))
        for pictures in ("", None, "relative/Pictures"):
            with self.subTest(pictures=pictures):
                self.assertEqual(screenshot.screenshot_dir(pictures, "/tmp/home"),
                                 Path("/tmp/home/Pictures/Screenshots"))

    def test_filename_is_precise_and_collision_resistant(self):
        first = datetime(2026, 11, 28, 16, 5, 9, 123456)
        self.assertEqual(screenshot.filename(first), "azog-20261128-160509-123456.png")
        self.assertNotEqual(screenshot.filename(first),
                            screenshot.filename(first.replace(microsecond=123457)))

    def test_crop_box_is_clamped_to_the_image(self):
        self.assertEqual(screenshot.crop_box(10, 20, 100, 50, 1920, 1080), "100x50+10+20")
        self.assertEqual(screenshot.crop_box(-5, -5, 20, 20, 1920, 1080), "15x15+0+0")
        self.assertEqual(screenshot.crop_box(1900, 1070, 100, 100, 1920, 1080), "20x10+1900+1070")
        self.assertEqual(screenshot.crop_box(10.4, 9.6, 99.8, 50.2, 1920, 1080), "100x50+10+10")

    def test_empty_selection_is_rejected(self):
        for box in ((0, 0, 0, 10), (5, 5, 10, 0), (2000, 0, 10, 10), (0, 0, -10, 10)):
            with self.subTest(box=box), self.assertRaises(ValueError):
                screenshot.crop_box(*box, 1920, 1080)


if __name__ == "__main__":
    unittest.main()
