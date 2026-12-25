"""Synthetic protocol and isolation tests. No game or Windows API invocation."""
from pathlib import Path
import runpy
import tempfile
import unittest

api = runpy.run_path(str(Path(__file__).with_name("player-view.py")))
ready = {"width":1280,"height":720}
command = api["command"]
publish = api["publish"]


class Controls(unittest.TestCase):
    def test_limits(self):
        rows = [{"ticks":3600,"keys":["W","SHIFT"],"look":[16384,-16384],"mouse":["LMB"]},
                {"ticks":3600,"click":[1279,719],"shot":True}]
        self.assertEqual(command(999999, rows, ready)["steps"], rows)
        for invalid in ([], rows+[{"ticks":1}], [{"ticks":1}]*121):
            with self.assertRaises(ValueError):
                command(1, invalid, ready)
        for number in (0,1000000):
            with self.assertRaises(ValueError):
                command(number, rows, ready)

    def test_injection(self):
        for invalid in ({"ticks":0},{"ticks":True},{"ticks":3601},{"click":[1280,0]},
                        {"keys":["ALT"]},{"mouse":["F"]},{"look":[-16385,2]},
                        {"click":[2,2],"keys":["W"]},{"keys":["A","A"]},{"shot":1},
                        {"click":[1,-1]}, {"script":"invalid"}):
            with self.assertRaises(ValueError):
                command(1, [{"ticks":1, **invalid}], ready)

    def test_location(self):
        root=api["EVIDENCE"]
        self.assertEqual(api["evidence"](root/"view-01"),root/"view-01")
        for invalid in (root,root.parent/"dist",root/"foo"/".."/"bar",root/"foo:stream"):
            with self.assertRaises(ValueError):
                api["evidence"](invalid)


class Files(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.out = self.root/"new"
        self.out.mkdir()
        self.prev = self.root/"old"
        self.prev.mkdir()
        (self.prev/"commands").mkdir()
        publish(self.prev/"session.json",dict(folder=self.prev.as_posix(),kind=api["KIND"],token="t",sha256="ABC",first_id=1))
        publish(self.prev/"ready.json",ready)
        shift = self.prev/"shift"
        shift.mkdir()
        self.slot = shift/"journey-0.save"
        self.slot.write_bytes(b"synthetic slot")
        self.done = dict(ok=True, token="t", sha256="ABC",last_id=10,saves=api["saves"](shift))

    def test_reopen(self):
        publish(self.prev/"finished.json",self.done)
        self.assertEqual(api["reopen"](self.prev,self.out,"ABC"),11)
        (self.out/"shift"/self.slot.name).write_bytes(b"new")
        self.assertEqual(self.slot.read_bytes(),b"synthetic slot")
        self.assertFalse((self.out/"session.json").exists())

    def test_changed(self):
        publish(self.prev/"finished.json",self.done)
        with self.assertRaises(ValueError):
            api["reopen"](self.prev,self.out,"OTHER")
        self.slot.write_bytes(b"edited")
        with self.assertRaises(ValueError):
            api["reopen"](self.prev,self.out,"ABC")

    def test_unfinished(self):
        with self.assertRaises(FileNotFoundError):
            api["reopen"](self.prev,self.out,"ABC")
        publish(self.prev/"finished.json",dict(self.done,ok=False))
        with self.assertRaises(ValueError):
            api["reopen"](self.prev,self.out,"ABC")

    def test_journal(self):
        data = command(1,[dict(ticks=60,shot=True)],ready)
        publish(self.prev/"commands"/"000001.json", data)
        self.assertEqual(api["state"](self.prev)["state"],"busy")
        files=["000001-001.png","000001.png"]
        rec=dict(id=1,steps=1,ticks=60,files=files,active_sec=1,wall_ms=100)
        publish(self.prev/"000001.json", rec)
        with self.assertRaises(FileNotFoundError):
            api["receipt"](self.prev,data,ready)
        for name in files:
            (self.prev/name).write_bytes(b"\x89PNG\r\n\x1a\n"+bytes(8)+(1280).to_bytes(4,"big")+(720).to_bytes(4,"big"))
        self.assertEqual(api["receipt"](self.prev,data,ready),rec)
        self.assertEqual(api["state"](self.prev)["state"],"ready")
        data["steps"][0]["ticks"]=61
        with self.assertRaises(ValueError):
            api["receipt"](self.prev,data,ready)


if __name__ == "__main__":
    unittest.main()
