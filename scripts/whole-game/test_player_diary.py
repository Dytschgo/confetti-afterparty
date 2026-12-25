"""Synthetic journals and PNG boundaries only. No game, saves or decoder."""
import json
import os
from pathlib import Path
import runpy
import sys
import tempfile
import unittest
from unittest.mock import patch

api = runpy.run_path(str(Path(__file__).with_name("player-diary.py")))
SHA = "A"*64
FRAME = b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR\0\0\x05\0\0\0\x02\xd0\0\0\0\0IEND\xaeB\x60\x82"


def write(file, data):
    file.write_text(json.dumps(data), encoding="utf-8")


def change(file, **fields):
    mtime = file.stat().st_mtime_ns
    write(file,dict(json.loads(file.read_text()), **fields))
    os.utime(file, ns=(mtime,mtime))


class Diary(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name).resolve()/"evidence"
        self.a, self.b, self.out = [root/name for name in ("one","two","index")]
        for n, folder in enumerate((self.a,self.b),1):
            cmds = folder/"commands"
            cmds.mkdir(parents=True)
            write(folder/"session.json",dict(kind="private-player-view-v1",revision="abcdef0",folder=folder.as_posix(),
                  token=str(n),first_id=n,resume=n>1,parent=str(self.a) if n>1 else None,sha256=SHA,
                  dimensions=[1280,720],probe=SHA,private_desktop=True,audio="Dummy",fixed_hz=60))
            (folder/"000000.png").write_bytes(FRAME)
            write(folder/"ready.json",dict(first_id=n,resume=n>1,width=1280,height=720))
            name = f"{n:06d}"
            write(cmds/(name+".json"),dict(id=n,steps=[dict(ticks=10,click=[4,5],shot=True),
                      dict(ticks=50,keys=["W","SHIFT"],mouse=["LMB"],look=[-5,21])]))
            files = [name+"-001.png",name+".png"]
            for file in files:
                (folder/file).write_bytes(FRAME)
            write(folder/(name+".json"),dict(id=n,ticks=60,steps=2,active_sec=1,physics_hz=60,wall_ms=1130,files=files))
            write(folder/"finished.json",dict(ok=True,exit=0,foreground_samples=10,clip_same=True,token=str(n),
                  sha256=SHA,source_sha256=SHA,copy_sha256=SHA,last_id=n))
            for filename,delay in [("session.json",0),("ready.json",2),("commands/"+name+".json",7),
                                   (name+".json",9),("finished.json",12)]:
                when=1700000000+20*n+delay
                os.utime(folder/filename,(when,when))

    def build(self):
        return api["build"]([self.a,self.b], self.out)

    def test_clocks_and_links(self):
        data = self.build()
        self.assertEqual((data["active_s"],data["engine_wall_s"],data["elapsed_s"]), (2,2.26,32))
        self.assertEqual(data["sessions"][1]["gap_s"],8)
        text = api["markdown"](data)
        for label in ("Clean restart","../one/000000.png","../two/000002-001.png","click 4,5","W+SHIFT+LMB look -5,21"):
            self.assertIn(label,text)

    def verified_input(self, until=None):
        replay = runpy.run_path(str(Path(__file__).with_name("player-replay.py")))
        digest = replay["view"]["digest"](Path(__file__).with_name("player-view.gd.txt"))
        for folder in (self.a, self.b):
            change(folder/"session.json", probe=digest)
        return replay, replay["plan"]([self.a, self.b], self.out, until)

    def test_replay_writes_nothing_in_check_mode(self):
        with patch("subprocess.Popen", side_effect=AssertionError("process in dry run")):
            replay, trace = self.verified_input()
            args = ["player-replay", str(self.a), str(self.b), "--check"]
            with patch.object(sys, "argv", args), patch("builtins.print"):
                replay["main"]()
        self.assertEqual((trace["commands"], trace["ticks"]), (2, 120))
        self.assertFalse(self.out.exists())
        pairs = replay["compare"](trace, trace)
        self.assertEqual(len(pairs), 6)
        self.assertEqual(pairs[4]["id"], "02/000002-001")
        self.assertTrue(all(p["identical"] for p in pairs))

    def test_replay_cutoff(self):
        replay, trace = self.verified_input(1)
        self.assertEqual((len(trace["sessions"]), trace["commands"], trace["ticks"]), (1, 1, 60))
        for n in (0, -1, 3):
            with self.assertRaises(ValueError):
                replay["plan"]([self.a, self.b], self.out, n)

    def test_replay_mismatched_observer(self):
        replay = runpy.run_path(str(Path(__file__).with_name("player-replay.py")))
        with self.assertRaisesRegex(ValueError, "Observer changed"):
            replay["plan"]([self.a, self.b], self.out, None)

    def test_replay_changed_picture_and_input(self):
        from copy import deepcopy
        replay, before = self.verified_input()
        after = deepcopy(before)
        action = after["sessions"][1]["commands"][0]
        action["frames"][0]["sha256"] = "E" * 64
        self.assertEqual([v["id"] for v in replay["compare"](before, after) if not v["identical"]],
                         ["02/000002-001"])
        action["steps"][0]["click"] = [7, 10]
        with self.assertRaisesRegex(ValueError, "Different gesture"):
            replay["compare"](before, after)

    def test_replay_wrong_viewport(self):
        from copy import deepcopy
        replay, before = self.verified_input()
        after = deepcopy(before)
        after["sessions"][0]["dimensions"] = [1920, 1080]
        with self.assertRaisesRegex(ValueError, "Viewport"):
            replay["compare"](before, after)

    def test_orphan(self):
        with self.assertRaises(ValueError):
            api["build"]([self.b],self.out)

    def test_mixed_revision(self):
        change(self.b/"session.json",revision="bbbbbbb")
        with self.assertRaises(ValueError):
            self.build()

    def test_unclean_exit(self):
        change(self.b/"finished.json",ok=False)
        with self.assertRaises(ValueError):
            self.build()

    def test_copy_changed(self):
        change(self.b/"finished.json",copy_sha256="D"*64)
        with self.assertRaises(ValueError):
            self.build()

    def test_command_gap(self):
        (self.a/"commands"/"000001.json").unlink()
        with self.assertRaises(ValueError):
            self.build()

    def test_incorrect_ticks(self):
        change(self.b/"000002.json",ticks=61)
        with self.assertRaises(ValueError):
            self.build()

    def test_missing_frame(self):
        (self.a/"000001.png").unlink()
        with self.assertRaises(FileNotFoundError):
            self.build()

    def test_verify_detects_later_edit(self):
        def invoke(mode):
            with patch.object(sys,"argv",["diary",str(self.a),str(self.b),mode,str(self.out)]),patch("builtins.print"):
                api["main"]()
        invoke("--out")
        invoke("--verify")
        (self.a/"000001.png").write_bytes(FRAME[:-12]+b"changed"+FRAME[-12:])
        with self.assertRaises(ValueError):
            invoke("--verify")


if __name__ == "__main__":
    unittest.main()
