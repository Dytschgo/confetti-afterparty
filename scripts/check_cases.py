"""What check_all.py must know about single tests. A test needs an entry only if
it differs from: verify/focused/<name>.gd with nothing but --save-dir."""

SAVE = "--save-dir={save}"
OUT = "--out={out}"
THEN = "THEN"  # start again with the same save

# New photo and timing tools are recognised by these endings.
TOOL_NAMES = ("_shots", "_closeups", "_bench", "_native")

# Tools, not tests: they take pictures or timings in a real window
# (scripts/gpu_run.py), write files for another script, or wait for commands.
NOT_TESTS = {
    "arcade_gallery", "aurora_closeups", "aurora_cost", "aurora_pace", "aurora_plan", "aurora_scenes", "aurora_tick",
    "boss_answers", "boss_bench", "boss_end_gallery", "boss_gallery", "boss_look", "boss_mix", "boss_models", "boss_pace",
    "boss_play", "boss_reach", "drift_native", "express_closeups", "express_timetable",
    "foundry_close", "foundry_pace", "foundry_pour", "games_open_close", "hotel_gallery", "hotel_looks", "hotel_pace", "kart_gallery", "menu_gallery", "neon_close",
    "neon_encore_gallery", "ocean_close", "ocean_pace", "orbital_pace", "orbital_props_gallery", "orbital_strikes_gallery", "packed_chokepoint_native",
    "packed_pile_bench", "packed_pile_export", "packed_pile_native", "room_assets", "room_audit", "room_gallery",
    "room_change", "room_mix", "sunrise_pace", "sunrise_views", "tidal_pace", "tidal_props_gallery", "tour_scenes", "valley_closeups", "velvet_closeups",
    "winter_gallery", "winter_pace",
    "doors_bench", "first_find", "hitches", "pull_bench", "save_bench", "speed_audit",
    "works_facts_bench", "lock_hand", "works_gallery", "works_help_shots", "works_lock_shots", "works_pace_bench", "works_open_bench", "works_probe_shots", "works_read_bench",
    "works_shots", "works_step_bench",
}

# Script: {case name: its options}.
CASES = {
    "progression_commentary_and_menus": {"progression_commentary_and_menus": [SAVE, "--collection-06"]},
    "collection_unload": {"collection_unload": [SAVE, "--collection-06"]},
    "packed_campaign": {"packed_campaign": [SAVE, "--packed-trial"]},
    "packed_chokepoint": {"packed_chokepoint": [SAVE, "--packed-chokepoint-proof"]},
    "express_playtest": {"express_playtest": ["--express-playtest"]},
    "tour": {"tour": [OUT]},
    "drift": {"drift": [OUT, "4819"]},
    "dense_pilot": {"dense_pilot": []},
    "packed_paper_scale": {"packed_paper_scale": []},
    "ballroom_edge": {"ballroom_edge": [SAVE], "ballroom_edge_low": [SAVE, "--low"]},
    "quit_loading": {f"quit_loading_{to}_{at}": [SAVE, f"--to={to}", f"--at={at}"]
        for to, at in [(8, 100), (8, 700), (6, 1400), (8, 1900), (7, 2300), (6, 2800), (9, 4000)]},
    "legacy_departure": {"legacy_departure": [SAVE], "legacy_departure_low": [SAVE, "--low"]},
    "tour_finish": {"tour_finish": [SAVE], "tour_finish_low": [SAVE, "--low"]},
    "same_draw": {"same_draw": [SAVE], "same_draw_idle": [SAVE, "--next-step"]},
    "nothing_hangs": {f"nothing_hangs_{n}": [SAVE, f"--room={n}"] for n in range(5, 11)},
    "migrated_q": {"migrated_q": [SAVE], "migrated_q_low": [SAVE, "--low"]},
    "garden_approach": {
        "garden_approach": [SAVE], "garden_instant": [SAVE, "--instant"],
        "garden_sale": [SAVE, "--sale"], "garden_full_low": [SAVE, "--low", "--charged"],
    },
}

# Played in the real game's own saves.
REAL = [SAVE, "--collection-06"]
CASES |= {
    "whole_game": {f"whole_game_{a}_{b}": REAL + [f"--from={a}", f"--to={b}"]
        for a, b in [(0, 3), (4, 5), (6, 7), (8, 9), (10, 11)]} | {"whole_game": REAL + ["--from=0", "--to=11"]},
    "old_saves": {"old_saves": [SAVE]} | {f"old_saves_halls_{n}": [SAVE, "--halls", f"--part={n}/3"] for n in (1, 2, 3)},
    "room_changes": {f"room_changes_{a}_{b}": REAL + [f"--pair={a},{b}"]
        for a, b in [(0, 1), (2, 3), (4, 5), (8, 6), (9, 10), (0, 7)]},
    "watch_list": {f"watch_list_{n}": REAL + [f"--place={n}"] for n in range(12)},
    # The moving card: closed, disturbed or left at once while it builds a room.
    # The save is opened afterwards by a second start.
    "card_breaks": {f"card_{way}_{do}{at}": REAL + [f"--way={way}", f"--do={do}", f"--at={at or 0}", "--facts={out}/facts.json",
            THEN] + REAL + ["--do=check", "--facts={out}/facts.json"]
        for way, steps in {"hall_ocean": (0, 4, 7, 12, 22), "aurora_express": (0, 5, 6, 9, 16), "lobby_orbital": (2, 6, 14, 28), "lobby_club": (0, 2),
            "hall_lobby": (0, 6, 9), "orbital_works": (0, 6, 9, 13), "works_title": (0, 5, 9), "hall_title": (3, 7)}.items()
        for do, at in [("close", n) for n in steps] + [("restless", ""), ("early", "")]},
    "door_save": {"door_save": REAL},
    "lobby_first_shift": {"lobby_first_shift": REAL},
    "delivery_saves": {f"delivery_saves_{n}": REAL + [f"--place={n}"] for n in range(2, 11)},
    # Goal line, prompt and message in every state of a hall.
    "one_instruction": {f"one_instruction_{n}": REAL + [f"--room={n}"] for n in range(2, 11)},
    "parking": {f"parking_{n}": REAL + [f"--place={n}"] for n in (9, 10)},
    "quick_changes": {"quick_late": REAL + ["--rooms=10,7"], "quick_floor": REAL + ["--rooms=9,6"], "quick_hotel": REAL + ["--rooms=10,0,1,0"]},
    "moved_keys": {f"moved_{layout}_{a}_{b}": REAL + [f"--layout={layout}", f"--from={a}", f"--to={b}"]
        for layout, a, b in [("arrows", 0, 2), ("arrows", 10, 11), ("mouse", 1, 3), ("mouse", 11, 11), ("shuffle", 0, 1), ("shuffle", 4, 6), ("shuffle", 7, 9), ("shuffle", 11, 11)]},
    "place_choice": {f"place_choice_{n}": [SAVE, f"--part={n}"] for n in (1, 2, 3)},
    "damaged_settings": {f"damaged_settings_{n}": REAL + [f"--part={n}/3"] for n in (1, 2, 3)},
    # Twenty ends from each pause menu, each in its own process.
    "quits": {f"quit_{menu}_{n}": REAL + [f"--menu={menu}", f"--run={n}"]
        for menu in ("hotel", "hall", "valley", "boss") for n in range(20)},
}

# Tests that live beside the folder.
ELSEWHERE = {
    "checks": [SAVE], "voice_checks": [], "sweep_sound": [], "scale_field": [], "contract_halls": [],
    "architecture_movement": [SAVE], "architecture_contacts": [], "tour_boost_art": [], "tour_motion": [],
}

# Simulated time runs as fast as the computer can. These measure the real
# clock (loading in threads, sounds, timers) and would fail with it.
REAL_TIME = {
    "aim_contrast", "arcane_sound", "aurora_drive", "aurora_sound", "brush_edge", "cab_clearance",
    "collection_unload", "collector_audio", "connected_mix", "deliveries_live", "encore",
    "express_playtest", "express_profile", "first_sale", "foley", "foley_wave_two", "forge",
    "built_beside_card", "forge_walk", "full_belt", "gallery_foley", "garden_instant", "garden_sale", "hand_only",
    "harvest_route", "key_card", "migrated_q", "port_dispatch", "scrap_locator", "short_press",
    "skill_reveal", "sweep_sound", "temper", "tidal_motion", "voice_checks",
} | {f"watch_list_{n}" for n in range(12)} | set(CASES["card_breaks"]) | set(CASES["quick_changes"])

# One unbroken walk of more than a minute each; they cannot be cut in parts.
# Not in the ordinary parts: python scripts/check_all.py --long
LONG = {"connected_tour", "ember_route", "wallet_cycles", "whole_game"}

# Engine lines that say nothing about the game, by test.
ALLOWED = {
    "*": [],
    # The train demo (--express-playtest) replaces the title before it is built
    # and leaves one small script behind. Players never start it.
    "express_playtest": ["2 resources still in use at exit"],
}

# A hall is built beside the card on another thread. The stand-in renderer that
# runs without a graphics card is not made for that and sometimes loses a mesh.
# Its list of materials has no lock either.
ALLOWED |= {name: ['Parameter "m" is null', 'Condition "r_vertex->size() == 0"', "RendererDummy9DummyMesh",
        "MaterialStorage13DummyMaterial", "MaterialStorage11DummyShader", "TextureStorage12DummyTexture", 'Parameter "material" is null',
        'Parameter "mem" is null', "initialize the wrong RID", "already initialized RID", "use an uninitialized RID"]
    for name in ["built_beside_card", *CASES["card_breaks"], *CASES["quick_changes"], *CASES["quit_loading"]]}
