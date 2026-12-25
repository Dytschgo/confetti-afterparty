"""Shared data, scenes and pieces for the five interaction option sheets.

Pure stdlib. Every option renders the same 14 states from the same numbers so frames
compare one to one. Art paths are relative to docs/interaction-options/*.html.
"""
from __future__ import annotations

import math
import random

ART = "../../ui/art/"

# ---------------------------------------------------------------- states (same for every option)
STATES = [
    ("01", "play-hud", "Play HUD", "The After Hours mid-clean while sprinting. Three active cooldowns lower right, nothing else asks for attention."),
    ("02", "find-marks", "Find paper (F)", "Hotel Lobby at 93%, 38 scraps left. Every scrap left is marked in place, even behind the desk. The camera never moves."),
    ("03", "shop-supplies", "Supplies tab, just bought", "Fast Motor bought. The shop stays open, cash ticks down, the row shows the next level. No toggle, no key legend."),
    ("04", "shop-abilities", "Unlock Abilities tab", "Same wallet. Find uses F without taking a slot. Shockwave shows estimated pieces cleared in this room, not a multiplier."),
    ("05", "shockwave", "Shockwave fired", "Q used in The After Hours: the count appears as Q starts recharging."),
    ("06", "gallery", "Gallery: third exhibit placed", "Three exhibits found on the floor go on three pedestals. The cleaner comments on each placement."),
    ("07", "doors", "Two wall doors on approach", "Unique door per destination, set in the wall. Prompt appears only on approach. Opens at 100% clean and 3/3 exhibits."),
    ("08", "travel-stats", "Stats at travel", "Walking through the door shows the shift graph. No photos, no keep cleaning, no save and quit."),
    ("09", "lobby-wall", "Lobby collectible wall", "Found items live on the Hotel Lobby wall with their permanent boost. Kept through every prestige."),
    ("10", "pause", "Pause", "Concise. No prestige, titles, mastery or achievements before the first milestone."),
    ("11", "settings", "Settings", "Audio, controls, video, subtitles. Everything the old pause was missing."),
    ("12", "prestige-reveal", "Prestige appears at 1M", "Hidden until 1,000,000 lifetime pieces. Then a separate, voluntary menu shows the milestone ladder."),
    ("13", "prestige-perks", "Prestige perks at 5M", "1M, 2.5M and 5M banked = three points. Pick three permanent perks."),
    ("14", "prestige-confirm", "One confirmed restart", "One confirmation restarts at the Hotel Lobby with all three perks. Collectibles stay on the wall."),
]

MILESTONES = ["1M", "2.5M", "5M", "10M", "25M", "50M", "100M", "1B"]

ARENA = dict(room="The After Hours", idx="02", pct=74, cleaned="44,400", total="60,000", left="15,600",
             cash="$1,960", bag="3.1k", bagmax="8.0k", bagfrac=.39)
LOBBY = dict(room="Hotel Lobby", idx="01", pct=93, cleaned="482", total="520", left="38",
             cash="$4,820", bag="31", bagmax="80", bagfrac=.39)

# key, name, icon, state, seconds, remaining fraction
CDS_PLAY = [("Q", "Shockwave", "shock", "ready", 0, 0), ("C", "Overdrive", "vortex", "cool", 6, .34), ("X", "Magnet", "gust", "empty", 0, 0)]
CDS_FIRED = [("Q", "Shockwave", "shock", "cool", 12, .97), ("C", "Overdrive", "vortex", "ready", 0, 0), ("X", "Magnet", "gust", "empty", 0, 0)]
CDS_LOBBY = [("Q", "Shockwave", "shock", "ready", 0, 0), ("C", "Overdrive", "vortex", "ready", 0, 0), ("X", "Magnet", "gust", "empty", 0, 0)]


def img(name: str, cls: str = "icimg", style: str = "") -> str:
    return f'<img class="{cls}" src="{ART}{name}.png" alt="" style="{style}">'


def svg(name: str, cls: str = "ic", style: str = "") -> str:
    return f'<svg class="{cls}" style="{style}" viewBox="0 0 32 32"><use href="#i-{name}"/></svg>'


SUPPLIES = [
    dict(ic=img("icon_width"), nm="Big Sweep", desc="Sweep a wider path each pass.", lv=(2, 4), dt="+0.30 m › +0.45 m radius", price="$1,150", st="Ready"),
    dict(ic=img("icon_speed"), nm="Fast Motor", desc="Slurp paper in faster.", lv=(2, 4), dt="80 ms › 70 ms pulse", price="$1,280", st="Ready", bought=True),
    dict(ic=img("icon_capacity"), nm="Roomy Bag", desc="More room between unload trips.", lv=(2, 4), dt="300k › 450k bag", price="$5,100", st="Need $850"),
    dict(ic=img("icon_value"), nm="Tip Jar", desc="Better pay for every pickup.", lv=(2, 4), dt="+30% › +40% sales", price="$1,920", st="Ready"),
    dict(ic=img("icon_unload"), nm="Easy Empty", desc="Unload the bag in a flash.", lv=(1, 4), dt="2× unload for 4 s › 6 s", price="$390", st="Ready"),
    dict(ic=svg("step"), nm="Quick Step", desc="Walk faster between piles.", lv=(1, 4), dt="Walk 4.5 › 5.2 m/s", price="$240", st="Ready", move=True),
    dict(ic=svg("sprint"), nm="Second Wind", desc="Sprint, with stamina to spare.", lv=(0, 4), dt="Unlock sprint · 3 s stamina", price="$480", st="Ready", move=True),
]
ABILITIES = [
    dict(ic=svg("find", "ic t"), nm="Find", desc="Marks every scrap left.", short="Mark remaining scraps for 8 s", key="F", lv=None, kind="Utility",
         dt="Press F to mark paper for 8 seconds.", price="Owned", st="No slot"),
    dict(ic=svg("shock"), nm="Shockwave", desc="Clears a wide circle around you.", short="\u224811.4k \u203a \u224818.5k pieces here", key="Q", lv=(2, 4), kind="Active",
         dt="5.5 › 7.0 m · ≈11.4k › ≈18.5k pieces here · refill on pull", price="$5,400", st="Need $1,150"),
    dict(ic=svg("vortex"), nm="Overdrive", desc="Takes more paper with each pull.", short="+50% pull · 4 s › 5 s", key="C", lv=(1, 4), kind="Active",
         dt="Larger pulls · 4 s › 5 s · 18 s recovery", price="$2,200", st="Ready"),
    dict(ic=svg("gust"), nm="Magnet", desc="Extends vacuum reach.", short="+0.60 m · 4 seconds", key="X", lv=(0, 4), kind="Active",
         dt="Blows a +0.60 m · 4 seconds · 20 s", price="$3,600", st="Ready", unlock=True),
]
CASH_BEFORE, CASH_AFTER, SPENT = "$4,820", "$4,250", "−$570"

PERKS = [
    # branch, id, name, effect, chosen
    ("Wallet", "tipper", "Big Tipper", "+50% cash from every bag", True),
    ("Wallet", "float", "Float", "Start each tour with $500", False),
    ("Legs", "marathon", "Marathon", "+60% stamina, faster refill", True),
    ("Legs", "stride", "Long Stride", "Walk speed starts at level 2", False),
    ("Machine", "fuse", "Short Fuse", "−25% on all ability cooldowns", True),
    ("Machine", "headstart", "Head Start", "Fast Motor starts at level 2", False),
]

KEEP = ["5 lobby-wall collectibles and their boosts", "All prestige perks", "Lifetime total 5,031,880 and stats"]
RESET = ["Cash ($4,250)", "Supplies and abilities", "Room progress back to Hotel Lobby"]

# per-30 s pieces in The After Hours (60,000 total) and when Shockwave/Overdrive fired
SPLITS = [1800, 2600, 3400, 4300, 5200, 6100, 6900, 6400, 5600, 5000, 4200, 3300, 2500, 1700, 1000, 0]
SPLITS[-1] = 60000 - sum(SPLITS[:-1])
SHOCK_AT = [2, 5, 7, 9, 12]
TRAVEL = dict(time="7:42", pieces="60,000", cash="+$6,240", best="6,900 / 30 s", shocks="9", exhibits="3 / 3", best_prev="8:15")

ICON_SPRITE = """
<svg width="0" height="0" style="position:absolute" aria-hidden="true">
 <symbol id="i-shock" viewBox="0 0 32 32"><circle cx="16" cy="16" r="3"/><circle cx="16" cy="16" r="8" opacity=".85"/><circle cx="16" cy="16" r="13" opacity=".55"/></symbol>
 <symbol id="i-vortex" viewBox="0 0 32 32"><path d="M16 16c0-2 2-3 3.5-2s1.5 4-1 5.5-6.5.5-7.5-3 1.5-8 6-8.5 9 2.5 9 7.5-4.5 10-10 10S5 23 5 16.5"/></symbol>
 <symbol id="i-gust" viewBox="0 0 32 32"><path d="M4 11h15a4 4 0 1 0-4-4"/><path d="M4 17h21a4 4 0 1 1-4 4"/><path d="M4 23h9"/></symbol>
 <symbol id="i-find" viewBox="0 0 32 32"><circle cx="13" cy="13" r="7.5"/><path d="M19 19l8 8"/><path d="M13 9.5l3.5 3.5-3.5 3.5-3.5-3.5z"/></symbol>
 <symbol id="i-step" viewBox="0 0 32 32"><path d="M6 22c2-6 6-9 10-9l3-5 4 1-1 5 4 4v4H6z"/><path d="M6 26h20"/></symbol>
 <symbol id="i-sprint" viewBox="0 0 32 32"><path d="M5 10h7M3 16h8M5 22h6"/><path d="M14 9l7 7-7 7"/><path d="M20 9l7 7-7 7"/></symbol>
 <symbol id="i-lock" viewBox="0 0 32 32"><rect x="8" y="14" width="16" height="12" rx="2"/><path d="M11 14v-4a5 5 0 0 1 10 0v4"/></symbol>
 <symbol id="i-check" viewBox="0 0 32 32"><path d="M7 17l6 6 12-13"/></symbol>
 <symbol id="i-door" viewBox="0 0 32 32"><path d="M8 28V6h16v22"/><path d="M4 28h24"/><circle cx="20" cy="17" r="1.2"/></symbol>
 <symbol id="i-star" viewBox="0 0 32 32"><path d="M16 4l3.6 7.6 8.4 1-6.2 5.7 1.6 8.3L16 22.5 8.6 26.6l1.6-8.3L4 12.6l8.4-1z"/></symbol>
 <symbol id="i-bell" viewBox="0 0 32 32"><path d="M6 24h20"/><path d="M8 24a8 8 0 0 1 16 0"/><path d="M16 13v-3M13 10h6"/></symbol>
 <symbol id="i-gear" viewBox="0 0 32 32"><circle cx="16" cy="16" r="4.5"/><path d="M16 4v4M16 24v4M4 16h4M24 16h4M7.5 7.5l2.8 2.8M21.7 21.7l2.8 2.8M7.5 24.5l2.8-2.8M21.7 10.3l2.8-2.8"/></symbol>
 <symbol id="i-play" viewBox="0 0 32 32"><path d="M10 7l15 9-15 9z"/></symbol>
 <symbol id="i-exit" viewBox="0 0 32 32"><path d="M13 6H6v20h7"/><path d="M14 16h13M22 11l5 5-5 5"/></symbol>
 <symbol id="i-home" viewBox="0 0 32 32"><path d="M5 15L16 6l11 9"/><path d="M8 13v13h16V13"/></symbol>
 <symbol id="i-record" viewBox="0 0 32 32"><circle cx="16" cy="16" r="12"/><circle cx="16" cy="16" r="3"/><path d="M16 8a8 8 0 0 1 8 8"/></symbol>
 <symbol id="i-shades" viewBox="0 0 32 32"><path d="M3 12h26"/><path d="M5 12l1.5 7a3 3 0 0 0 3 2.5h2a3 3 0 0 0 3-2.5L15 12M17 12l.5 7a3 3 0 0 0 3 2.5h2a3 3 0 0 0 3-2.5L27 12"/></symbol>
 <symbol id="i-trophy" viewBox="0 0 32 32"><path d="M10 5h12v6a6 6 0 0 1-12 0z"/><path d="M10 7H6a4 4 0 0 0 4 5M22 7h4a4 4 0 0 1-4 5"/><path d="M16 17v5M11 27h10l-1-5h-8z"/></symbol>
 <symbol id="i-arrow" viewBox="0 0 32 32"><path d="M6 16h20M19 9l7 7-7 7"/></symbol>
 <symbol id="i-back" viewBox="0 0 32 32"><path d="M26 16H6M13 9l-7 7 7 7"/></symbol>
</svg>"""


# ---------------------------------------------------------------- small pieces
def pips(lv, light=False) -> str:
    if not lv:
        return ""
    on, mx = lv
    cls = "pips lt" if light else "pips"
    return f'<span class="{cls}">' + "".join(f'<i class="{"on" if k < on else ""}"></i>' for k in range(mx)) + "</span>"


def row(d: dict, sel=False, x=0, y=0, w=612, h=70, show_detail=True, flash=False, extra="") -> str:
    """show_detail: True = numbers line, "desc" = original flavour line, "short" = compact numbers."""
    cls = "pl row" + (" sel" if sel else "") + (" off" if d.get("st", "").startswith("Need") or d.get("locked") else "")
    lv = d.get("lv")
    owned = f"Owned {lv[0]}/{lv[1]}" if lv and lv[0] else ("Base" if lv else d.get("kind", ""))
    key = keyc(d["key"], True) if d.get("key") else ""
    stcls = "s ok" if d.get("st") in ("Ready", "No slot") else "s"
    n = "BOUGHT" if flash else ("UNLOCK" if d.get("unlock") else ("" if d.get("price") == "Owned" else "NEXT"))
    c = h - 30  # stretched centre of the row art; bars sit at fixed fractions of it
    nm_top, nm_h = 15 + .01 * c, .40 * c
    dt_top, dt_h = 15 + .565 * c, .35 * c
    nm_fs, dt_fs = max(14, min(16, round(nm_h * .78 + 2))), max(12, min(13.5, round(dt_h * .78 + 1.5, 1)))
    text = {True: d["dt"], "desc": d.get("desc", d["dt"]), "short": d.get("short", d["dt"])}.get(show_detail, "")
    detail = f'<div class="dt" style="top:{dt_top:.1f}px;height:{dt_h:.1f}px;font-size:{dt_fs}px">{text}</div>' if text else ""
    flash_glow = ('<span class="abs" style="inset:0;border-radius:4px;box-shadow:0 0 22px rgba(67,209,193,.55)"></span>' if flash else "")
    return (f'<div class="{cls} abs" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px">{flash_glow}'
            f'<div class="ico" style="top:10px;height:{h - 21}px">{d["ic"]}</div>'
            f'<div class="nm" style="top:{nm_top:.1f}px;height:{nm_h:.1f}px;font-size:{nm_fs}px">{d["nm"]}{key}<span class="lv">{owned} {pips(lv)}</span></div>{detail}'
            f'<div class="pr" style="top:{max(6, h / 2 - 27):.0f}px"><span class="n">{n}</span><span class="v">{d.get("price")}</span><span class="{stcls}">{d.get("st", "")}</span></div>{extra}</div>')


def btn(label, x, y, w, kind="", icon="") -> str:
    ico = svg(icon, "ic", "width:20px;height:20px;margin-right:10px;stroke:currentColor") if icon else ""
    return f'<div class="pl btn {kind} abs" style="left:{x}px;top:{y}px;width:{w}px">{ico}{label}</div>'


def keyc(k, sm=False) -> str:
    return f'<span class="pl keyc{" sm" if sm else ""}">{k}</span>'


def slider(frac, x, y) -> str:
    return (f'<span class="slider abs" style="left:{x}px;top:{y}px"><span class="fill abs" style="width:{int(215 * frac)}px"></span>'
            f'<span class="thumb abs" style="left:{4 + int(215 * frac)}px"></span></span>')


def toggle(on, x, y) -> str:
    return f'<span class="{"tog-on" if on else "tog-off"} abs" style="left:{x}px;top:{y}px"></span>'


SETTINGS = [("Master volume", "s", .8), ("Music", "s", .55), ("Cleaner voice lines", "s", .9),
            ("Mouse sensitivity", "s", .45), ("Field of view", "s", .6), ("Subtitles", "t", True),
            ("Low graphics", "t", False), ("Invert look", "t", False)]


def settings_rows(x, y, w, pitch=46, items=SETTINGS) -> str:
    out = []
    for i, (label, kind, v) in enumerate(items):
        yy = y + i * pitch
        out.append(f'<div class="abs" style="left:{x}px;top:{yy}px;font-size:18px;font-weight:600">{label}</div>')
        if kind == "s":
            out.append(slider(v, x + w - 223, yy + 2))
            if w >= 560:
                out.append(f'<div class="abs muted num" style="left:{x + w - 275}px;top:{yy + 1}px;width:44px;text-align:right;font-size:15px">{int(v * 100)}</div>')
        else:
            out.append(toggle(v, x + w - 77, yy - 2))
        if i < len(items) - 1:
            out.append(f'<div class="abs" style="left:{x}px;top:{yy + pitch - 12}px;width:{w}px;height:1px;background:rgba(167,171,173,.16)"></div>')
    return "".join(out)


# ---------------------------------------------------------------- graphs
def cumulative():
    acc, out = 0, [0]
    for v in SPLITS:
        acc += v
        out.append(acc)
    return out


def line_graph(w, h, color="#43d1c1", area=True, ghost=True, marks=True, label=True) -> str:
    """% cleared over 7:42. Ghost = previous best (8:15). Ticks = Shockwave uses."""
    cum = cumulative()
    n = len(cum) - 1
    pts = [(i / n * w * (462 / 480), h - cum[i] / 60000 * h) for i in range(len(cum))]
    poly = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
    g = []
    for k in range(5):
        yy = h * k / 4
        g.append(f'<line x1="0" x2="{w}" y1="{yy:.1f}" y2="{yy:.1f}" stroke="rgba(167,171,173,.16)"/>')
    if ghost:
        gp = " ".join(f"{(i / n) * w:.1f},{h - (1 - (1 - i / n) ** 1.7) * h:.1f}" for i in range(n + 1))
        g.append(f'<polyline points="{gp}" fill="none" stroke="rgba(239,228,212,.35)" stroke-width="2" stroke-dasharray="5 5"/>')
    if area:
        g.append(f'<polygon points="0,{h} {poly} {pts[-1][0]:.1f},{h}" fill="{color}" opacity=".16"/>')
    g.append(f'<polyline points="{poly}" fill="none" stroke="{color}" stroke-width="3" stroke-linejoin="round"/>')
    if marks:
        for s in SHOCK_AT:
            x, y = pts[s]
            g.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="4.5" fill="#ec7448" stroke="#151719" stroke-width="1.5"/>')
    if label:
        g.append(f'<text x="{w - 4}" y="14" text-anchor="end" fill="rgba(239,228,212,.55)" font-size="12">best 8:15</text>')
    return f'<svg width="{w}" height="{h}" viewBox="0 0 {w} {h}" style="overflow:visible">{"".join(g)}</svg>'


def bar_graph(w, h, color="#43d1c1", peak="#f1b23c") -> str:
    n = len(SPLITS)
    bw = w / n
    mx = max(SPLITS)
    g = []
    for i, v in enumerate(SPLITS):
        bh = v / mx * (h - 6)
        c = peak if v == mx else color
        g.append(f'<rect x="{i * bw + 2:.1f}" y="{h - bh:.1f}" width="{bw - 4:.1f}" height="{bh:.1f}" rx="2" fill="{c}" opacity="{1 if v == mx else .8}"/>')
        if i in SHOCK_AT:
            g.append(f'<rect x="{i * bw + bw / 2 - 3:.1f}" y="{h - bh - 10:.1f}" width="6" height="6" transform="rotate(45 {i * bw + bw / 2:.1f} {h - bh - 7:.1f})" fill="#ec7448"/>')
    return f'<svg width="{w}" height="{h}" viewBox="0 0 {w} {h}" style="overflow:visible">{"".join(g)}</svg>'


# ---------------------------------------------------------------- scenes (world sketches, same for every option)
def scatter_confetti(seed, n, box, colors=("#ec7448", "#43d1c1", "#f1b23c", "#e86a8f", "#efe4d4")) -> str:
    r = random.Random(seed)
    x0, y0, x1, y1 = box
    out = []
    for _ in range(n):
        x, y = r.uniform(x0, x1), r.uniform(y0, y1)
        s = .6 + (y - y0) / max(1, y1 - y0) * .9
        out.append(f'<i class="confetti abs" style="left:{x:.0f}px;top:{y:.0f}px;--r:{r.randint(0, 170)}deg;'
                   f'width:{10 * s:.0f}px;height:{7 * s:.0f}px;background:{r.choice(colors)};opacity:.9"></i>')
    return "".join(out)


FIND_MARKS = [  # (x, y, hidden) on the lobby backdrop's own leftover confetti; dashed = behind the desk or vase
    (22, 642, False), (70, 610, False), (128, 662, False), (54, 700, False), (190, 700, False), (12, 590, False),
    (1188, 604, False), (1236, 642, False), (1150, 690, False), (1252, 700, False), (1218, 568, False), (300, 690, False),
    (60, 392, True), (150, 384, True), (205, 410, True), (290, 396, True)]


def find_scene() -> str:
    marks = "".join(f'<i class="mark{" hid" if h else ""}" style="left:{x:.0f}px;top:{y:.0f}px"></i>' for x, y, h in FIND_MARKS)
    return f'<div class="abs" style="inset:0">{marks}</div>'


def shock_scene() -> str:
    return ('<div class="abs" style="left:250px;top:470px;width:780px;height:230px;border-radius:50%;'
            'background:radial-gradient(closest-side,rgba(20,26,28,.9),rgba(20,26,28,.55) 70%,transparent 100%)"></div>'
            '<div class="abs" style="left:170px;top:440px;width:940px;height:290px;border-radius:50%;border:3px solid rgba(67,209,193,.95);'
            'box-shadow:0 0 30px rgba(67,209,193,.8),inset 0 0 40px rgba(67,209,193,.45)"></div>'
            '<div class="abs" style="left:60px;top:410px;width:1160px;height:350px;border-radius:50%;border:2px solid rgba(67,209,193,.35)"></div>'
            + scatter_confetti(7, 60, (60, 600, 1240, 715)))


def exhibit_svg(kind: str, size=64) -> str:
    colors = {"record": "#efe4d4", "shades": "#ec7448", "trophy": "#f1b23c"}
    return (f'<svg viewBox="0 0 32 32" width="{size}" height="{size}" style="stroke:{colors[kind]};fill:rgba(21,23,25,.6);stroke-width:2;'
            f'stroke-linecap:round;stroke-linejoin:round;filter:drop-shadow(0 4px 6px rgba(0,0,0,.6))"><use href="#i-{kind}"/></svg>')


def pedestal(x, y, letter, kind, placed=True, placing=False, scale=1.0) -> str:
    w = 150 * scale
    glow = "box-shadow:0 0 40px rgba(241,178,60,.55);" if placing else ""
    item = exhibit_svg(kind, int(70 * scale)) if placed else ""
    spark = ('<div class="abs" style="left:50%;top:-30px;width:120px;height:120px;margin-left:-60px;border-radius:50%;'
             'background:radial-gradient(rgba(241,178,60,.55),transparent 65%)"></div>') if placing else ""
    return (f'<div class="abs" style="left:{x}px;top:{y}px;width:{w}px">'
            f'{spark}<div style="display:flex;justify-content:center;height:{80 * scale}px;align-items:flex-end">{item}</div>'
            f'<div style="height:{22 * scale}px;border-radius:50%;background:linear-gradient(#f4ead9,#cbbba3);{glow}"></div>'
            f'<div style="margin:-{11 * scale}px {8 * scale}px 0;height:{150 * scale}px;background:linear-gradient(90deg,#0b3d3c,#12514e 40%,#0b3534);'
            f'border-bottom:{6 * scale}px solid #c89a4b"></div>'
            f'<div style="position:absolute;left:50%;top:{125 * scale}px;transform:translateX(-50%);padding:2px 10px;background:#c89a4b;'
            f'color:#1d2022;font-weight:700;font-size:{13 * scale:.0f}px;letter-spacing:.1em;border-radius:2px">EXHIBIT {letter}</div></div>')


def clean_room() -> str:
    """The After Hours after 100%: same petrol walls and cyan rails, floor without paper."""
    return ('<div class="abs" style="left:0;top:0;width:1280px;height:600px;background:'
            'linear-gradient(rgba(10,12,13,.55),transparent 40%),repeating-linear-gradient(90deg,#1c1f21 0 38px,#25292b 38px 40px)"></div>'
            '<div class="abs" style="left:0;top:196px;width:1280px;height:3px;background:#43d1c1;box-shadow:0 0 14px #43d1c1"></div>'
            '<div class="abs" style="left:0;top:206px;width:1280px;height:3px;background:#43d1c1;opacity:.55"></div>'
            '<div class="abs" style="left:0;top:592px;width:1280px;height:8px;background:#c89a4b"></div>'
            '<div class="abs" style="left:0;top:600px;width:1280px;height:120px;background:linear-gradient(#101314,#1b2022)"></div>'
            '<div class="abs" style="left:-640px;top:600px;width:2560px;height:400px;transform-origin:50% 0;transform:perspective(300px) rotateX(70deg);'
            'background:repeating-linear-gradient(90deg,rgba(67,209,193,.12) 0 2px,transparent 2px 120px),repeating-linear-gradient(rgba(67,209,193,.12) 0 2px,transparent 2px 120px)"></div>')


def gallery_scene() -> str:
    pools = "".join(f'<div class="abs" style="left:{x}px;top:570px;width:{w}px;height:70px;border-radius:50%;background:radial-gradient(closest-side,rgba(241,178,60,{a}),transparent)"></div>'
                    for x, w, a in ((190, 230, .25), (520, 240, .45), (868, 230, .25)))
    return (clean_room() + pools + pedestal(230, 371, "A", "record", scale=.95) + pedestal(908, 371, "B", "shades", scale=.95)
            + pedestal(556, 330, "C", "trophy", placing=True, scale=1.12))


def door_ballroom(x, y, lit=True) -> str:
    glow = "0 0 60px rgba(241,178,60,.45)" if lit else "none"
    rays = "".join(f'<i class="abs" style="left:50%;bottom:0;width:3px;height:120px;background:linear-gradient(#f1b23c,transparent);'
                   f'transform-origin:50% 100%;transform:rotate({a}deg)"></i>' for a in range(-80, 81, 16))
    return f'''<div class="abs" style="left:{x}px;top:{y}px;width:330px;height:470px">
  <div class="abs" style="left:0;top:0;width:330px;height:470px;border-radius:165px 165px 0 0;background:linear-gradient(#efe4d4,#d9c6a8);box-shadow:{glow}"></div>
  <div class="abs" style="left:22px;top:22px;width:286px;height:448px;border-radius:143px 143px 0 0;background:#1d2022;overflow:hidden">
    <div class="abs" style="left:0;top:0;width:286px;height:150px;background:radial-gradient(ellipse at 50% 100%,#f7b267,#ec7448 45%,#7a3550 80%)">{rays}</div>
    <div class="abs" style="left:0;top:150px;width:286px;height:12px;background:#c89a4b"></div>
    <div class="abs" style="left:10px;top:172px;width:128px;height:276px;background:linear-gradient(#0f5c57,#0b3d3c);border:3px solid #c89a4b"></div>
    <div class="abs" style="left:148px;top:172px;width:128px;height:276px;background:linear-gradient(#0f5c57,#0b3d3c);border:3px solid #c89a4b"></div>
    <div class="abs" style="left:126px;top:300px;width:6px;height:46px;background:#f1d18a;border-radius:3px"></div>
    <div class="abs" style="left:154px;top:300px;width:6px;height:46px;background:#f1d18a;border-radius:3px"></div>
    <div class="abs" style="left:30px;top:205px;width:88px;height:88px;border:2px solid rgba(200,154,75,.6);transform:rotate(45deg) scale(.7)"></div>
    <div class="abs" style="left:168px;top:205px;width:88px;height:88px;border:2px solid rgba(200,154,75,.6);transform:rotate(45deg) scale(.7)"></div>
  </div>
  <div class="abs" style="left:58px;top:132px;width:214px;text-align:center;font-weight:700;font-size:23px;letter-spacing:.08em;color:#1d2022;
     background:#efe4d4;padding:6px 0 4px;border:2px solid #c89a4b">SUNRISE<br><span style="font-size:15px;letter-spacing:.3em">BALLROOM</span></div>
</div>'''


def door_lobby(x, y) -> str:
    return f'''<div class="abs" style="left:{x}px;top:{y}px;width:210px;height:330px">
  <div class="abs" style="left:0;top:0;width:210px;height:330px;background:linear-gradient(#5b3a22,#3b2414);border:5px solid #c89a4b"></div>
  <div class="abs" style="left:14px;top:46px;width:86px;height:270px;background:linear-gradient(115deg,rgba(239,228,212,.22),rgba(239,228,212,.05) 40%,rgba(239,228,212,.14));border:3px solid #c89a4b"></div>
  <div class="abs" style="left:110px;top:46px;width:86px;height:270px;background:linear-gradient(115deg,rgba(239,228,212,.22),rgba(239,228,212,.05) 40%,rgba(239,228,212,.14));border:3px solid #c89a4b"></div>
  <div class="abs" style="left:0;top:6px;width:200px;text-align:center;font-weight:700;letter-spacing:.24em;font-size:16px;color:#f1d18a">HOTEL LOBBY</div>
  <div class="abs" style="left:84px;top:150px;width:32px;height:32px;border-radius:50%;background:#c89a4b;box-shadow:inset 0 0 0 4px #8a6326"></div>
</div>'''


DOOR_X, DOOR_Y = 475, 130  # Sunrise Ballroom door, centred on the crosshair


def doors_scene() -> str:
    floor_glow = '<div class="abs" style="left:380px;top:590px;width:520px;height:90px;border-radius:50%;background:radial-gradient(closest-side,rgba(241,178,60,.4),transparent)"></div>'
    return clean_room() + floor_glow + door_ballroom(DOOR_X, DOOR_Y) + door_lobby(930, 270)


def corridor_scene() -> str:
    return ('<div class="abs" style="inset:0;background:radial-gradient(ellipse at 50% 42%,#ffd9a0 0%,#f1b23c 12%,#ec7448 26%,#5a2a3a 50%,#121516 78%)"></div>'
            '<div class="abs" style="left:300px;top:0;width:680px;height:720px;border-left:40px solid #1d2022;border-right:40px solid #1d2022;'
            'box-shadow:inset 0 0 120px rgba(0,0,0,.6)"></div>'
            '<div class="abs" style="left:0;top:0;width:300px;height:720px;background:#121516"></div>'
            '<div class="abs" style="left:980px;top:0;width:300px;height:720px;background:#121516"></div>')


COLLECTIBLES = [
    # name, art, boost, room, found
    ("Party Crown", "item_crown", "+10% tips everywhere", "Hotel Lobby", True),
    ("Stage Remote", "item_remote", "Stage fan blows piles into one lane", "The After Hours", True),
    ("Disco Skate", "item_skate", "+15 bag slots on every trip", "The After Hours", True),
    ("Stage Fan", "item_fan", "+8% walk speed while the bag is empty", "Sunrise Ballroom", True),
    ("Lobby Vac", "item_vac", "Your first vac. +5% motor power", "Hotel Lobby", True),
    ("Gravity Lens", None, "Found in Winter Garden", "Winter Garden", False),
    ("Pearl Impeller", None, "Found in Tidal Observatory", "Tidal Observatory", False),
]


def wall_backdrop() -> str:
    panels = "".join(f'<div class="abs" style="left:{x}px;top:70px;width:300px;height:560px;border:3px solid rgba(200,154,75,.7);'
                     f'box-shadow:inset 0 0 0 10px rgba(239,228,212,.35)"></div>' for x in (20, 340, 660, 980))
    return ('<div class="abs" style="inset:0;background:linear-gradient(#f1dcc4,#e7c9a9 62%,#b88466 62.5%,#a7745a 70%,#d8b89a 70.5%,#cfa98a);"></div>'
            '<div class="abs" style="left:0;top:0;width:1280px;height:60px;background:linear-gradient(#174746,#0f3332);border-bottom:6px solid #c89a4b"></div>'
            + panels +
            '<div class="abs" style="left:0;top:448px;width:1280px;height:272px;background:linear-gradient(#5b3a22,#3a2516);border-top:8px solid #c89a4b"></div>'
            '<div class="abs" style="left:-200px;top:0;width:500px;height:720px;background:radial-gradient(closest-side,rgba(255,220,170,.35),transparent)"></div>')


def page(option, states_html, nav) -> str:
    return f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=1280">
<title>Option {option["id"]} - {option["name"]}</title>
<link rel="stylesheet" href="shared/core.css">
<style>{option.get("css", "")}</style></head>
<body>{ICON_SPRITE}
<header class="sheet-head"><div class="eyebrow">CONFETTI AFTERPARTY · INTERACTION OPTION {option["id"]}</div>
<h1>{option["id"]} · {option["name"]}</h1><p>{option["pitch"]}</p>
<ul>{"".join(f"<li>{b}</li>" for b in option["bullets"])}</ul>
<nav>{nav}</nav></header>
<main class="states">{states_html}</main></body></html>'''
