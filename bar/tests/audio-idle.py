#!/usr/bin/env python3
"""Check bridge idle work and deadline wakeups without connecting to host audio."""

import importlib.util
import os
from pathlib import Path
import sys
import threading
import time
import unittest
from unittest.mock import Mock, patch

BRIDGE = Path(__file__).resolve().parents[1] / "services" / "audio_bridge.py"
sys.path.insert(0, str(BRIDGE.parent))
spec = importlib.util.spec_from_file_location("audio_bridge", BRIDGE)
audio = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audio)


class AudioIdleTest(unittest.TestCase):
    def test_idle_waits_for_input_without_polling(self):
        reader, writer = os.pipe()
        timeouts = []
        errors = []
        with os.fdopen(reader, "rb", buffering=0) as stdin, patch.object(audio.sys, "stdin", stdin):
            bridge = audio.Bridge()
            select = bridge.selector.select

            def count_select(timeout=None):
                timeouts.append(timeout)
                return select(timeout)

            bridge.selector.select = count_select
            bridge.update = lambda: None
            bridge.subscribe = lambda: None

            def run():
                try:
                    bridge.run()
                except BaseException as exc:
                    errors.append(exc)

            worker = threading.Thread(target=run)
            worker.start()
            try:
                time.sleep(1.05)
            finally:
                os.close(writer)
                worker.join(timeout=2)
                bridge.selector.close()
            self.assertFalse(worker.is_alive(), "stdin EOF must wake the idle bridge")
            self.assertFalse(errors, errors)
            self.assertEqual(timeouts, [None], f"Idle selector calls: {timeouts}")

    def test_pending_dirty_and_meter_deadlines(self):
        class Done(Exception):
            pass

        for dirty, pending, meters, levels, expected in (
                (0, 0, {}, 0, None),
                (10.5, 0, {}, 0, .5),
                (10.5, 10.035, {}, 0, .035),
                (0, 9, {}, 0, 0),
                (10.5, 0, {"test": object()}, 10, audio.audio_meter.INTERVAL)):
            with self.subTest(dirty=dirty, pending=pending, meters=bool(meters)):
                bridge = audio.Bridge.__new__(audio.Bridge)
                bridge.dirty_at, bridge.pending_at = dirty, pending
                bridge.meters, bridge.last_levels = meters, levels
                bridge.subscription = None
                bridge.update = lambda: None
                bridge.subscribe = lambda: None
                bridge.stop_meter = lambda source: None
                bridge.selector = Mock()
                bridge.selector.select.side_effect = Done
                with patch.object(audio.time, "monotonic", return_value=10):
                    with self.assertRaises(Done):
                        bridge.run()
                timeout = bridge.selector.select.call_args.args[0]
                if expected is None:
                    self.assertIsNone(timeout)
                else:
                    self.assertAlmostEqual(timeout, expected)


if __name__ == "__main__":
    unittest.main()
