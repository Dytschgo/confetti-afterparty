"""Check the offline report boundary without Godot, a browser, or a network."""

from html.parser import HTMLParser
import json
from pathlib import Path
import runpy
import unittest


render = runpy.run_path(str(Path(__file__).with_name("economy_chart.py")))["render"]


class Document(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.scripts = []
        self.external = []
        self.feed(html)
        self.close()

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)
        if tag == "script":
            self.scripts.append([attributes, ""])
        if "src" in attributes or "href" in attributes:
            self.external.append(tag)

    def handle_data(self, data):
        if self.lasttag == "script":
            self.scripts[-1][1] += data


class EconomyChartTests(unittest.TestCase):
    def test_report_labels_are_inert_and_round_trip(self):
        label = '</ScRiPt><img src="external"><script>alert("oops")</script> & \u2028🎉'
        report = {"schema_version": 1, "sp": {"label": label}, "cash": {"lines": []}}
        doc = Document(render(report))
        self.assertEqual(doc.external, [])
        data, program = doc.scripts
        self.assertEqual(data[0]["type"], "application/json")
        self.assertEqual(json.loads(data[1]), report)
        self.assertNotIn("<", data[1])
        self.assertNotIn(label, program[1])

    def test_skip_large_transaction_logs_without_changing_the_export(self):
        line = {"events": ["raw transaction"] * 1000, "steps": [{"label": "checkpoint"}]}
        report = {"schema_version": 1, "cash": {"lines": [line]}}
        html = render(report)
        self.assertNotIn("raw transaction", html)
        self.assertEqual(len(line["events"]), 1000)
        self.assertEqual(json.loads(Document(html).scripts[0][1])["cash"]["lines"],
                         [{"steps": line["steps"]}])

    def test_preserve_partial_fittings_and_unavailable_outcomes(self):
        # The inline report drops transaction logs. These checkpoint details
        # must survive without adding stops that only another shopper visited.
        step = {"pct": 35, "levels": {"motor": 2}, "halves": {"motor": True}, "tunes": 1}
        report = {
            "schema_version": 1,
            "measurement_notes": ["Existing saves may need migration."],
            "sp": {"lines": [{"reached": {"full_tree": None}, "rewards": {"clear": 3}}]},
            "cash": {"lines": [{"works": [step]}, {"works": []}]},
        }
        self.assertEqual(json.loads(Document(render(report)).scripts[0][1]), report)

    def test_reject_unreadable_data(self):
        with self.assertRaises(ValueError):
            render({"schema_version": -1})
        with self.assertRaises(ValueError):
            render({"schema_version": 1, "cash": {"lines": [{"margin": float("nan")}]}})


if __name__ == "__main__":
    unittest.main()
