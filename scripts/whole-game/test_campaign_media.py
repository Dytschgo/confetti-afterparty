"""Synthetic receipt checks only. No game, encoder, decoder or playback."""
import json
from pathlib import Path
import runpy
import struct
import tempfile
import unittest
from unittest.mock import patch
from contextlib import redirect_stderr
import io

m = runpy.run_path(str(Path(__file__).with_name("campaign-media.py")))


class CampaignMedia(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def make(self, route="journey", slow=False, sparse=False, journal=False):
        path = self.root / "low" / route
        path.mkdir(parents=True)
        fixed = route not in ("frontdesk", "gallery")
        shots = {"door": dict(ms=290, tick=16, draw_us=300000, low=True)}
        game = {"pass": True, "route": route, "staged": route != "journey", "low": True,
                "assisted": True, "timescale": 1, "fixed": fixed, "started_us": 20000, "ended_us": 2020000,
                "wall_ms": 2000, "ticks": 100 if slow else 120,
                "seconds": [[60, 1210000]] if slow else [[60, 1010000], [120, 2010000]],
                "events": [dict(title="Entry", tick=12, draw_us=210000)], "chapters": ["Entry"], "shots": shots}
        frames = [[i*100000, i*4800] for i in range(21)]
        frames[3][1] = frames[2][1]
        if sparse:
            frames = frames[:2]
        cap = dict(frames=frames, rate=48000., samples=100800, started_us=10000, wall_us=2100000,
                   exported=True, driver="Dummy", fault="", dropped=0)
        cfg = dict(fps=10)
        if journal:
            cfg["clock_policy"] = m["CLOCK_POLICY"]
        for name, data in (("observer", cfg), ("campaign", game), ("capture", cap)):
            m["write"](path / (name + ".json"), data)
        (path / "godot.log").write_text("CHAPTER Entry at tick 12 wall_ms 200\nSNAP door (1280, 720) " +
            json.dumps(shots["door"]) + f"\n{route.upper()} PASS {game['ticks']}\n", encoding="utf8")
        # Stub headers/trailers for byte-integrity checks. No image decoding.
        (path / "door.png").write_bytes(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR" + struct.pack(">II",1280,720) + b"IEND\xaeB\x60\x82")
        for i in range(len(frames)):
            (path / f"{i:06d}.jpg").write_bytes(b"\xff\xd8\xff\xc0\0\x08\x08" + struct.pack(">HH",720,1280) + bytes([i])+b"\xff\xd9")
        (path / "master.f32").write_bytes(struct.pack("<ff", .01, .03)*cap["samples"])
        hashes = {}
        for name in ("capture", "observer", *m["ACTORS"][route]):
            source = path / (name+".gd")
            source.write_text(name)
            hashes[name] = m["sha"](source)
        launch = dict(route=route, preset="low", sha256="a"*64, revision="fixture", exit=0,
                      foreground_samples=3, private_desktop=True, clip_same=True, probe=hashes.pop("capture"),
                      observer=hashes.pop("observer"), actors=hashes)
        if journal:
            m["write"](path / "launch.json", launch)
            (path/"draw-clock.jsonl").write_text("".join(json.dumps([i,*pair])+"\n" for i,pair in enumerate(frames)))
        facts = m["validate"](path, route, "low")
        m["write"](path / "receipt.json", dict(**launch, **facts))
        return path

    def test_journal_binding(self):
        folder = self.make(journal=True)
        proof = m["read"](folder/"receipt.json")
        self.assertTrue(m["audit"](folder)["coverage_complete"])
        journal = folder / "draw-clock.jsonl"
        original = journal.read_bytes()
        for body in [original[:-20], b"[8,0,0]"+original[7:], original+b"[21,0,0]"]:
            journal.write_bytes(body)
            with self.assertRaises(ValueError):
                m["audit"](folder)
        journal.write_bytes(original)
        template = (folder/"launch.json").read_bytes()
        first = json.loads(template)
        for key, value in (("sha256","f"*64), ("foreground_samples", 6), ("route","gallery")):
            (folder/"launch.json").write_text(json.dumps(dict(first,**{key:value})))
            with self.assertRaisesRegex(ValueError, "launch identity mismatch"):
                m["audit"](folder)
        (folder/"launch.json").write_bytes(template)
        time = m["read"](folder/"timeline.json")
        time["schema"] = 1
        time.pop("coverage")
        (folder/"timeline.json").write_text(json.dumps(time))
        proof["timeline_sha256"] = m["sha"](folder/"timeline.json")
        (folder/"receipt.json").write_text(json.dumps(proof))
        with self.assertRaisesRegex(ValueError,"incompatible launch schema"):
            m["audit"](folder)

    def test_clocks(self):
        folder = self.make()
        self.assertTrue(m["audit"](folder, "A"*64)["pacing_eligible"])
        self.assertEqual(m["read"](folder/"markers.json"), [["Entry", 12, 210000, 10080]])
        self.assertEqual(m["read"](folder/"timeline.json")["first_frame_at_or_after"], [3])
        _, _, pts, _ = m["plan"](m["read"](folder/"capture.json"), m["read"](folder/"markers.json"))
        self.assertEqual(pts, list(range(0,2100,100)) + [2099])

    def test_chapter_boundaries(self):
        times = [180000, 310000, 560000, 900000]
        marks = [[str(i),i,t,0] for i,t in enumerate([100000,180000,180000,570000,910000])]
        report = m["coverage"](times, marks, 1200000)
        self.assertEqual(report["opening_unsampled_us"], 180000)
        self.assertEqual(report["closing_unsampled_us"], 300000)
        chapters = report["chapters"]
        self.assertEqual([r["sampled_frames"] for r in chapters], [0,0,3,1,0])
        self.assertEqual([r["next_draw_delay_us"] for r in chapters], [80000,0,0,330000,None])
        self.assertEqual([r["first_in_chapter"] for r in chapters], [None,None,0,3,None])
        self.assertTrue(chapters[3]["delayed"])
        holds = report["long_holds"]
        self.assertEqual([h["duration_us"] for h in holds], [310000,340000,300000])
        self.assertTrue(holds[0]["opening"] and holds[-1]["closing"])
        self.assertFalse(m["coverage"]([250000], [["A",0,0,0]], 250000)["chapters"][0]["delayed"])

    def test_sparse_capture_is_retained(self):
        folder = self.make(sparse=True)
        warnings = io.StringIO()
        with redirect_stderr(warnings):
            facts = m["audit"](folder, "A"*64)
        self.assertIn("REVIEW", warnings.getvalue())
        self.assertTrue(facts["pacing_eligible"])
        self.assertFalse(facts["coverage_complete"])
        self.assertEqual((facts["missing_chapters"], facts["long_holds"]), (1,1))
        timeline = m["read"](folder/"timeline.json")
        self.assertIsNone(timeline["coverage"]["chapters"][0]["next_draw_delay_us"])
        self.assertEqual(timeline["coverage"]["long_holds"][0]["duration_us"], 2000000)
        self.assertEqual(m["plan"](m["read"](folder/"capture.json"),
                                  m["read"](folder/"markers.json"))[2], [0,100,2099])

    def test_legacy_receipt(self):
        folder = self.make()
        timeline = m["read"](folder/"timeline.json")
        timeline.pop("coverage")
        timeline["schema"] = 1
        (folder/"timeline.json").write_text(json.dumps(timeline))
        receipt = m["read"](folder/"receipt.json")
        for key in ("long_holds", "missing_chapters", "delayed_chapters", "coverage_complete"):
            receipt.pop(key)
        receipt["timeline_sha256"] = m["sha"](folder/"timeline.json")
        (folder/"receipt.json").write_text(json.dumps(receipt))
        self.assertTrue(m["audit"](folder)["coverage_complete"])
        (folder/"timeline.json").write_text(json.dumps(timeline) + " ")
        with self.assertRaises(ValueError):
            m["audit"](folder)

    def test_mux_probe(self):
        def check(packet=b"10\n0\n", title="Intro", start=0, end=1, audio=1):
            info = dict(chapters=[dict(start_time=start,end_time=end,tags=dict(title=title))],
                        streams=[dict(codec_type="video", duration=1),dict(codec_type="audio",duration=audio)])
            with patch("subprocess.check_output", side_effect=[packet,json.dumps(info)]) as fake:
                m["verify_mux"](self.root, 0, [0,10], dict(muxed_ms=[[0,"Intro"]]), 1)
                packets, meta = (call.args[0] for call in fake.call_args_list)
                self.assertIn("v:0", packets)
                self.assertIn("packet=pts", packets)
                self.assertNotIn("-select_streams", meta)
                self.assertNotIn("packet", " ".join(meta))
        check()
        for err in (dict(packet=b"0\n9\n"),dict(title="Other"),dict(start=.001),dict(end=.999),dict(audio=.90)):
            with self.assertRaises(ValueError):
                check(**err)

    def test_mux_clock_has_origin(self):
        folder = self.make()
        cap = m["read"](folder/"capture.json")
        marks = m["read"](folder/"markers.json")
        # Preserve two gameplay events in JSON at the same millisecond.
        marks += [["Grab",13,210001,10081],["Return",90,1500000,72000]]
        _, _, _, index = m["plan"](cap,marks)
        self.assertEqual(index["muxed_ms"], [[0,"Opening"],[210,"Entry / Grab"],[1500,"Return"]])
        self.assertEqual(len(index["chapters"]), 3)

    def test_drift(self):
        cfg = {"fps": 10}
        for ratio, expected in ((.994, False), (1.004, True), (1.006, False)):
            cap = dict(rate=48000, wall_us=60000000, samples=round(60*48000*ratio),
                       frames=[[s*1000000, round(s*48000*ratio)] for s in range(60)])
            clock = m["clock_report"](cap, cfg)
            self.assertEqual(clock["within_bounds"], expected)
            self.assertEqual(len(clock["six_second_residuals"]), 10)
            self.assertAlmostEqual(clock["audio_drift_ratio"], ratio-1)

    @staticmethod
    def long_run():
        # Oscillator runs 0.3% behind for the first half and catches up.
        # Whole-block observations deliberately repeat across adjacent draws.
        rate, duration = 44100, 600
        frames = []
        for i in range(1, duration*12):
            t = i / 12
            audio = (t-.003*min(t, duration-t))*rate
            frames.append([round(t*1e6), int(audio//4096)*4096])
        cap = dict(rate=rate, wall_us=duration*1000000, samples=duration*rate, frames=frames)
        return cap, dict(fps=15, clock_policy=m["CLOCK_POLICY"])

    def test_adaptive_clock_is_explicit_and_preserves_master(self):
        cap, cfg = self.long_run()
        old = m["clock_report"](cap, {"fps":15})
        self.assertGreater(old["max_audio_residual_s"], .9)
        self.assertFalse(old["within_bounds"])
        aligned = m["clock_report"](cap, cfg)
        self.assertTrue(aligned["within_bounds"])
        self.assertFalse(aligned["alignment"]["uncorrected_within_bounds"])
        self.assertLess(aligned["max_audio_residual_s"], .12)
        anchors = aligned["alignment"]["anchors"]
        self.assertEqual(len(anchors),22)
        self.assertEqual(anchors[0], [0,0])
        self.assertEqual(anchors[-1], [cap["wall_us"],cap["samples"]])
        self.assertGreater(aligned["equal_sample_intervals"],100)
        event = 300000000
        at = round(m["sample_at"](cap, anchors, event))
        self.assertLess(at/cap["rate"], 299.2)
        _, _, pts, info = m["plan"](cap, [["Break", 18000, event, at]], anchors)
        self.assertEqual(info["muxed_ms"][-1], [pts[3599], "Break"])
        self.assertEqual(info["seconds"], 600)
        self.assertEqual(pts[0], 0)
        self.assertEqual(pts[-1], 599999)
        self.assertEqual(len(pts), len(cap["frames"])+1)
        self.assertTrue(all(b>a for a,b in zip(pts,pts[1:])))

    def test_refuse_glitches_and_gaps(self):
        cap, cfg = self.long_run()
        with self.assertRaisesRegex(ValueError,"unknown capture clock"):
            m["clock_report"](cap, dict(cfg,clock_policy="untrusted"))
        with self.assertRaisesRegex(ValueError,"timestamp outside capture"):
            m["sample_at"](cap, None, -1)
        for i in range(2500,2510):
            cap["frames"][i][1]=cap["frames"][2499][1]
        bad = m["clock_report"](cap, cfg)
        self.assertFalse(bad["within_bounds"])
        self.assertGreater(bad["max_audio_residual_s"], .25)
        cap, cfg = self.long_run()
        del cap["frames"][900:1950]
        bad = m["clock_report"](cap, cfg)
        self.assertFalse(bad["within_bounds"])
        self.assertFalse(bad["alignment"]["stable"])
        cap, cfg = self.long_run()
        cap["samples"] += 4*cap["rate"]
        self.assertFalse(m["clock_report"](cap,cfg)["within_bounds"])

    def test_short_receipts_keep_exact_legacy_pts(self):
        path = self.make()
        cap = m["read"](path/"capture.json")
        cfg = m["read"](path/"observer.json")
        self.assertEqual(m["clock_report"](cap, cfg),
                         m["clock_report"](cap, dict(cfg,clock_policy=m["CLOCK_POLICY"])))
        self.assertEqual(m["frame_pts"](cap), [i*100 for i in range(21)])

    def test_eligibility(self):
        for name in ("frontdesk", "gallery", "journey"):
            self.assertFalse(m["audit"](self.make(name, slow=name=="journey"))["pacing_eligible"])

    def test_metadata_faults(self):
        folder = self.make()
        for name, field, bad in [("capture", "dropped", 1), ("capture", "wall_us", 3200000),
                                 ("campaign", "started_us", 0), ("campaign", "seconds", []),
                                 ("campaign", "events", [dict(title="Entry", tick=12, draw_us=400000)]),
                                 ("capture", "frames", [[0, 0], [400000, 0], [1900000, 92000]])]:
            path = folder/(name+".json")
            original = path.read_bytes()
            path.write_text(json.dumps({**json.loads(original), field: bad}))
            with self.assertRaises(ValueError, msg=field):
                m["reconcile"](folder, "journey", "low")
            path.write_bytes(original)

    def test_tampering(self):
        folder = self.make()
        for name in ("capture.gd", "observer.gd", "floor-walk.gd", "door.png", "000003.jpg", "master.f32", "markers.json"):
            path = folder/name
            raw = path.read_bytes()
            at = 11 if name.endswith(".jpg") else 0
            path.write_bytes(raw[:at] + bytes([raw[at]^1]) + raw[at+1:])
            with self.assertRaises(ValueError, msg=name):
                m["audit"](folder)
            path.write_bytes(raw)
        with self.assertRaises(ValueError):
            m["audit"](folder, "b"*64)
        (folder/"000002.jpg").unlink()
        with self.assertRaises(ValueError):
            m["audit"](folder)


if __name__ == "__main__":
    unittest.main()
