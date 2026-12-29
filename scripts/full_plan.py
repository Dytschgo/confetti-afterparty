"""Plan fresh headless checks for the current Collection campaign.

Full feature coverage exercises the current routes and one or more examples
of each shared interaction. It does not claim every assertion in the full
matrix. Use check_all.py --all for exhaustive combinations, legacy campaigns,
stress runs and diagnostics. No timings, cached results or prior passes enter
the selection. Paths can only add checks.

Only explicitly reviewed labels can be deferred. Each row names the primary
checks, the extra proof available in the matrix, and the changes that need it.
The ranges here describe reviewed variants, never a wildcard over the catalog.
"""
from collections import defaultdict
from collections.abc import Iterable, Mapping
from pathlib import Path, PurePath, PurePosixPath
import re

from check_cases import GATES, THEN
from full_manifest import required_cases, reviewed_command


ROOT = Path(__file__).resolve().parents[1]

# Keep the reason tied to the actual proof. For example, visiting a cabinet
# on the route and playing its game through the arcade API prove different things.
PRIMARY = {
    "whole_game": "Fresh Collection through 11 rooms, shops, 18 cabinet visits, deliveries, last scraps, four locks, Works and victory. Check SP and reject duplicate rewards after cold Resume.",
    "connected_route_collection": "Walk both hotel floors with input, earn equipment, check the service refund, wallet, SP and Resume.",
    "journey": "Conserve paper and the shared wallet through travel, checkpoints and restart.",
    "route_aurora_and_activities": "Room order, manifest conversion, clear receipts, background saves, activity rewards and last casts.",
    "campaign_title": "Title, interrupted play, save protection and restart choices.",
    "progression_commentary_and_menus": "Collection opening prices, commentary timing, pause and menu progression.",
    "place_choice_1": "Leave a lost fight, return through the Lobby and choose the fight again.",
    "place_choice_2": "Use Where to from the Works and preserve the swept hotel floor.",
    "place_choice_3": "Travel between halls and back through the room picker.",
    "door_save": "Refuse a write behind the card, restore the old room, retry and read the destination on disk.",
    "quick_floor": "Immediate repeated hall changes with the real card, cached scene, inventory, orphan count and window close.",
    "quit_loading_8_100": "Request window close early in loading Foundry and enforce the shutdown guard.",
    "card_hall_ocean_early": "Quit on the first frame after Winter to Ocean travel. Reopen the save in a second process and compare owned state.",
    "card_lobby_club_restless": "Disturb input and focus during the Lobby to After Hours rebuild, pause and resume, then compare the save after restart.",
    "card_orbital_works_close6": "Target build mark 6 for a window close from Orbital to Works. Restart and compare the save.",
    "old_saves": "Open, convert, save and reread the archived campaign pack, including invalid and capped timers.",
    "old_saves_halls_1": "Instantiate archived Sunrise, Neon and Tidal halls and compare live paper through a checkpoint.",
    "beta_migration": "Convert old paid ranks, cooldowns and slots, reconcile legacy SP and reject invalid builds.",
    "concurrent_save": "Interleave two actual writers at publication and protect the winning save.",
    "stage_slots": "Check that staged save slots retain their contents and stay isolated between cases.",
    "collection_route": "Paid and free service, key prizes, mixed and corrupt slots, restart and prior resource-exit failure.",

    "options": "Change live settings across hotel, hall, Works and fight, reset defaults and reload saved values.",
    "damaged_settings_1": "Bad settings sets 0/3/6/9, unusable bindings and a truncated latest save slot.",
    "damaged_settings_2": "Bad settings sets 1/4/7 across all defaults, live movement and owned items after recovery.",
    "damaged_settings_3": "Bad settings sets 2/5/8 including empty settings, menu usability and preserved inventory.",
    "controls": "Remap and resolve conflicts, update prompts and drive menus, rooms, arcade and combat with a simulated pad.",
    "moved_mouse_1_3": "Save and reload remapped mouse actions, vacuum on a key and use physical menu clicks across hotel and halls.",
    "beta_ui": "Switch pad, pointer and keyboard in pause and five cabinets, including guides and live captions.",
    "campaign_menus": "Menu navigation, room picker, report text, focus and layout.",
    "ui_fit": "Detect overflow, overlap and clipped text across menus, shop and cards with negative controls.",
    "ui_art": "Load title, settings and HUD art, including icons skipped by headless drawing.",
    "one_instruction_rules": "Reject conflicting goal, action and message instructions.",
    "room_pace": "Track room time, progress, receipt data and graph bounds.",
    "shift_subtitles": "Caption queue, priority, rapid updates and bounds.",

    "campaign_shop": "Shared shop signals, purchases, row selection and refresh.",
    "collection_shop": "Collection equipment pages, availability, loads and controls after purchases.",
    "campaign_money_fit": "Wallet, prices and bag labels at the largest displayed values.",
    "cash_delta": "Show individual purchase and sale deltas beneath the wallet.",
    "collection_unload": "Actual held sale, cancellation, paid chutes and instant unloading.",
    "bag_ladder": "Bag capacities, half-tier gains, retained storage and remaining loads.",
    "collection_effects": "Equipment effects, fractional carry and caps on productive pulls.",
    "collection_economy": "Simulate campaign income and equipment upgrades through real quotes.",
    "economy_cash": "Capture sales, foil, purchases and Works balances for the paired economy report.",
    "economy_sp": "Capture SP sources, first wins, collection awards and training costs for the paired report.",
    "skill_tree_shop": "Spend SP in the tree, move active and passive slots, reset and roll back failed saves.",
    "skill_point_notice": "Queue and present SP awards across room changes.",
    "skill_training": "Ring training costs, receipts, legacy credit, resets, persistence and rejected checkpoints.",
    "skill_cleaning": "Live smart pickups, Afterglow, passive names and sounds in the hotel and a hall.",
    "skill_passives": "Passive triggers, restore, combat feedback, cooldowns and retries.",
    "wave11_swappable_skills_annihilator": "Skill registry, belt swaps, persistence and Annihilator tiers.",
    "wave7_boosts_keys_voices": "Boost registry, saved keys and voice event routing.",
    "cast_feedback": "Cast receipts and belt feedback against the HUD.",
    "paper_scan": "Find marker positions and refresh after pickups.",
    "shock_pull": "Shockwave targeting, tier effects and sparse or obstructed pulls.",
    "stride": "Sprint, stamina, recovery, limits and stored values.",

    "checks": "Deterministic ledger, save, indexing and layered pickup invariants.",
    "campaign_bank": "Production hotel bank geometry, cuts and ledger accounting.",
    "piles": "Layered pile layout, density and pickup conservation.",
    "vacuum_suction": "Nozzle, hose, intake, release and reduced motion.",
    "hotel_doors": "Reachable hotel pickups, wall geometry and fitted doors on saved floors.",
    "item_wall": "Display and inspect owned finds at the hotel.",
    "lobby_first_shift": "Fresh Lobby finds pay once, the cart lends a vacuum and lamps follow progress.",
    "first_sale": "Walk, aim, hold, fill a bag and sell through the shared opening controls.",
    "short_press": "Preserve pickup press and release edges between polling ticks.",
    "collection_maps": "Mapped contours, reachable stations, consoles, entrances and last outside scraps.",
    "scale_field": "Large-field indexing, conservation, packets, flights and restore.",
    "field_basis": "Compare private field recipes with fresh generation, reject damaged entries and resume a partial delivery.",
    "speed_same": "Compare optimized wall, column and delivery queries with reference results.",
    "melted_models": "Validate prepared meshes used to build rooms.",
    "paper_finishes": "All campaign paper properties, rates, skills, held deliveries, limits and restoration.",
    "paper_play_calm_9": "Hold suction in Tidal on Low with reduced motion. Check pressure, release, sound and flight cleanup.",
    "deliveries": "Every wave's held paper, landing, conservation and snapshot restoration.",
    "portrait_hunt": "Portrait discovery, pickup, placement order and restoration during a lift.",
    "sunrise_morning": "Live portrait effects, sliding paper and restoration of old Sunrise floors.",
    "works_winter": "Juice bar actions, perk duration, spending and restore.",
    "garden_works": "Winter springs, press unlock, juice, bloom and saved hall state.",
    "ocean_sailing": "Ocean liner gift regions, once-only payout beyond bag capacity, partial restore and departure.",
    "neon_encore": "Lit sections, tip pot, solo deadline, prizes and shop rate changes.",
    "foundry_crucible": "Foundry pour conservation, cleared seals and recipe alignment.",
    "orbital_link": "Orbital Annex travel, inspection, return, save and prior resource-exit failure.",
    "orbital_strikes": "Both Orbital strikes, landing masks, clear reward and resume.",
    "tidal_tide": "Low-tide crossing, clam choice, free upgrade, return, saved prize and closed gate.",
    "tidal_jobs": "Bottle, shell and gold trail jobs, missed jobs and Whale Gallery controls.",
    "express_schedule": "Attended trains, signals, safe arrival, unloading, mail and departures.",
    "aurora_sky": "Curtain thresholds, attended columns of light, final clear and restored sky.",
    "ride_collector": "Collector steering, capacity, lane sweep and payout.",
    "roller_contact": "Roller contact on sparse surviving columns.",
    "parking_9": "Board and leave the mapped Express collector and check for paper hidden at its bay.",

    "collection_activities": "Cabinet availability, rewards, inherited records, scope controls and ledger isolation.",
    "arcade_win_commit": "Earn the first arcade payout, reopen the save and reject a second reward on replay.",
    "game_guide": "How-to cards, button instructions, opening and dismissal.",
    "works_ocean": "Play the three Ocean activities through their arcade controls.",
    "works_neon": "Play the three Neon activities and check host placement and exit.",
    "works_foundry": "Drive the three Foundry games through their public arcade API.",
    "works_orbital": "Play all three Orbital instruments, including mouse-only replays.",
    "works_tidal": "Play the three Tidal activities with exit and retry.",
    "works_express": "Play the three Express games and check input, camera and ownership.",
    "factory_host": "Campaign handoff, settings, loadout, ammunition, retry and Lobby return.",
    "factory_valley": "Real Works movement, collector, paper, service, mill arming and detonation.",
    "works_locks": "Open four locks by key, mouse and pad, reject mashing and check departure prompts.",
    "works_help": "Pay for help once at the stand, save it and check service and bag state.",
    "works_reentry": "Restore the exact sweep, ammo and next foil ordinal, including the last piece.",
    "works_retry": "Retry a refused loss checkpoint, reopen the Works and recover a refused shortcut with one extra shot.",
    "finale_retry": "Refuse and retry blackout, victory and a faster rematch. Reopen the save and check SP, Crown and best time.",
    "factory_boss": "Scripted encounter, arena, defeat, retry, weapons and victory.",
    "boss_loadouts": "Exercise menus and passives, then cast each of six Ultras at a different tier at 60 Hz.",
    "boss_tactics": "Seeded AI decisions, movement and attack commitments at 60 Hz.",
    "boss_entry": "Full-kit fight entry, loading frames and first combat frame.",
    "boss_telegraphs": "Check attack timing at 60 Hz, reactions and fair openings.",
    "boss_melee_mechanics": "Blade chains, charge, stamina, buffered controls, dodges and hit reactions.",
    "boss_matchups": "One careful melee win, one careless defeat and one gunner per control scheme.",
    "boss_second_half": "Three-loss assistance, tonic, retry, ending and saved reward.",
    "curtain_call": "Weapon prop and isolated combat effects.",

    "music": "Room transitions, fades, dialogue ducking and pause.",
    "narrator": "Tutorial triggers, voice priority, reload, pause and mute.",
    "voice_checks": "Cleaner voice assets, playback state, barks and queued priority.",
    "gallery_voice": "Sunrise pedestal dialogue and teardown after a prior ObjectDB warning.",
    "machine_bank": "Machine cue bank and shutdown after a prior resource-exit failure.",
    "sweep_sound": "Sweep audio events and mixer behavior with Dummy audio.",
    "watch_list_0": "Real-time voice overlap, lingering loops after controls are released and mouse restoration rules.",
}

# One pause-menu exit per host. Alternate immediate Quit and delayed Title -> Quit.
HOSTS = {"hotel": ("hotel", 0), "hall": ("Winter hall", 11),
         "valley": ("Works valley", 0), "boss": ("Proprietor fight", 11)}

# The baseline samples each interruption once. Every route has an early
# quit, a restless run and the reviewed close marks below. Marks are lower
# bounds. Every case compares the save in a separate THEN restart.
CARDS = (
    ("hall_ocean", "winter ocean", (0, 4, 7, 12, 22)),
    ("aurora_express", "aurora express", (0, 5, 6, 9, 16)),
    ("lobby_orbital", "lobby orbital", (2, 6, 14, 28)),
    ("lobby_club", "lobby club", (0, 2)),
    ("hall_lobby", "winter lobby", (0, 6, 9)),
    ("orbital_works", "orbital works", (0, 6, 9, 13)),
    ("works_title", "works title", (0, 5, 9)),
    ("hall_title", "winter title", (3, 7)),
)

# Do not conflate an ObjectDB warning with a failed case. The failed labels
# from both archived runs are always in PRIMARY. Keep these warnings visible
# even where the extra action/route combination is deferred.
CARD_WARNINGS = {
    "card_hall_ocean_restless", "card_lobby_orbital_restless",
    "card_orbital_works_early", "card_orbital_works_restless",
}

# Topics that restore a group, named primary checks, exact extra labels, and
# the extra proof. Editing a shorter check also restores its original matrix.
MATRICES = (
    ("boss melee controls", "boss_matchups", "boss_melee_duels",
     "Measure win rates across five careful and careless melee pairs."),
    ("boss melee controls", "boss_matchups", "boss_melee_gunners",
     "Measure pursuit and defeat across six gunner seeds for the three control schemes."),
    ("boss skills shop saves", "boss_loadouts", "boss_build",
     "Cast each Ultra at ranks 0, 1 and 2 at 30, 60 and 120 Hz."),
    ("boss melee controls", "boss_tactics", "boss_decisions",
     "Repeat commitments, movement, Chrono and ring scenarios at 30 and 120 Hz as well as 60 Hz."),
    ("boss melee controls", "boss_telegraphs", "boss_fairness",
     "Repeat the attack timing checks at 30 and 120 Hz as well as 60 Hz."),
    ("works boss saves campaign controls title", "works_retry works_reentry", "works_reserve",
     "Additional defeat and travel paths, reserve cap, replays, failed closes and leaving without saving."),
    ("works boss saves campaign skills economy title", "finale_retry", "finale_saves",
     "Separate blackout and victory failures, window close, kit changes and declining an unsaved faster win."),
    ("campaign economy skills shop saves arcade rooms", "whole_game economy_sp economy_cash", "whole_game_direct",
     "Second fresh route with no cabinet visits. The standard route checks that all 18 visits preserve cash, SP "
     "and progress on disk. Only the direct route verifies the entire campaign without those visits."),
    ("delivery fields maps saves campaign neon foundry orbital tidal express aurora", "whole_game deliveries", "deliveries_live",
     "Stage a first load and a separate last-scrap floor in each of six halls. The fresh route already triggers "
     "waves, resumes the first, gathers the last scraps and opens the exit."),
)

# These primary checks provide related coverage without claiming equivalence.
EXTRA = (
    ("hotel fields", "campaign_bank piles", "dance_settling paper_light",
     "Additional settlement and lighting probes for hotel piles."),
    ("hotel props", "vacuum_suction", "crew_wrist grip_load",
     "Hand rig, wrist and equipped-grip transforms."),
    ("hotel props maps", "hotel_doors item_wall", "architecture_contacts architecture_movement placement passage_doors",
     "Imported furniture contacts, passage geometry and isolated last-piece placements."),
    ("hotel maps", "hotel_doors", "hotel_access",
     "Base walking-grid and pickup probe without the fitted doors of its derived fixture."),
    ("hotel fields trial", "campaign_bank connected_route_collection", "campaign_runtime",
     "Classic bank occlusion, staged cuts and partial reopen in the old host."),
    ("hotel club fields", "connected_route_collection piles", "fan fan_stow fan_sweep",
     "Extra fan seeds, runway survivors, stowing and gust timing on the classic floor."),
    ("hotel lobby club saves", "lobby_first_shift connected_route_collection", "hotel_finds",
     "Additional lamp, floor tile, fan and discovery state combinations across reloads."),
    ("hotel controls", "first_sale short_press controls", "hand_only held_rate hotel_aim",
     "Isolated hand-only controls, held cadence and aim cue noninterference."),
    ("hotel skills controls", "skill_cleaning connected_route_collection", "skate_full skate_shock hotel_machine",
     "Classic last-slot Skate and Shockwave interactions and staged machine purchases."),
    ("shop skills hotel", "skill_tree_shop skill_cleaning", "finish_help hotel_find collection_find",
     "Find at a staged last scrap, including old cash and current SP purchase paths."),
    ("economy shop ocean", "collection_unload cash_delta", "port_counter partial_service uniform_sales easy_empty_continuity",
     "Port counter and classic cross-room partial loads, service rates and instant-sale continuity."),
    ("economy audio ui", "collection_unload cash_delta shift_subtitles", "rapid_confirmation shift_receipts",
     "Classic rapid sale confirmations, audio dispatch and receipt order."),
    ("economy campaign skills", "collection_economy economy_cash economy_sp", "collection_pacing pace_loadouts",
     "Travel and unloading estimates and the exact staged loadouts used by the pacing tools."),
    ("economy campaign", "economy_cash economy_sp journey", "milestones run_economy storage_choice wallet_cycles",
     "Earlier lifetime milestones, storage tradeoffs and multi-run wallet simulations."),
    ("economy campaign saves", "journey route_aurora_and_activities", "same_draw same_draw_idle service_draw",
     "Classic lifetime award just before or after the next tick and during a partial service job."),
    ("economy campaign skills", "skill_training collection_unload", "full_belt ability_belt",
     "Classic full-bag restrictions, Q charges and timer compatibility."),
    ("controls skills saves", "skill_cleaning skill_passives", "boost_continuity boost_visits connected_effects timer_close",
     "Pre-ring boost effects and remaining timers across visits, exits and a cold Resume."),
    ("economy shop campaign", "connected_route_collection collection_route", "connected_motor motor_doors shot_quote",
     "Classic staged motor gates, live prices during a streak and service purchases."),
    ("skills economy foundry tidal shop", "collection_route skill_training", "connected_riptide sunfire_return sunfire_stamp",
     "Older earned motors and Foundry stamp redemption across hosts and reloads."),
    ("skills ui props", "wave7_boosts_keys_voices cast_feedback", "tour_boost_art rune_circle skill_reveal",
     "Standalone boost art, placement of the targeting circle and old gate reveals."),
    ("skills controls", "skill_cleaning", "afterglow",
     "Legacy held-repeat cast from before the passive ring."),
    ("maps fields props", "collection_maps whole_game", "collection_floors contract_halls tour_access tour_doors tower_scale",
     "Per-cell reach, standing rays, imported clearance, door angles and elevation stress."),
    ("fields controls", "paper_finishes scale_field whole_game", "aim_contrast brush_edge scrap_locator whole_floor",
     "Staged edge catches, projection, locator input and full-field model sweeps."),
    ("settings fields material club", "paper_finishes paper_play_calm_9 options", "paper_play_calm_1",
     "After Hours static cling, sound and suppressed flight paths on Low with reduced motion."),
    ("maps fields saves orbital express", "scale_field old_saves", "layout_change",
     "Compatibility with changed map masks and old column layouts."),
    ("fields rooms maps", "speed_same collection_maps", "quick_open",
     "Parallel versus serial room preparation and model parity."),
    ("fields", "scale_field speed_same", "pulse_profile",
     "Instrumented CPU profile of chunk and pulse updates."),

    ("sunrise audio", "gallery_voice narrator", "gallery_foley connected_speech",
     "Pedestal foley and scene replacement in mid-speech."),
    ("sunrise skills saves", "portrait_hunt sunrise_morning", "gallery_burst loaded_burst gallery_save",
     "Old gallery Q bursts from matched positions and across separate scene instances."),
    ("sunrise maps", "portrait_hunt whole_game", "tour_gallery connected_gallery ballroom_edge ballroom_edge_low",
     "Extended Ballroom walk, imported passage clearance and two preset-specific unassisted edge approaches."),
    ("sunrise shop skills", "portrait_hunt whole_game skill_cleaning", "tour_finish tour_finish_low",
     "Staged 351-piece Ballroom search with a full bag and partial portrait progress in two presets."),
    ("winter saves", "works_winter garden_works", "garden_pass press_profile press_sight winter_press",
     "Winter return trip, isolated press validation, sight lines and stale save generations."),
    ("winter skills shop saves", "garden_works skill_training", "garden_approach garden_approach_low garden_instant garden_owned garden_full_low",
     "Legacy arch reservations with empty, owned or charged Q, including instant purchase and Low."),
    ("winter skills shop economy", "garden_works collection_unload",
     "garden_sale garden_sale_low garden_sale_owned garden_sale_owned_low garden_sale_full garden_sale_full_low",
     "Immediate legacy arch sales across Q ownership states and graphics presets."),
    ("ocean winter economy", "ocean_sailing works_ocean", "connected_detours mail_ship ocean_credit ocean_power port_dispatch",
     "Postal donation, dispatch, old lifetime credit and legacy motor routes."),
    ("neon audio", "neon_encore music", "arena_chime arena_show vortex_aim",
     "Legacy marquee timing, chime dispatch and Vortex aiming."),
    ("neon economy", "neon_encore", "neon_pace", "Pacing sample of the Neon floor."),
    ("foundry skills", "foundry_crucible works_foundry", "ember_motion forge forge_walk seal_aim temper",
     "Separate seal aiming, forge walk, motion bands, old tempering and restore checks."),
    ("orbital skills", "orbital_strikes works_orbital", "harvest_motion lab_art orbital_clock",
     "Annex assets and earlier clock and Harvest flight cues."),
    ("tidal maps", "tidal_tide tidal_jobs", "bay_checks reef_checks tidal_exit tidal_motion",
     "Detailed bay, marine geometry, exit visibility and legacy motion probes."),
    ("tidal economy shop", "tidal_tide collection_route", "impeller_return riptide tidal_detour",
     "Alternate motor, pump and old detour return paths."),
    ("express campaign", "express_schedule works_express", "claim_ticket key_safe room_clue piston_strike",
     "Older ticket collection, buried keys, clue navigation and piston feedback."),
    ("express fields", "express_schedule whole_game", "express_pace express_playtest express_profile",
     "Train playtest, instrumented sweep timings and modeled completion pace."),
    ("aurora skills audio", "aurora_sky whole_game", "aurora_drive aurora_motion aurora_show aurora_sound polar_expedition",
     "Legacy surge controls, curtains, polar shelf traversal and sound mix."),
    ("collector express aurora maps", "parking_9 ride_collector", "parking_10 collector_exterior cab_clearance ride_game",
     "Second parking bay, exterior and camera clearance, and standalone driving scene."),
    ("collector audio", "ride_collector sweep_sound", "collector_audio", "Collector engine audio and mixer details."),
    ("arcade neon audio", "works_neon beta_ui", "kart_audio kart_race",
     "Standalone kart mixer and sustained race simulation."),

    ("rooms works", "factory_host factory_valley", "works_card",
     "Compare every pile and mill from staged and uninterrupted Works builds."),
    ("works controls foundry express", "factory_valley controls", "works_like_a_hall",
     "Matched walking and handling measurements in the halls and Works."),
    ("boss melee controls", "factory_boss boss_tactics boss_telegraphs", "boss_replay boss_window boss_lessons",
     "Recorded fight replay, exhaustive dodge windows, lock-on labels and defeat lessons."),
    ("boss props melee", "factory_boss boss_melee_mechanics", "cleaner_motion proprietor_motion",
     "Detailed rig contacts, surface motion and recovery poses."),
    ("skills saves works boss shop", "beta_migration factory_host works_retry", "beta_journey",
     "Repeat an archived Works campaign through a live rekit, rematch and Lobby return."),
    ("saves campaign economy", "beta_migration old_saves collection_route",
     "collection_legacy connected_legacy_path hotel_bag_floor journey_upgrade price_migration",
     "Older split ledgers, archived routes, pre-rate prices, bag floors and import compatibility."),
    ("saves skills winter", "beta_migration skill_training", "migrated_q migrated_q_low",
     "Legacy pre-ring Shock tiers zero and one at the arch."),
    ("saves campaign", "route_aurora_and_activities old_saves", "legacy_departure legacy_departure_low",
     "Old departure with guest key found versus missed."),
    ("saves campaign title", "campaign_title concurrent_save door_save",
     "connected_restart connected_service_save journey_cycles tour_entry tour_stale",
     "Classic restart and service saves, stale-window actions and repeated campaign cycles."),
    ("rooms hotel", "quick_floor door_save", "built_beside_card",
     "Stress repeated threaded hotel builds beside the loading card."),
    ("ui controls", "one_instruction_rules room_pace ui_fit", "goals room_stats shift_counts",
     "Every hall's goal copy and detailed report and count layout bounds."),
    ("settings title audio", "progression_commentary_and_menus narrator", "classic_commentary_and_menus",
     "Classic opening and its different commentary delays."),
    ("audio", "music machine_bank watch_list_0", "arcane_sound connected_mix encore foley foley_wave_two tour_engine void_synth",
     "Individual sound banks, synth envelopes, old mix transitions and effect concurrency."),
    ("audio ui", "narrator voice_checks shift_subtitles", "voice_pace",
     "Simulated device timing over an extended sequence of spoken events."),
    ("legacy campaign", "collection_activities journey", "connected_excursions connected_sight feats key_card service_routes updraft",
     "Classic side rooms, feat records, keys and inspection routes."),
    ("legacy controls", "stride controls factory_valley", "harvest_drive late_drive tour_motion",
     "Standalone movement, ranked drive inputs and fixed-tick Tour motion."),
    ("legacy economy campaign", "collection_economy whole_game", "prestige_hint tour tour_contracts tour_pacing tour_upgrades",
     "Standalone contract progression, prestige, promotion hints and counterfactual pacing."),
    ("legacy saves", "concurrent_save campaign_title", "sweep_save tour_recovery",
     "Standalone Tour dirty-save tick boundaries and corrupt generation recovery."),
    ("legacy shop skills", "campaign_shop collection_shop", "workshop_play workshop_repeat workshop_route",
     "Non-campaign workshop purchases, repeated visits and matched traces."),
    ("campaign legacy hotel shop", "whole_game connected_route_collection", "connected_route connected_tour",
     "Unassisted classic hotel and extended connected campaign with the earlier economy."),
    ("legacy campaign fields", "whole_game scale_field", "first_prestige first_routes tour_route",
     "Long standing-height and earned-promotion walks under the old Tour rules."),
    ("legacy campaign winter", "whole_game garden_works", "winter_route",
     "Standalone Winter walking routes with and without the Garden shortcut."),
    ("legacy campaign ocean", "whole_game ocean_sailing", "ocean_route",
     "Earlier earned route through the Port and its mail desk."),
    ("legacy campaign neon", "whole_game neon_encore", "arena_route vortex_route",
     "Legacy Arena walk comparing equipment and purchases funded by primary suction."),
    ("legacy campaign orbital", "whole_game orbital_strikes", "harvest_route",
     "Extended Pavilion walk using only held primary suction."),
    ("legacy campaign foundry", "whole_game foundry_crucible", "ember_route",
     "Standalone Tour to the final promotion, Mastery and ordinary room transfers."),
    ("trial fields", "campaign_bank scale_field", "buried_bank dense_pilot drift",
     "Opt-in buried, dense and drift pilots, including their own surface and save models."),
    ("trial fields", "campaign_bank piles scale_field",
     "packed_campaign packed_chokepoint packed_coverage_v3 packed_paper_scale packed_pile",
     "Packed-paper trial profiles, chokepoint and high-density coverage experiments."),
)

# ROOM is indexed by persisted ID. PLACE is indexed by route position.
# These diverge after Neon (game/campaign/venue_identity.gd).
ROOM = "lobby club sunrise winter ocean neon orbital aurora foundry tidal express works".split()
PLACE = [ROOM[i] for i in (0, 1, 2, 3, 4, 5, 8, 6, 9, 10, 7, 11)]


def _primary():
    reasons = PRIMARY.copy()
    for menu, (host, run) in HOSTS.items():
        reasons[f"quit_{menu}_{run}"] = (f"Quit directly from the {host} pause menu without extra waiting." if run == 0
                                        else f"After 75 frames in the {host}, return to Title, then press Quit.")
    return reasons


def _variants():
    for menu, (host, picked) in HOSTS.items():
        for run in range(20):
            if run == picked:
                continue
            title = run % 4 == 3
            primary = f"quit_{menu}_{picked}"
            if title != (picked == 11):
                primary += " quit_hall_11" if title else " quit_hotel_0"
            route = "Title then Quit" if title else "direct Quit"
            yield f"quits {menu}", primary, f"quit_{menu}_{run}", f"Additional {host} exit via {route}, run {run}."

    actions = {
        "close": ("card_orbital_works_close6", "window close at requested build mark"),
        "restless": ("card_lobby_club_restless", "focus and input disturbance followed by pause and resume"),
        "early": ("card_hall_ocean_early", "quit on the first frame after the card"),
    }
    for way, rooms, steps in CARDS:
        route = " to ".join(room.title() for room in rooms.split())
        for suffix in ("early", "restless", *(f"close{step}" for step in steps)):
            label = f"card_{way}_{suffix}"
            close = suffix.startswith("close")
            primary, detail = actions["close" if close else suffix]
            if label == primary:
                continue
            if close:
                detail += " " + suffix.removeprefix("close")
            warning = " Prior ObjectDB warning." if label in CARD_WARNINGS else ""
            tags = f"rooms quits {rooms}" if close else f"rooms quits controls {rooms}"
            yield tags, primary, label, f"{route} with {detail} and a separate save reopen.{warning}"

    for room, at in ((8, 700), (6, 1400), (8, 1900), (7, 2300), (6, 2800), (9, 4000)):
        warning = " Prior ObjectDB warning." if room in (6, 8) else ""
        yield f"rooms quits {ROOM[room]}", "quit_loading_8_100", f"quit_loading_{room}_{at}", (
            f"Request close {at} ms after travel to {ROOM[room].title()} starts, during or after loading.{warning}")
    for a, b in ((0, 1), (2, 3), (4, 5), (8, 6), (9, 10), (0, 7)):
        yield f"rooms {ROOM[a]} {ROOM[b]}", "quick_floor door_save", f"room_changes_{a}_{b}", (
            f"Settled {ROOM[a]}/{ROOM[b]} stress loop measuring nodes, memory, resources and orphans.")
    yield "rooms express lobby club", "quick_floor door_save", "quick_hotel", "Repeated rapid Express and hotel card laps."
    yield "rooms express aurora", "quick_floor", "quick_late", "Rapid card laps on the Express/Aurora pair."

    for a, b in ((0, 3), (4, 5), (6, 7), (8, 9), (10, 11)):
        # Each segment also enters the next room through its final door.
        rooms = " ".join(PLACE[a:b+2])
        start = "Fresh prefix" if a == 0 else "Funded Resume with staged progress"
        yield f"campaign {rooms}", "whole_game", f"whole_game_{a}_{b}", f"{start} over route places {a} to {b}."
    for layout, a, b in (("arrows", 0, 2), ("arrows", 10, 11), ("mouse", 11, 11), ("shuffle", 0, 1),
                         ("shuffle", 4, 6), ("shuffle", 7, 9), ("shuffle", 11, 11)):
        rooms = " ".join(PLACE[a:b+1])
        yield f"settings controls shop {rooms}", "controls moved_mouse_1_3", f"moved_{layout}_{a}_{b}", (
            f"Saved {layout} bindings and real menu clicks on the staged route from {PLACE[a]} through {PLACE[b]}.")
    for part, rooms in ((2, "winter foundry express"), (3, "ocean orbital aurora")):
        yield f"saves skills campaign {rooms}", "old_saves old_saves_halls_1", f"old_saves_halls_{part}", (
            f"Also instantiate and checkpoint the archived hall saves for {', '.join(rooms.split())}.")
    for place in range(1, 12):
        room = PLACE[place]
        yield f"audio controls {room}", "watch_list_0 narrator music", f"watch_list_{place}", (
            f"Extended live {room} audio loop, voice overlap and teardown probe.")
        if 2 <= place <= 10:
            detail = ("Staged entry with no delivery waves" if place < 5 else
                      "Additional saves at 2%, 45% and 85% of every wave")
            yield f"delivery saves {room}", "deliveries whole_game", f"delivery_saves_{place}", (
                f"{detail} in {room}. The full route resumes during the first wave where present.")
    for number in range(1, 11):
        room = ROOM[number]
        yield f"fields material {room}", "paper_finishes paper_play_calm_9 whole_game", f"paper_play_{number}", (
            f"Isolated {room} held-input stroke with material feedback, cue and flight retirement.")
        if number >= 2:
            yield f"ui controls delivery {room}", "one_instruction_rules whole_game", f"one_instruction_{number}", (
                f"Enumerate {room} goal, prompt and message combinations across hall states.")
        if number >= 4:
            yield f"maps {room}", "collection_maps", f"map_{room}", f"Detailed {room} contour and approach contracts."
        if number >= 5:
            yield f"delivery settings {room}", "deliveries whole_game", f"nothing_hangs_{number}", (
                f"Step the {room} delivery show to a bare floor under both graphics presets.")


# Extend check.py's shared file -> group map. A change can touch more than one
# feature. Local venue names also select the right physical and route variants.
CHANGES = (
    (r"^ui/", "ui"),
    (r"^ui/(campaign_menus|party_title|interface|journey_overlay)\.", "title quits"),
    (r"^ui/(skill_|show_skills|loadout_page|ability_strip|cast_receipt)", "skills shop"),
    (r"^ui/passive_cues\.", "skills"),
    (r"^game/campaign/passive_bank\.|^assets/audio/passives/|^scripts/audio/passives\.py$", "skills audio"),
    (r"^ui/(campaign_shop|journey_overlay|port_counter|hud|vacuum_preview)", "shop economy"),
    (r"^ui/(room_card|room_assets)\.|^game/scale/maps/mould\.", "rooms quits"),
    # All hosts preload the overlay. It keeps catalog layouts alive during threaded builds.
    (r"^ui/journey_overlay\.|^game/scale/maps/catalog\.", "maps rooms quits material"),
    (r"^game/(campaign|ledger)\.|^game/campaign/(journey|profile_records|venue_identity)\.",
     "campaign saves skills economy rooms quits"),
    (r"^game/main\.", "hotel lobby club campaign title controls rooms quits"),
    (r"^game/campaign/venue_link\.|^game/scale/grand_tour\.", "campaign hall rooms delivery controls maps legacy fields"),
    (r"^game/campaign/(skill_|skills/|ability_belt|boss_build|cleaning_|boost_|shock_pull|hotel_cast|find_offer|paper_scan)",
     "skills"),
    (r"^game/campaign/(skills/|skill_registry\.)", "audio"),
    (r"^game/campaign/boss_build\.", "boss"),
    (r"^game/campaign/(supplies|upgrade_trials|foil|bag_ladder|stride|milestones|room_pace)\.|^scripts/(test_)?economy",
     "economy shop"),
    (r"^game/campaign/(skill_training|supplies|activity_record|orrery_record|tour_doors)\.", "campaign"),
    (r"^game/(campaign/passage_doors|scale/(tour|tour_gate|tour_shop))\.", "campaign"),
    (r"^game/campaign/(one_task|desk_sign|key_lore|item_wall)\.|^game/(lettering|story_lines)\.", "ui"),
    (r"^game/(venue\.|paper_field\.|paper_view\.|station_marquee|campaign/hotel_|campaign/lobby_|campaign/club_)", "hotel"),
    (r"^game/(collectible_drop|discoveries)\.", "hotel campaign legacy"),
    (r"^game/unload_sack\.", "economy ocean"),
    (r"^game/(paper_|confetti\.|vacuum_|campaign/paper_finish|scale/(field|view|ridge|paper_|material_pull))|^ui/paper_hint",
     "fields"),
    (r"^game/(tool_animation|venue_surface|desk_finish)|^assets/(props|architecture|floors)/|^scripts/(blender|props)/",
     "props"),
    (r"^scripts/melt_models\.gd$", "maps props"),
    (r"^game/buried/|^drift_pilot\.", "trial fields"),
    (r"^game/(campaign/(hall_plan|room_surface|tour_access|passage_door)|scale/(rooms\.|maps/[^/]+\.))", "maps"),
    (r"^game/scale/(rooms|field)\.", "delivery maps"),
    (r"^game/scale/deliveries/(director|recipe|show)\.", "delivery"),
    (r"^game/scale/(activities/|orrery_)|^ui/game_guide|^game/campaign/(activity_record|orrery_record)", "arcade"),
    (r"^game/scale/claim_ticket\.", "express"),
    (r"^game/scale/organ_surprise\.", "sunrise audio"),
    (r"^game/scale/encore\.", "audio"),
    (r"^game/scale/(tour[._]|service_|lost_key|scrap_locator|updraft|boost_|feats|prestige_|pulse_|void_|skill_)", "legacy"),
    (r"^game/scale/(ride_collector|collector_)|^assets/.*/collector", "collector"),
    (r"^game/(factory/factory_host|factory/valley/)", "works valley"),
    (r"^game/(factory/(factory_host|boss/)|curtain_call/)|^scripts/play_boss", "boss"),
    (r"^game/factory/factory_host", "rooms"),
    (r"^game/sounds\.", "quits"),
    (r"^game/(sounds|scale/tour_audio_director)\.|^assets/audio/foley/paper_", "material"),
    (r"^assets/audio/|^scripts/audio/|(?:^|[/_])(sound|audio|music|foley|voice|narrator|recorded|machine_bank|synth|chime)", "audio"),
    (r"(?:^|[/_.-])(lobby|club|after_hours)[/_.-]", "hotel"),
    (r"[/_.-](after_hours|dance)[/_.-]", "club"),
    (r"[/_.-](ballroom|portrait|gallery)[/_.-]", "sunrise"),
    (r"[/_.-](garden|winter)[/_.-]", "winter hall"),
    (r"[/_.-](port|mail|harbour)[/_.-]", "ocean"),
    (r"[/_.-](arena|kart)[/_.-]", "neon"),
    (r"[/_.-](ember|forge|seal)[/_.-]", "foundry"),
    (r"[/_.-](orbit|orrery)[/_.-]", "orbital"),
    (r"[/_.-](marine|reef|whale|pelagic)[/_.-]", "tidal"),
    (r"[/_.-](train|midnight)[/_.-]", "express"),
    (r"[/_.-]polar[/_.-]", "aurora"),
)


def _paths(paths):
    if not isinstance(paths, Iterable) or isinstance(paths, (str, bytes, Mapping)):
        raise ValueError("pass a sequence of changed repository paths")
    result = set()
    for raw in paths:
        if not isinstance(raw, (str, PurePath)):
            raise ValueError(f"invalid changed path {raw!r}")
        name = str(raw).replace("\\", "/").casefold()
        path = PurePosixPath(name.removesuffix(".uid"))
        if not path.parts or path.is_absolute() or ".." in path.parts or ":" in str(path) or "\0" in str(path):
            raise ValueError(f"expected a repository-relative path, got {raw!r}")
        if path.parts[0] == "docs" or path.suffix in {".md", ".rst"}:
            continue
        # The package audit, external driver and PowerShell selector have their
        # own checks outside the headless game. None has a Godot .uid sidecar.
        if not name.endswith(".uid") and str(path) in (
                "scripts/check_windows_package.py", "scripts/test_windows_package.py",
                "scripts/verify-focused.ps1", "scripts/test-focused-selection.ps1",
                "scripts/verify_windows_game.py", "verify/packaged/windows_game.gd.txt"):
            continue
        # Reviewed commands are checked independently even after manifest edits.
        # New labels still run. Keep unknown tools on the exhaustive fallback.
        if re.fullmatch(r"scripts/((test_)?(check|check_all|check_budget|check_cases|full_plan|full_manifest"
                        r"|release|release_imports|playtest)\.py"
                        r"|test_(full_runner|stage_slots|runner_dispatch|release_full)\.py|check_times\.json)", str(path)):
            continue
        result.add(str(path))
    return sorted(result)


def _fixture_users():
    """Reverse literal fixture dependencies, including extends, nested classes and helpers."""
    users = defaultdict(set)
    # The offline generator writes this input on an older checkout.
    users["verify/fixtures/make_old_saves.gd"].add("verify/fixtures/old_saves_36dc407.json.gz")
    for file in (ROOT / "verify").rglob("*.gd"):
        source = file.read_text(encoding="utf-8-sig")
        for dependency in re.findall(r"""['"]res://(verify/[^'"\r\n]+)['"]""", source):
            users[dependency.casefold()].add(file.relative_to(ROOT).as_posix().casefold())
    return users


def _impact(catalog, paths, topics, check):
    """Return the first relevant path per case, independently of input order."""
    additions = {}
    by_file = defaultdict(set)
    for name, (script, _) in catalog.items():
        by_file[f"verify/{script.casefold()}.gd"].add(name)
    for _, primaries, labels, _ in MATRICES:
        for name in primaries.split():
            by_file[f"verify/{catalog[name][0]}.gd"].update(labels.split())
    users = _fixture_users() if any(p.startswith("verify/") for p in paths) else {}
    for path in paths:
        matches = set()
        if path.startswith("verify/"):
            seen, pending = set(), [path]
            while pending:
                source = pending.pop()
                if source not in seen:
                    seen.add(source)
                    matches.update(by_file.get(source, ()))
                    pending.extend(users.get(source, ()))
        else:
            groups = check.PATH_GROUPS.get(path, ())
            hits = {"settings" if g == "settings-load" else g for g in groups}
            for pattern, tags in CHANGES:
                if re.search(pattern, path):
                    hits.update(tags.split())
            # In a local map, works.gd is a venue prop, not the factory host.
            hits.update(set(re.split(r"[/_.-]", path)).intersection(ROOM[:-1]))
            if hits - topics.keys():
                raise ValueError(f"unknown impact group for {path}: {sorted(hits - topics.keys())}")
            for tag in hits:
                matches.update(topics[tag])
            matches.update(check.group_cases(groups))
            if matches - catalog.keys():
                raise ValueError(f"unknown checks for {path}: {sorted(matches - catalog.keys())}")
        # Unknown code, a removed helper with no remaining references, or a
        # global project change has no reliable narrower impact boundary.
        if not matches:
            return dict.fromkeys(catalog, f"Unmapped change {path} requires the exhaustive matrix.")
        for label in matches:
            additions.setdefault(label, f"Affected by {path}.")
    return additions


def _validate(catalog, reviewed, required):
    if not isinstance(catalog, Mapping):
        raise ValueError("expected a case catalog")
    missing = (reviewed | required) - catalog.keys()
    if missing:
        raise ValueError(f"missing full-plan cases: {sorted(missing)}")
    seen = set()
    for name, case in catalog.items():
        if not isinstance(name, str) or not re.fullmatch(r"[\w-]+", name) or name.casefold() in seen:
            raise ValueError(f"invalid or duplicate case label {name!r}")
        seen.add(name.casefold())
        if not isinstance(case, (tuple, list)) or len(case) != 2:
            raise ValueError(f"invalid case mapping for {name}")
        script, args = case
        if (not isinstance(script, str) or not re.fullmatch(r"(?:[\w-]+/)*[\w-]+", script)
                or not isinstance(args, (list, tuple)) or not all(isinstance(arg, str) and arg for arg in args)
                or (args and (args[0] == THEN or args[-1] == THEN))
                or any(a == b == THEN for a, b in zip(args, args[1:]))):
            raise ValueError(f"invalid script or options for {name}")
        if name in reviewed:
            expected = reviewed_command(name)
            actual = script, tuple(args)
            if actual != expected:
                raise ValueError(f"unexpected script or options for {name}: expected {expected!r}, got {actual!r}")


def build(catalog, paths=()):
    """Partition check_all.cases() into unique selected and explicitly deferred labels."""
    import check  # check.py imports the runner, which can itself import this module.

    primary = _primary()
    extra = {}
    topics = defaultdict(set)
    for tags, sources, labels, detail in (*MATRICES, *EXTRA, *_variants()):
        if not tags.split() or not labels.split() or not detail.strip():
            raise ValueError(f"incomplete coverage group for {labels!r}")
        if not sources.split() or not set(sources.split()) <= primary.keys():
            raise ValueError(f"invalid primary checks for {labels}: {sources}")
        for name in labels.split():
            if name in primary or name in extra:
                raise ValueError(f"duplicate full-plan classification for {name}")
            extra[name] = f"{detail} Primary coverage comes from {', '.join(sources.split())}."
            for tag in tags.split():
                topics[tag].add(name)

    required = required_cases(GATES, check.GROUPS)
    _validate(catalog, primary.keys() | extra.keys(), required)
    impacted = _impact(catalog, _paths(paths), topics, check)
    reasons, deferred = {}, {}
    for name in sorted(catalog):
        if name in primary:
            reasons[name] = primary[name]
        elif name not in extra:
            script, args = catalog[name]
            command = " ".join([script, *args])
            reasons[name] = f"Unclassified fixture or variant runs by default ({command})."
        elif name in required:
            reasons[name] = f"Required for full coverage. {extra[name]}"
        elif name in impacted:
            reasons[name] = f"{impacted[name]} {extra[name]}"
        else:
            deferred[name] = extra[name]
    return {"selected": list(reasons), "deferred": deferred, "reasons": reasons}
