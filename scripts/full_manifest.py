"""Mandatory full-suite coverage and independently reviewed launches.

Decode the reviewed label independently of check_cases, including the save
and restart tokens. A manifest edit must not change its own expectations.
Only full_plan's explicit classifications can defer a case.
"""

# Only these named gates have a shorter behavioral check in --full. Keep
# --gates itself unchanged and require any new gate until explicitly reviewed.
MATRIX_GATES = frozenset({
    "boss_build", "boss_decisions", "boss_fairness", "boss_melee_duels", "boss_melee_gunners", "deliveries_live",
})

# The runner verifies this minimum even if the planner supplies an otherwise
# valid partition. The planner still requires every reviewed matrix to exist.
REQUIRED = frozenset("""
    whole_game economy_cash economy_sp connected_route_collection
    field_basis stage_slots arcade_win_commit paper_play_calm_9
    boss_matchups boss_loadouts boss_tactics boss_telegraphs
    works_retry works_reentry finale_retry boss_second_half
    collection_route orbital_link machine_bank gallery_voice
    controls beta_ui moved_mouse_1_3 skill_tree_shop skill_point_notice
    old_saves_halls_1 beta_migration concurrent_save door_save quick_floor
    place_choice_1 place_choice_2 place_choice_3 quit_loading_8_100
    quit_hotel_0 quit_hall_11 quit_valley_0 quit_boss_11
    card_hall_ocean_early card_lobby_club_restless card_orbital_works_close6
""".split())


def required_cases(gates, groups):
    return (set(gates) - MATRIX_GATES).union(REQUIRED, groups["quick"], groups["settings-load"])


SAVE = ("--save-dir={save}",)
REAL = (*SAVE, "--collection-06")
OUT = "--out={out}"
FACTS = "--facts={out}/facts.json"

# Irregular focused launches. Most scripts simply take a private save.
SPECIAL = {
    "classic_commentary_and_menus": ("progression_commentary_and_menus", SAVE),
    "collection_find": ("hotel_find", REAL),
    "connected_route_collection": ("connected_route", REAL),
    "whole_game": ("whole_game", (*REAL, "--from=0", "--to=11")),
    "whole_game_direct": ("whole_game", (*REAL, "--from=0", "--to=11", "--economy-direct")),
    "quick_floor": ("quick_changes", (*REAL, "--rooms=9,6")),
    "quick_hotel": ("quick_changes", (*REAL, "--rooms=10,0,1,0")),
    "quick_late": ("quick_changes", (*REAL, "--rooms=10,7")),
    "same_draw_idle": ("same_draw", (*SAVE, "--next-step")),
    "packed_campaign": ("packed_campaign", (*SAVE, "--packed-trial")),
    "packed_chokepoint": ("packed_chokepoint", (*SAVE, "--packed-chokepoint-proof")),
    "express_playtest": ("express_playtest", ("--express-playtest",)),
    "tour": ("tour", (OUT,)),
    "drift": ("drift", (OUT, "4819")),
}


def reviewed_command(name):
    if name in {"checks", "architecture_movement"}:
        return name, SAVE
    if name in {"voice_checks", "sweep_sound", "scale_field", "contract_halls",
                "architecture_contacts", "tour_boost_art", "tour_motion"}:
        return name, ()
    script, args = _focused(name)
    return f"focused/{script}", args


def _focused(name):
    if name in SPECIAL:
        return SPECIAL[name]
    if name in {"progression_commentary_and_menus", "collection_unload", "skill_cleaning",
                "stage_slots", "door_save", "lobby_first_shift"}:
        return name, REAL
    if name in {"dense_pilot", "packed_paper_scale"}:
        return name, ()

    family, _, value = name.rpartition("_")
    if family == "boss_melee":
        return family, (*SAVE, f"--section={value}")
    if family in {"watch_list", "parking", "delivery_saves"}:
        return family, (*REAL, f"--place={value}")
    if family == "one_instruction" and value.isdigit():
        return family, (*REAL, f"--room={value}")
    if family == "nothing_hangs":
        return family, (*SAVE, f"--room={value}")
    if family in {"paper_play", "paper_play_calm"}:
        flags = ("--low", "--calm") if family == "paper_play_calm" else ()
        return "paper_play", (*SAVE, OUT, f"--room={value}", *flags)
    if family == "place_choice":
        return family, (*SAVE, f"--part={value}")
    if family == "damaged_settings":
        return family, (*REAL, f"--part={value}/3")
    if family == "old_saves_halls":
        return "old_saves", (*SAVE, "--halls", f"--part={value}/3")
    if family.startswith("card_"):
        way = family.removeprefix("card_")
        action, at = ("close", value.removeprefix("close")) if value.startswith("close") else (value, "0")
        return "card_breaks", (*REAL, f"--way={way}", f"--do={action}", f"--at={at}",
                               FACTS, "THEN", *REAL, "--do=check", FACTS)
    if value == "low" and family in {"ballroom_edge", "legacy_departure", "tour_finish", "migrated_q"}:
        return family, (*SAVE, "--low")

    parts = name.split("_")
    match parts:
        case ["whole", "game", start, end]:
            return "whole_game", (*REAL, f"--from={start}", f"--to={end}")
        case ["moved", layout, start, end]:
            return "moved_keys", (*REAL, f"--layout={layout}", f"--from={start}", f"--to={end}")
        case ["room", "changes", a, b]:
            return "room_changes", (*REAL, f"--pair={a},{b}")
        case ["quit", "loading", room, at]:
            return "quit_loading", (*SAVE, f"--to={room}", f"--at={at}")
        case ["quit", menu, run]:
            return "quits", (*REAL, f"--menu={menu}", f"--run={run}")
        case ["garden", "approach" | "instant" | "owned" | "full" | "sale", *_]:
            flags = (("low", "--low"), ("owned", "--empty"), ("full", "--charged"),
                     ("instant", "--instant"), ("sale", "--sale"))
            return "garden_approach", (*SAVE, *(flag for key, flag in flags if key in parts))
    return name, SAVE
