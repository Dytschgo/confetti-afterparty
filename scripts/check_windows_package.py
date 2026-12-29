"""Audit the finished Windows release without launching it or reading a checkout.

    python scripts/check_windows_package.py path/to/ConfettiAfterparty.exe
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import struct


def package_index(exe):
    """Read the embedded, unencrypted Godot 4.6 PCK v3 directory."""
    def unpack(fmt):
        return struct.unpack(fmt, exe.read(struct.calcsize(fmt)))

    exe.seek(0)
    if exe.read(2) != b"MZ":
        raise ValueError("expected a Windows executable")
    end = exe.seek(-12, 2)
    size, magic = unpack("<Q4s")
    start = end - size
    if magic != b"GDPC" or start <= 0:
        raise ValueError("missing embedded Godot pack")
    exe.seek(start)
    magic, version, major, minor, patch, flags, base, directory = unpack("<4s5IQQ")
    if magic != b"GDPC" or version != 3 or flags != 2 or (major, minor) != (4, 6):
        raise ValueError(f"unsupported pack {version}, flags {flags}, Godot {major}.{minor}.{patch}")
    if not 40 <= base <= directory < size:
        raise ValueError("invalid embedded pack offsets")
    exe.seek(start + directory)
    count, = unpack("<I")
    files = {}
    for _ in range(count):
        length, = unpack("<I")
        if not 0 < length <= 4096 or exe.tell() + length + 36 > end:
            raise ValueError("invalid directory entry")
        name = exe.read(length).rstrip(b"\0").decode().removeprefix("res://")
        offset, length, flags = unpack("<QQ16xI")
        if flags or name in files or base + offset + length > directory:
            raise ValueError(f"invalid or unsupported entry {name}")
        files[name] = (start + base + offset, length)
    return files


# Minimum distinct recordings in each shipped table. A truncated table must not
# silently shrink the set checked against the pack.
VOICE_TABLES = {
    "assets/audio/voice_scripts_neon.json": 98,
    "assets/audio/voice_scripts_muse.json": 46,
}
DIALOGUE = {*VOICE_TABLES, "game/factory/boss/combat_dialogue.json"}
CIRCUIT = ("block", "headers", "scrub", "shift", "overrun", "grid", "green", "road", "valve", "chassis", "latch")
CONTACTS = ("cling", "gold", "crack", "peel", "arc", "lift", "ember", "draft")
SKILLS = ("annihilator", "solar_guillotine", "chrono_singularity",
          "typhoon_drones", "prism_ricochet", "phantom_express")
SKILL_ICONS = (*SKILLS, "magnet", "overdrive", "shock")
# The source paths are stored without .gd. A missing remap can silently disable
# a room or select a fallback before the loader ever asks for a compiled script.
REQUIRED_SCRIPTS = {
    "game/main", "verify/driver", "game/scale/maps/winter/works",
    # VenueArcade selects a controller by room. Orbital uses the separate Orrery
    # controller. Ocean and Tidal select their stage scripts from arrays as well.
    "game/scale/activities/venue_arcade", "game/scale/orrery_arcade",
    *(f"game/scale/activities/{room}/arcade" for room in ("ocean", "neon", "foundry", "tidal", "express")),
    *(f"game/scale/activities/ocean/{site}" for site in ("departures", "freight", "island")),
    *(f"game/scale/activities/tidal/{site}" for site in
      ("whale_gallery", "pearl_current", "sunken_grand", "stage_whale", "stage_pearl", "stage_wreck")),
    "game/scale/maps/ocean/freight", "game/scale/arena_show", "game/scale/deliveries/neon_prize",
    # Solar Guillotine and Chrono Singularity share Annihilator's behavior.
    "game/campaign/skill_registry", "game/campaign/skills/skill_cast", "game/campaign/skills/volumetric_vfx",
    "game/factory/boss/ultras/batched_ultra",
    *(f"game/campaign/skills/{name}_behavior" for name in
      ("annihilator", "typhoon_drones", "prism_ricochet", "phantom_express")),
    *(f"game/campaign/skills/{name}_vfx" for name in SKILLS),
    *(f"game/factory/boss/ultras/ultra_{name}" for name in SKILLS),
    # RoomCard and RoomAssets load these by path before switching scenes.
    "game/scale/grand_tour", "game/factory/factory_host", "game/curtain_call/curtain_call",
    *(f"game/factory/boss/{name}" for name in ("boss_scene", "boss_meshes", "boss_score", "boss_audio",
      "boss_ultra_manager", "cleaner_rig", "proprietor_rig", "boss_hud")),
    *(f"game/factory/valley/{name}" for name in ("workshop", "mill", "citadel", "valley_architecture",
      "valley_paper", "valley_hud", "valley_scene")),
    # JourneyOverlay and QuietList load these controls on demand.
    "ui/campaign_menus", "ui/campaign_shop", "ui/port_counter", "ui/close_button",
}
ROOM_MUSIC = ("lobby", "dance", "sunrise", "winter", "ocean", "neon", "orbital", "aurora",
              "foundry", "tidal", "express", "valley", "boss_phase1", "boss_phase2")
ENCORE = ("ballroom.wav", "glasshouse.wav", "harbour.wav", "stands.wav", "clock.wav", "polar.wav",
          "foundry.ogg", "tank.wav", "platform.wav", "carriage.wav", "ratchet.ogg", "shockwave.ogg", "rebuild.ogg")
# Clips selected in code, outside the JSON pools. Only these five boss beats
# have both speakers recorded. The separate combat dialogue uses captions.
BOSS_BEATS = ("boss_intro", "boss_hit", "boss_phase2", "boss_danger", "boss_victory")
CLEANER = BOSS_BEATS + (
    "start", "dance", "vacuum", "skate", "remote", "fan", "fan-mechanical", "ending",
    "bark_shoes", "bark_foil", "bark_more", "bark_invoice", "bark_glitter", "bark_moving",
    "bark_confetti_tip", "bark_cheap_gin", "bark_champagne", "bark_touch_up", "bark_overtime", "bark_sparkle",
    "garden_bloom", "encore_protest", "story_winter", "story_ocean", "story_neon", "story_foundry",
    "story_orbital", "story_tidal", "story_express", "story_aurora", "story_valley_arrive", "story_valley_detonate",
)
NARRATOR = BOSS_BEATS + (
    "hand_pickup", "station_unload", "buy_vacuum", "vacuum_sweep", "dance_aside", "encore_bonus",
    "story_minigame_win", "story_aurora_door", "story_valley_arrive", "story_valley_detonator",
)

# An absent import leaves no remap to follow. Expand the names the game builds at
# runtime here, so the finished EXE can be checked on a machine without the project.
IMPORT_GROUPS = {
    "ui/fonts/{}.ttf": ("Cinzel", "CinzelDecorative-Bold", "Shrikhand-Regular"),
    "ui/art/{}.png": ("bag_fill", "progress_tick", "slider_thumb", "toggle_off", "toggle_on"),
    "ui/art/confetti_{}.png": ("floor", "left", "right"),
    "ui/art/icon_{}.png": ("capacity", "speed", "unload", "value", "width"),
    "ui/art/item_{}.png": ("crown", "fan", "remote", "skate", "vac"),
    "ui/art/wake_{}.png": ("prism", "saw", "train"),
    "ui/art/skill_{}.png": (*SKILL_ICONS, "disco_ball", "supernova", "time_warp"),
    "assets/art/skills/skill_{}.png": SKILL_ICONS,
    "assets/art/boosts/boost_{}.png": ("all", "power", "reach", "speed", "venue"),
    "assets/art/{}.png": ("confetti-pieces", "guest-101"),
    "game/factory/boss/assets/ui_{}.png": ("mask", "tonic", "try"),
    "game/factory/boss/assets/cleaner_avatar_NK_{}_Grain.png": (
        "BootCuff", "Boot", "Cap", "CoatDark", "Coat", "Lapel", "Leather", "Trouser"),
    "assets/architecture/{}-walls.glb": ("dance", "lobby"),
    "assets/floors/{}-floor.glb": ("dance", "lobby"),
    "assets/scale/{}.glb": ("sunrise", "winter", "ocean", "neon", "orbit", "aurora", "foundry",
                            "tidal", "express", "pelagic", "tidal-whale"),
    "assets/scale/{}-story.glb": ("sunrise", "winter", "ocean"),
    "assets/scale/{}.png": ("incident", "tidal-photos"),
    "assets/props/fight/{}.glb": ("second_try", "sun_tonic"),
    "assets/props/keys/key_{}.glb": range(101, 110),
    "assets/props/minigames/orbital_twins_{}Plasma.png": ("Amber", "Blue"),
    "assets/props/skills/skill_{}.glb": tuple("annihilator_relics" if s == "annihilator" else s for s in SKILLS),
    # Service-station souvenirs are loaded by name when the corresponding hall opens.
    "assets/props/rebuild/{}.glb": ("winter_blossom_tree", "ocean_mail_boat", "neon_kart", "orbital_shuttle",
                                    "aurora_hamlet_kit", "foundry_gondola", "tidal_submersible", "express_locomotive"),
    "assets/audio/narrator/tour_{}.mp3": range(9),
    "assets/audio/valley/blast_{}.wav": range(4),
    "assets/audio/room_music/{}.ogg": ROOM_MUSIC,
    "assets/audio/encore/{}": ENCORE,
    "assets/audio/night_shift/{}.mp3": CLEANER,
    "assets/audio/narrator/{}.mp3": NARRATOR,
    "assets/audio/circuit/{}.wav": CIRCUIT,
    "assets/audio/foley/paper_{}.wav": CONTACTS,
    "assets/audio/casts/{}.wav": SKILLS,
    "assets/audio/skills/ultra_{}.wav": SKILLS,
    "assets/audio/machine/motor_{}.wav": range(1, 12),
    "assets/audio/machine/magnet_{}.wav": range(1, 5),
    "assets/audio/machine/overdrive_{}.wav": range(1, 5),
    "assets/audio/boss/score_{}.ogg": ("arena", "awaken", "phase2"),
    "assets/audio/gallery/place_{}.mp3": ("broom", "monocle", "popper"),
    "game/curtain_call/audio/{}.wav": ("burst_1", "burst_2", "burst_3", "charge", "finale", "recover", "reload"),
}

# The remaining sound banks use assets/audio/<bank>/<cue>.wav.
WAV_BANKS = {
    "arcade": ("air anvil brake comet coupling flipper hoist impact kart launch molten orbit_lock "
               "plunger propeller rail ratchet shutter surge tile_turn turbine wake"),
    "arcane": "seal_1 seal_2 seal_3 seal_4 sunfire",
    "arena": "drum_cymbal drum_kick drum_snare drum_tom encore encore_crowd organ_pipe",
    "aurora": "cascade frost surge",
    "boss": ("bite blast boot boss_hit breath burst click crane crit defeat dodge flask gust hit_confirm hurt "
             "jump land lock paper_cascade punish reload_eject reload_latch reload_rack reload_slam rift riposte "
             "roar roll seal shockwave slam stagger step_1 step_2 step_3 storm sweep swing telegraph tidal "
             "victory whoosh wind_claw wind_heavy wind_sweep wind_thrust wing_unfold"),
    "collector": "brake brushes traction",
    "express": "station_bell steam_whistle",
    "foley": ("bag_full buy cash_commit door_close door_latch door_locked door_open fan_blast hand_paper "
              "hand_paper_02 hand_paper_03 relic_drop relic_found room_tone shop_denied shop_upgrade shop_vac_buy "
              "station_dock ui_back ui_click ui_denied ui_focus vac_idle vac_loaded vac_paper vac_paper_02 "
              "vac_paper_03 vac_start vac_stop"),
    "forge": "glass_flow gold_key plate_1 plate_2 shutter",
    "gallery": "exhibit_cork exhibit_goose exhibit_sale",
    "hotel": "club lobby",
    "mail": "castoff puff",
    "marine": "glass-current liner_departure liner_signal",
    "orbital": "escapement toll weight",
    "passives": "overdrive shock supernova disco_ball magnet time_warp",
    "sunrise": "rail",
    "tidal": "sluice swell",
    "valley": "air awake bolt mill_loop paper_rain sunset_swell take tick",
    "void": "blast core ignition lift piston_strike wind",
    "winter": "bottle_sparkle spring tonic_citrus tonic_winter waterfall",
}

# Keep a floor for the larger model collections, including prepared meshes
# whose names change when rebuilt. Count only direct children of each folder.
MODEL_BANKS = {
    "assets/props": (".glb.import", 31),
    "assets/props/rebuild": (".glb.import", 138),
    "assets/props/minigames": (".glb.import", 19),
    "assets/props/skills": (".png.import", 61),
    "assets/props/melted": (".res", 133),
    "game/factory/boss/assets": (".glb.import", 17),
    "game/factory/valley/assets": (".glb.import", 26),
}

REQUIRED = DIALOGUE | {
    "project.binary", "main.tscn.remap", "default_bus_layout.tres.remap", "drift_pilot.tscn.remap",
    "game/scale/grand_tour.tscn.remap", "game/factory/factory_host.tscn.remap",
    "game/factory/boss/boss_scene.tscn.remap", "game/curtain_call/curtain_call.tscn.remap",
    *(f"{script}.gd.remap" for script in REQUIRED_SCRIPTS),
    "ui/fonts/Cinzel-OFL.txt", "ui/fonts/Shrikhand-OFL.txt", "assets/props/item_wall.res",
    "ui/art/title_party.jpg.import", "assets/icon.svg.import",
    "game/factory/valley/assets/valley_portrait.png.import", "game/curtain_call/curtain_call.glb.import",
    "assets/props/cleanup-station.glb.import", "assets/props/lobby-vac.glb.import",
    "assets/props/lobby-vac-equipped.glb.import", "assets/props/vacuum-grip.glb.import",
    "assets/props/rebuild/winter_juice_press.glb.import", "assets/props/rebuild/winter_juice_glass.glb.import",
    "assets/props/rebuild/winter_spring.glb.import",
    *(template.format(name) + ".import" for template, names in IMPORT_GROUPS.items() for name in names),
    *(f"assets/audio/{bank}/{cue}.wav.import" for bank, cues in WAV_BANKS.items() for cue in cues.split()),
    *(f"assets/audio/sweep/{surface}_{cue}.ogg.import" for surface in ("brass", "felt", "glass")
      for cue in ("clear", "flow", "ready")),
    *(f"assets/audio/skills/{skill}_t{tier}.wav.import" for skill in SKILLS for tier in range(1, 7)),
}
RETIRED = (
    "valley_service.glb", "valley_vacuum.glb", "winter_juice_leaf.glb", "winter_juice_fruit.glb",
    "party-items.png", "photo_complete.wav", "late-checkout.png", "lobby-vac-hardware-v2.png",
    # The similarly named room_music tracks are still used.
    "assets/audio/encore/tidal.ogg", "assets/audio/encore/express.ogg", "arena_encore.mp3",
)


def voice_imports(path, table):
    """Follow the same line IDs as the cleaner and narrator, including per-room pools."""
    imports = set()
    for category, entries in table.items():
        if category in ("narrator_lines", "narrator_general"):
            bank = "narrator"
        elif category in ("cleaner_general_annoyed", "cleaner_room_lines",
                          "cleaner_minigame_happy", "cleaner_room_cleared"):
            bank = "night_shift"
        else:
            continue
        if category == "cleaner_room_lines":
            if not isinstance(entries, dict) or not entries:
                raise ValueError(f"invalid room table: {path}")
            pools = entries.values()
        else:
            pools = [entries]
        for pool in pools:
            if not isinstance(pool, list) or not pool:
                raise ValueError(f"invalid voice pool: {path} ({category})")
            for row in pool:
                if not isinstance(row, dict) or not all(isinstance(row.get(key), str) and row[key].strip()
                                                        for key in ("id", "text")):
                    raise ValueError(f"invalid voice line: {path} ({category})")
                imports.add(f"assets/audio/{bank}/{row['id']}.mp3.import")
    if len(imports) < VOICE_TABLES[path]:
        raise ValueError(f"incomplete voice table: {path} ({len(imports)} recordings)")
    return imports


def unexpected(path):
    if path in REQUIRED or path in {"verify/driver.gdc", "assets/icon.svg", ".godot/global_script_class_cache.cfg",
                                    ".godot/uid_cache.bin"}:
        return False
    name = path.lower()
    # Only the registered UI images, fonts and their licenses belong in these folders.
    if name.startswith(("assets/references/", "assets/audio/foley/generated/", "ui/tests/", "ui/art/", "ui/fonts/",
                        "game/factory/boss/rig_import.", "game/buried/layer_field.")):
        return True
    if any(part in name for part in (*RETIRED, "_prototype.", ".save", ".writing", "/scratch/", "/saves/")):
        return True
    if name.startswith((".godot/imported/", ".godot/exported/")):
        return False  # A matching import or remap is required below.
    return not (name.startswith(("assets/", "game/", "ui/"))
                and name.endswith((".gdc", ".res", ".gdshader", ".gdshaderinc", ".import", ".remap")))


def audit(exe):
    files = package_index(exe)
    errors = []
    referenced = set()
    required = REQUIRED.copy()
    models = Counter()
    for path, (offset, length) in files.items():
        if unexpected(path):
            errors.append(f"unexpected: {path}")
        folder = path.rpartition("/")[0]
        if length and folder in MODEL_BANKS and path.endswith(MODEL_BANKS[folder][0]):
            models[folder] += 1
        if path in DIALOGUE:
            exe.seek(offset)
            data = json.loads(exe.read(length))
            if not isinstance(data, dict) or not data:
                errors.append(f"empty dialogue table: {path}")
            elif path in VOICE_TABLES:
                required.update(voice_imports(path, data))
        if path.endswith((".import", ".remap")):
            # Existence of the sidecar alone doesn't make a resource loadable.
            exe.seek(offset)
            targets = re.findall(rb'(?m)^path(?:\.\w+)?="res://([^"]+)"', exe.read(length))
            if not targets:
                errors.append(f"missing remap target: {path}")
            elif path.endswith(".gd.remap") and targets != [(path.removesuffix(".gd.remap") + ".gdc").encode()]:
                errors.append(f"wrong compiled script: {path}")
            for target in targets:
                dest = target.decode()
                referenced.add(dest)
                if dest not in files or not files[dest][1]:
                    errors.append(f"broken remap: {path} -> {dest}")
    for folder, (suffix, minimum) in MODEL_BANKS.items():
        if models[folder] < minimum:
            errors.append(f"incomplete bank: {folder}/*{suffix} ({models[folder]} found, expected at least {minimum})")
    for path in required:
        if path not in files or not files[path][1]:
            errors.append(f"missing or empty: {path}")
    for path in files.keys() - referenced:
        if path.startswith((".godot/imported/", ".godot/exported/")) or path.endswith(".gdc"):
            errors.append(f"unreferenced payload: {path}")
    if errors:
        raise ValueError("\n".join(sorted(errors)))
    return len(files)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=Path)
    args = parser.parse_args()
    try:
        with args.exe.open("rb") as exe:
            checked = audit(exe)
    except (OSError, ValueError, struct.error) as exc:
        parser.exit(1, f"Windows package FAIL: {exc}\n")
    print(f"Windows package PASS: {checked} files in {args.exe.name}")
