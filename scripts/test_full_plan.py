"""Offline coverage contracts for full_plan. No engine, repository history or timing files."""
from collections import Counter
import importlib
import json
from pathlib import PureWindowsPath
import sys
import unittest
from unittest.mock import patch

import check
import check_all
from check_cases import CASES, GATES, LONG, REAL_TIME, SAVE, THEN
import full_plan


class FullPlanTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = check_all.cases()
        cls.plan = full_plan.build(cls.catalog)
        cls.baseline = set(cls.plan["selected"])

    def assert_partition(self, plan, catalog):
        selected, reasons, deferred = plan["selected"], plan["reasons"], plan["deferred"]
        self.assertEqual(json.loads(json.dumps(plan)), plan)
        self.assertEqual(selected, sorted(set(selected)))
        self.assertEqual(set(selected), reasons.keys())
        self.assertFalse(set(selected) & deferred.keys())
        self.assertEqual(set(selected) | deferred.keys(), catalog.keys())
        for label, reason in reasons.items():
            self.assertTrue(reason.strip(), label)
        for label, reason in deferred.items():
            detail, separator, names = reason.partition(" Primary coverage comes from ")
            self.assertTrue(separator and detail.strip(), label)
            self.assertTrue(set(names.rstrip(".").split(", ")) <= reasons.keys(), label)

    def affected(self, *paths):
        plan = full_plan.build(self.catalog, paths)
        self.assert_partition(plan, self.catalog)
        selected = set(plan["selected"])
        self.assertTrue(self.baseline <= selected)
        return selected - self.baseline

    def plan_after_manifest_edit(self, edit):
        # Simulate starting the runner with an already edited check_cases.py.
        # Isolate both the runner and its guard from previously cached modules.
        with patch.dict(sys.modules):
            for module in ("check_cases", "check_all", "check", "full_manifest", "full_plan"):
                sys.modules.pop(module, None)
            edit(importlib.import_module("check_cases"))
            catalog = importlib.import_module("check_all").cases()
            return importlib.import_module("full_plan").build(catalog, ["scripts/check_cases.py"])

    def test_complete_explanation_in_stable_order(self):
        self.assert_partition(self.plan, self.catalog)
        reverse = dict(reversed(self.catalog.items()))
        self.assertEqual(json.dumps(self.plan), json.dumps(full_plan.build(reverse)))
        self.assertTrue(self.plan["deferred"])
        self.assertTrue({"connected_tour", "ember_route", "wallet_cycles"} <= self.plan["deferred"].keys())

    def test_gates_quick_prior_failures_settings_and_recovery(self):
        matrices = {"boss_build", "boss_decisions", "boss_fairness", "boss_melee_duels", "boss_melee_gunners",
                    "deliveries_live"}
        self.assertEqual(set(GATES) - self.baseline, matrices)
        required = set(check.GROUPS["quick"]) | set(check.GROUPS["settings-load"]) | set(CASES["damaged_settings"])
        required.update("""
            machine_bank orbital_link collection_route gallery_voice
            options controls beta_ui moved_mouse_1_3 campaign_money_fit collection_shop collection_economy
            skill_tree_shop skill_point_notice economy_cash economy_sp connected_route_collection
            old_saves old_saves_halls_1 beta_migration concurrent_save door_save quick_floor stage_slots arcade_win_commit
            works_reentry works_retry boss_second_half finale_retry place_choice_1 place_choice_2 place_choice_3
            boss_matchups boss_loadouts boss_tactics boss_telegraphs field_basis
        """.split())
        self.assertFalse(required - self.baseline)
        self.assertEqual(self.baseline & LONG, {"whole_game"})
        self.assertEqual(self.baseline & CASES["whole_game"].keys(), self.baseline & LONG)
        for name in ("whole_game", "whole_game_direct"):
            flags = [SAVE, "--collection-06", "--from=0", "--to=11"]
            if name == "whole_game_direct":
                flags.append("--economy-direct")
            self.assertEqual(self.catalog[name], ("focused/whole_game", flags))
        for name in ("economy_cash", "economy_sp", "field_basis", "boss_matchups", "boss_loadouts",
                     "boss_tactics", "boss_telegraphs", "works_retry", "finale_retry"):
            self.assertEqual(self.catalog[name], (f"focused/{name}", [SAVE]))

    def test_gameplay_is_more_than_visiting_cabinets_or_injecting_a_victory(self):
        proof = """
            checks campaign_bank piles vacuum_suction hotel_doors lobby_first_shift collection_unload
            cash_delta collection_effects stride cast_feedback paper_scan shock_pull skill_cleaning
            collection_maps scale_field speed_same paper_finishes deliveries portrait_hunt
            sunrise_morning garden_works works_winter ocean_sailing neon_encore foundry_crucible
            orbital_strikes tidal_tide tidal_jobs express_schedule aurora_sky ride_collector roller_contact
            game_guide works_ocean works_neon works_foundry works_orbital works_tidal works_express
            factory_host factory_valley works_locks factory_boss boss_tactics boss_loadouts
            one_instruction_rules room_pace ui_art sweep_sound voice_checks
        """
        self.assertFalse(set(proof.split()) - self.baseline)
        self.assertTrue(self.baseline & CASES["parking"].keys())
        self.assertEqual(CASES["boss_melee"].keys() & self.baseline, {"boss_melee_mechanics"})

    def test_one_quit_per_host_alternates_immediate_and_title_exits(self):
        routes = {}
        for label in CASES["quits"].keys() & self.baseline:
            script, args = self.catalog[label]
            self.assertEqual(script, "focused/quits")
            self.assertEqual(args[:2], [SAVE, "--collection-06"])
            menu, run = args[2].removeprefix("--menu="), int(args[3].removeprefix("--run="))
            self.assertEqual(label, f"quit_{menu}_{run}")
            self.assertNotIn(menu, routes)
            routes[menu] = run
        self.assertEqual(routes, {"hotel": 0, "hall": 11, "valley": 0, "boss": 11})
        self.assertIn("quit_hotel_0", self.plan["deferred"]["quit_hotel_11"])
        self.assertIn("quit_hall_11", self.plan["deferred"]["quit_hotel_11"])

    def test_each_card_action_reopens_its_own_save(self):
        ways, actions = Counter(), set()
        self.assertEqual(CASES["card_breaks"].keys() & self.baseline,
                         {"card_hall_ocean_early", "card_lobby_club_restless", "card_orbital_works_close6"})
        for label in CASES["card_breaks"].keys() & self.baseline:
            script, args = self.catalog[label]
            self.assertEqual(script, "focused/card_breaks")
            self.assertIn(label, REAL_TIME)
            self.assertEqual(args.count(THEN), 1)
            first, reopen = args[:args.index(THEN)], args[args.index(THEN)+1:]
            self.assertEqual(first[:2], [SAVE, "--collection-06"])
            self.assertEqual(first[-1], "--facts={out}/facts.json")
            self.assertEqual(reopen, [SAVE, "--collection-06", "--do=check", first[-1]])
            ways[first[2].removeprefix("--way=")] += 1
            actions.add(first[3])
        self.assertEqual(ways, Counter("hall_ocean lobby_club orbital_works".split()))
        self.assertEqual(actions, {"--do=close", "--do=early", "--do=restless"})
        self.assertEqual(self.baseline & CASES["quit_loading"].keys(), {"quit_loading_8_100"})
        self.assertEqual(self.baseline & CASES["quick_changes"].keys(), {"quick_floor"})

    def test_both_the_compact_and_extended_fixtures_restore_the_matrix(self):
        for labels, sources in (
            ("boss_melee_duels boss_melee_gunners", "boss_matchups"),
            ("boss_build", "boss_loadouts"), ("boss_decisions", "boss_tactics"),
            ("boss_fairness", "boss_telegraphs"), ("works_reserve", "works_retry works_reentry"),
            ("finale_saves", "finale_retry"), ("deliveries_live", "whole_game deliveries"),
            ("whole_game_direct", "whole_game economy_sp economy_cash"),
        ):
            originals = set(labels.split())
            for label in originals:
                reason = self.plan["deferred"][label]
                for source in sources.split():
                    self.assertIn(source, reason)
            for name in originals | set(sources.split()):
                path = f"verify/{self.catalog[name][0]}.gd"
                with self.subTest(path=path):
                    self.assertTrue(originals <= self.affected(path) < self.plan["deferred"].keys())

    def test_compact_checks_expand_on_game_changes(self):
        combat = "boss_build boss_melee_duels boss_melee_gunners boss_decisions boss_fairness"
        for path, labels in (
            ("game/factory/boss/proprietor_director.gd", combat),
            ("game/factory/boss/boss_melee.gd", combat),
            ("game/campaign/boss_build.gd", combat),
            ("game/factory/factory_host.gd", "works_reserve finale_saves"),
            ("game/factory/valley/valley_scene.gd", "works_reserve finale_saves"),
            ("game/campaign/profile_records.gd", "works_reserve finale_saves whole_game_direct"),
            ("game/campaign/venue_identity.gd", "whole_game_direct"),
            ("game/campaign/skill_ring.gd", "whole_game_direct boss_build"),
            ("game/campaign/supplies.gd", "whole_game_direct"),
            ("game/campaign/activity_record.gd", "whole_game_direct"),
            ("game/scale/activities/express/stage_junction.gd", "whole_game_direct"),
            ("game/scale/orrery_arcade.gd", "whole_game_direct"),
            ("game/scale/deliveries/director.gd", "deliveries_live"),
            ("game/scale/deliveries/aurora_recipe.gd", "deliveries_live quit_loading_7_2300 card_aurora_express_close5"),
            ("game/scale/maps/tidal/layout.gd", "deliveries_live quit_loading_9_4000"),
            ("game/scale/grand_tour.gd", "deliveries_live whole_game_direct quit_hall_0"),
        ):
            with self.subTest(path=path):
                self.assertTrue(set(labels.split()) <= self.affected(path) < self.plan["deferred"].keys())

    def test_fixture_changes_follow_all_variants_and_transitive_inheritance(self):
        expected = set(CASES["card_breaks"]) | set(CASES["quick_changes"])
        self.assertEqual(self.affected(r"verify\focused\card_breaks.gd.uid"), expected - self.baseline)
        base = self.affected("verify/focused/whole_game.gd")
        for script in ("card_breaks", "quick_changes", "moved_keys", "quits", "watch_list", "whole_game"):
            self.assertTrue(set(CASES[script]) <= base | self.baseline, script)
        self.assertNotIn("map_ocean", base)
        helper = self.affected("verify/focused/room_gallery.gd")
        for script in ("quit_loading", "paper_play", "one_instruction"):
            self.assertTrue(set(CASES[script]) <= helper | self.baseline, script)
        self.assertTrue({"beta_journey", "old_saves_halls_3", "quick_hotel"} <=
                        self.affected("verify/fixtures/old_save_facts.gd"))
        self.assertEqual(self.affected("verify/contract_halls.gd"), {"contract_halls"})

    def test_room_id_route_place_and_incident_transitions(self):
        foundry = self.affected("game/scale/maps/foundry/layout.gd")
        self.assertTrue({"map_foundry", "paper_play_8", "nothing_hangs_8", "one_instruction_8",
                         "delivery_saves_6", "watch_list_6", "room_changes_8_6",
                         "whole_game_4_5", "whole_game_6_7", "moved_shuffle_4_6"} <= foundry)
        self.assertFalse({"map_neon", "delivery_saves_8", "paper_play_6", "quit_boss_1"} & foundry)
        aurora = self.affected("game/scale/deliveries/aurora_recipe.gd")
        self.assertTrue({"map_aurora", "paper_play_7", "delivery_saves_10", "parking_10",
                         "card_aurora_express_early", "whole_game_10_11", "quick_late"} <= aurora)
        self.assertNotIn("card_hall_lobby_early", aurora)

    def test_specialists_follow_shared_edits(self):
        for path, labels in (
            ("ui/campaign_shop.gd", "collection_find campaign_money_fit shot_quote partial_service"),
            ("game/options.gd", "moved_shuffle_0_1 moved_mouse_11_11 paper_play_calm_9"),
            ("game/campaign/skill_ring.gd", "afterglow migrated_q beta_journey"),
            ("ui/passive_cues.gd", "afterglow beta_journey one_instruction_8"),
            ("game/campaign/passive_bank.gd", "afterglow beta_journey watch_list_11"),
            ("assets/audio/passives/magnet.wav.import", "afterglow beta_journey watch_list_11"),
            ("game/campaign/supplies.gd", "wallet_cycles run_economy collection_pacing price_migration"),
            ("game/campaign/journey.gd", "connected_tour whole_game_6_7 old_saves_halls_3"),
            ("game/factory/boss/boss_scene.gd", "boss_replay boss_lessons quit_boss_1"),
            ("game/factory/valley/valley_scene.gd", "works_card works_like_a_hall quit_valley_1"),
            ("game/sounds.gd", "foley collector_audio watch_list_11"),
            ("game/scale/deliveries/director.gd", "nothing_hangs_10 delivery_saves_5"),
        ):
            with self.subTest(path=path):
                added = self.affected(path)
                self.assertTrue(set(labels.split()) <= self.baseline | added)
                self.assertTrue(added < self.plan["deferred"].keys())
        for path, scripts in (
            ("ui/settings_panel.gd", ("moved_keys",)),
            ("default_bus_layout.tres", ("watch_list",)),
            ("ui/room_card.gd", ("card_breaks", "quit_loading", "quick_changes", "room_changes")),
            ("ui/campaign_menus.gd", ("quits",)),
        ):
            added = self.affected(path)
            for script in scripts:
                self.assertTrue(set(CASES[script]) <= self.baseline | added, script)

    def test_material_feedback_is_fresh_and_shared_changes_restore_all_strokes(self):
        self.assertIn("paper_play_calm_9", self.baseline)
        self.assertEqual(self.catalog["paper_play_calm_9"],
                         ("focused/paper_play", [SAVE, "--out={out}", "--room=9", "--low", "--calm"]))
        others = CASES["paper_play"].keys() - self.baseline
        self.assertIn("paper_play_9", others)
        for path in ("game/scale/grand_tour.gd", "game/campaign/venue_link.gd", "game/sounds.gd",
                     "game/scale/tour_audio_director.gd", "assets/audio/foley/paper_peel.wav"):
            with self.subTest(path=path):
                self.assertTrue(others <= self.affected(path) < self.plan["deferred"].keys())

    def test_shared_layout_loading_restores_travel_and_shutdown_probes(self):
        for path in ("game/scale/maps/catalog.gd", "ui/journey_overlay.gd"):
            with self.subTest(path=path):
                added = self.affected(path)
                self.assertTrue({"map_foundry", "map_express", "quick_open", "quit_hall_1"} <= added)
                self.assertLess(added, self.plan["deferred"].keys())
                for script in ("card_breaks", "quit_loading", "quits", "quick_changes", "room_changes", "paper_play"):
                    self.assertTrue(CASES[script].keys() <= self.baseline | added, script)

    def test_suite_and_map_edits_expand_by_dependency_without_forcing_the_matrix(self):
        tooling = ["scripts/check.py", "scripts/check_all.py", "scripts/check_cases.py", "scripts/full_plan.py",
                   "scripts/full_manifest.py", "scripts/test_full_plan.py", "scripts/test_full_runner.py",
                   "scripts/test_stage_slots.py", "scripts/test_runner_dispatch.py", "scripts/release.py",
                   "scripts/test_release.py", "scripts/test_release_full.py", "README.md", "docs/focused-tests.md"]
        self.assertEqual(self.affected(*tooling), set())
        staged = self.affected("verify/focused/whole_game.gd")
        self.assertEqual(self.affected("verify/fixtures/stage_slots.gd.uid"), staged)
        archive = self.affected("verify/fixtures/old_saves_36dc407.json.gz")
        self.assertTrue({"old_saves_halls_2", "old_saves_halls_3"} <= archive < self.plan["deferred"].keys())
        self.assertEqual(self.affected("verify/fixtures/make_old_saves.gd"), archive)
        models = self.affected("scripts/melt_models.gd")
        self.assertTrue({"map_ocean", "architecture_contacts"} <= models < self.plan["deferred"].keys())
        combined = self.affected(*tooling, "scripts/melt_models.gd", "game/scale/maps/catalog.gd",
                                 "ui/journey_overlay.gd", "verify/fixtures/stage_slots.gd",
                                 "verify/focused/stage_slots.gd", "verify/focused/arcade_win_commit.gd",
                                 "verify/focused/whole_game.gd", "verify/focused/collection_maps.gd")
        expected = staged | models | self.affected("game/scale/maps/catalog.gd", "ui/journey_overlay.gd")
        self.assertEqual(combined, expected)
        self.assertLess(combined, self.plan["deferred"].keys())
        for unknown in ("project.godot", "game/unknown_system.gd", "scripts/test_unmapped.py",
                        "verify/fixtures/deleted_helper.gd"):
            with self.subTest(unknown=unknown):
                self.assertEqual(self.affected(*tooling, "ui/journey_overlay.gd", unknown), self.plan["deferred"].keys())

    def test_only_reviewed_build_tools_leave_the_plan_unchanged(self):
        tools = ("scripts/release_imports.py", "scripts/test_release_imports.py",
                 "scripts/playtest.py", "scripts/test_playtest.py",
                 "scripts/check_windows_package.py", "scripts/test_windows_package.py",
                 "scripts/verify-focused.ps1", "scripts/test-focused-selection.ps1",
                 "scripts/verify_windows_game.py", "verify/packaged/windows_game.gd.txt")
        for path in tools:
            with self.subTest(path=path):
                self.assertEqual(full_plan.build(self.catalog, [path]), self.plan)
        self.assertEqual(full_plan.build(self.catalog, map(PureWindowsPath, tools)), self.plan)
        for change in ("game/options.gd", "verify/fixtures/stage_slots.gd"):
            with self.subTest(change=change):
                expected = full_plan.build(self.catalog, [change])
                self.assertEqual(full_plan.build(self.catalog, [*tools, change]), expected)
        for unknown in ("scripts/release_imports_extra.py", "scripts/test_release_import.py",
                        "scripts/check_windows_package_extra.py", "scripts/verify-focused.ps1.uid",
                        "scripts/playtest_runner.py", "scripts/test_playtests.py",
                        "scripts/test_verify_windows_game.py", "scripts/verify_windows_game_extra.py",
                        "scripts/verify_windows_game.py.uid",
                        "verify/packaged/other.gd.txt", "verify/packaged/windows_game.gd",
                        "verify/packaged/windows_game.gd.txt.uid", "verify/fixtures/windows_game.gd.txt",
                        "game/windows_game.gd"):
            with self.subTest(unknown=unknown):
                self.assertEqual(self.affected(*tools, "game/options.gd", unknown), self.plan["deferred"].keys())

    def test_paths_are_additive_and_order_independent(self):
        paths = ["game/options.gd", "ui/skill_tree.gd", "docs/rooms/example.md"]
        a = full_plan.build(self.catalog, paths)
        b = full_plan.build(self.catalog, [PureWindowsPath("UI/skill_tree.gd.uid"), "./game/options.gd"] * 2)
        self.assertEqual(a, b)
        self.assertEqual(self.affected(*paths), self.affected(paths[0]) | self.affected(paths[1]))
        self.assertEqual(self.plan, full_plan.build(self.catalog, ["docs/settings.pdf", "README.md", "game/notes.md"]))
        self.assertEqual(self.affected("game/unknown_system.gd", "docs/bar.md"), self.plan["deferred"].keys())

    def test_new_fixtures_and_variants_run_even_in_reviewed_families(self):
        additions = {
            "new_fixture": ("focused/new_fixture", [SAVE]),
            "quit_hotel_20": ("focused/quits", [SAVE, "--collection-06", "--menu=hotel", "--run=20"]),
            "paper_play_11": ("focused/paper_play", [SAVE, "--room=11"]),
        }
        catalog = self.catalog | additions
        plan = full_plan.build(catalog)
        self.assert_partition(plan, catalog)
        self.assertEqual(set(plan["selected"]), self.baseline | additions.keys())
        self.assertEqual(plan["deferred"], self.plan["deferred"])
        with patch.dict(check.GROUPS, quick=(*check.GROUPS["quick"], "map_neon")):
            self.assertEqual(set(full_plan.build(self.catalog)["selected"]), self.baseline | {"map_neon"})

    def test_preimport_manifest_edits_cannot_redefine_reviewed_commands(self):
        def duplicate_route(manifest):
            routes = manifest.CASES["whole_game"]
            routes["whole_game_direct"] = routes["whole_game"]

        def lose_restart(manifest):
            args = manifest.CASES["card_breaks"]["card_hall_ocean_close4"]
            del args[args.index(THEN):]

        def change_script(manifest):
            manifest.CASES["quits"]["paper_play_6"] = manifest.CASES["paper_play"].pop("paper_play_6")

        def change_external_options(manifest):
            manifest.ELSEWHERE["voice_checks"].append(SAVE)

        for label, edit in (("whole_game_direct", duplicate_route), ("card_hall_ocean_close4", lose_restart),
                            ("paper_play_6", change_script), ("voice_checks", change_external_options)):
            with self.subTest(label=label), self.assertRaisesRegex(ValueError, f"{label}: expected .*got"):
                self.plan_after_manifest_edit(edit)
        with self.assertRaisesRegex(ValueError, r"expected .*--save-dir=.*got .*--different-save"):
            self.plan_after_manifest_edit(lambda manifest: setattr(manifest, "SAVE", "--different-save"))

    def test_preimport_new_variants_run_without_inheriting_a_deferral(self):
        def add_variants(manifest):
            for run in (20, 21):
                manifest.CASES["quits"][f"quit_hotel_{run}"] = [*manifest.REAL, "--menu=hotel", f"--run={run}"]
            manifest.GATES += ("quit_hotel_21",)

        plan = self.plan_after_manifest_edit(add_variants)
        self.assertEqual(set(plan["selected"]), self.baseline | {"quit_hotel_20", "quit_hotel_21"})
        self.assertEqual(plan["deferred"], self.plan["deferred"])

    def test_loss_of_any_reviewed_primary_or_extra_requires_review(self):
        for label in ("whole_game", "options", "card_hall_ocean_close4", "wallet_cycles", "map_ocean",
                      "stage_slots", "arcade_win_commit", "paper_play_calm_9", "field_basis", "boss_matchups",
                      "boss_loadouts", "boss_tactics", "boss_telegraphs", "works_retry", "finale_retry",
                      "whole_game_direct", "works_reserve", "finale_saves", "deliveries_live", "boss_build"):
            catalog = self.catalog.copy()
            del catalog[label]
            with self.subTest(label=label), self.assertRaisesRegex(ValueError, label):
                full_plan.build(catalog)

    def test_bad_inputs_cannot_produce_partial_plans(self):
        for changes in (
            {"OPTIONS": ("focused/options", [SAVE])},
            {"bad/name": ("focused/bad", [SAVE])},
            {"new": ("focused/new", [SAVE, THEN])},
            {"new": ("../wrong", [])},
            {"new": ("focused/new", SAVE)},
            {"new": ("focused/new", [None])},
            {"new": ("focused/new",)},
            {"whole_game": self.catalog["whole_game_0_3"]},
            {"stage_slots": ("focused/stage_slots", [SAVE])},
            {"field_basis": ("focused/field_basis", [SAVE, "--field-basis={out}"])},
            {"arcade_win_commit": ("focused/arcade_win_commit", [SAVE, "--collection-06"])},
            {"paper_play_calm_9": self.catalog["paper_play_9"]},
            {"card_hall_ocean_early": ("focused/card_breaks", [SAVE])},
            {"map_ocean": ("focused/map_neon", [SAVE])},
        ):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                full_plan.build(self.catalog | changes)
        for paths in (None, "one.gd", [None], [""], ["../x"], [r"C:\game\controls.gd"]):
            with self.subTest(paths=paths), self.assertRaises(ValueError):
                full_plan.build(self.catalog, paths)

    def test_bad_classifications_fail_closed(self):
        for row in (("audio", "unknown", "test", "Missing primary."),
                    ("audio", "music", "foley", "Duplicate extra."),
                    ("audio", "music", "options", "Already primary."),
                    ("audio", "music", "new_case", "")):
            with patch.object(full_plan, "EXTRA", (*full_plan.EXTRA, row)), self.assertRaises(ValueError):
                full_plan.build(self.catalog)


if __name__ == "__main__":
    unittest.main()
