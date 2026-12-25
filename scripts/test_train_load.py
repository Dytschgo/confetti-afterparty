"""Offline synthetic receipt checks. No Win32 access or application launch."""
import ctypes as c
from copy import deepcopy
import unittest

from train_load import Counters, engine_receipt, process_receipt, measurement


def report():
    readings = dict(static=333, peak_static=777, video=0, texture=0, buffer=0)
    return dict(empty_viewport=False, load=dict(
        probe_entry=10, game_start=12, game_ready=47, stage_start=48, stage_ready=98,
        first_draw=200, samples_complete=300, first_draw_bytes=readings,
        samples_complete_bytes=deepcopy(readings)))


class Receipts(unittest.TestCase):
    def test_process(self):
        self.assertEqual(c.sizeof(Counters), 8 + 9*c.sizeof(c.c_void_p))
        launch = dict(ws=1, peak_ws=4, private=3, peak_commit=8)
        last = dict(point="exited", ws=0, peak_ws=11, private=0, peak_commit=15)
        actual = process_receipt(999, [launch, last])
        self.assertEqual(actual["os_peak_working_set_bytes"], 11)
        self.assertEqual(actual["os_peak_commit_bytes"], 15)
        self.assertEqual(actual["sampled_max_private_bytes"], 3)
        self.assertFalse(actual["peaks_are_lower_bounds"])
        self.assertTrue(process_receipt(999, [launch, {"error": 5}])["peaks_are_lower_bounds"])
        self.assertIsNone(process_receipt(999, [{"error": 5}])["os_peak_commit_bytes"])
        self.assertEqual(process_receipt(999, [launch, {"error": 5}])["os_peak_commit_bytes"], 8)

    def test_stages(self):
        data = report()
        actual = engine_receipt(data, 400)
        self.assertEqual(actual["initial_game_us"], 35)
        self.assertEqual(actual["express_build_including_view_us"], 50)
        self.assertEqual(actual["ready_to_first_draw_us"], 102)
        self.assertEqual(actual["engine_to_first_draw_us"], 200)
        self.assertIsNone(actual["replacement_view_setup_us"])
        self.assertIsNone(actual["snapshots_bytes"]["first_draw"]["video"])
        self.assertEqual(actual["snapshots_bytes"]["samples_complete"]["peak_static"], 777)
        data["pulse_detail"] = True
        data["load"].update(replacement_start=100, replacement_ready=170)
        self.assertEqual(engine_receipt(data, 400)["replacement_view_setup_us"], 70)

    def test_empty_and_bad_marks(self):
        data = report()
        data["empty_viewport"] = True
        for key in ("game_start", "game_ready", "stage_start", "stage_ready"):
            del data["load"][key]
        self.assertIsNone(engine_receipt(data, 400)["express_build_including_view_us"])
        with self.assertRaises(ValueError):
            engine_receipt(data, 275)
        for key, value in (("first_draw", 9), ("game_ready", -1), ("stage_ready", True)):
            bad = report()
            bad["load"][key] = value
            with self.assertRaises(ValueError):
                engine_receipt(bad, 400)
        bad = report()
        bad["load"]["first_draw_bytes"]["video"] = -1
        with self.assertRaises(ValueError):
            engine_receipt(bad, 400)

    def test_result(self):
        data = report()
        data.update(window=[1280,720], viewport=[1280,720], texture_size=[1280,720], low=True, route="standing/walking/sweep",
                    stage=8, gpu="fixture", vsync_mode=0)
        trace = []
        for index, pose in enumerate(("standing", "walking", "sweep")):
            start = 210 + 20*index
            data[pose] = dict(start_us=start, last_draw_us=start+10, frames=2)
            for i in range(2):
                trace.append(dict(frame=i, pose=pose, ms=.005, gpu_ms=.002*i))

        def read(d, rows):
            return measurement(d, rows, 400, "1280x720-low", False, False)

        actual = read(data, trace)
        self.assertEqual(actual["poses"]["sweep"]["elapsed_us"], 10)
        self.assertEqual(actual["poses"]["walking"]["viewport_gpu_p95_ms"], .002)
        for key, value in (("window",[1920,1080]), ("viewport",[640,360]), ("stage",7),
                           ("low",False), ("collector_hz",60), ("simulation_hz",60)):
            with self.assertRaises(ValueError):
                read(dict(data, **{key:value}), trace)
        for key, value in (("start_us",215), ("last_draw_us",239), ("frames",1)):
            bad = deepcopy(data)
            bad["walking"][key] = value
            with self.assertRaises(ValueError):
                read(bad, trace)
        for key, value in (("frame",9), ("ms",.006), ("gpu_ms",-1), ("end_us",210)):
            bad = deepcopy(trace)
            bad[0][key] = value
            with self.assertRaises(ValueError):
                read(data, bad)
        with self.assertRaises(ValueError):
            read(data, trace + trace[:1])
        car = dict(data, collector_hz=60, save_window=True, route="seated")
        self.assertTrue(measurement(car, trace, 400, "1280x720-low", False, True)["save_window"])


if __name__ == "__main__":
    unittest.main()
