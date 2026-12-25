"""Build the five interaction option sheets plus compare.html and index.html.

    python -I docs/interaction-options/build.py

Writes only into docs/interaction-options/. Stdlib only, deterministic output.
"""
from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from build_common import *  # noqa: E402,F403

OUT = pathlib.Path(__file__).resolve().parent


# =============================================================== base option
class Option:
    id = name = slug = pitch = ""
    bullets: list[str] = []
    css = ""

    # ---- frame plumbing
    def fid(self, sid, slug):
        return f"{self.id}-{sid}-{slug}"

    def render_state(self, sid, slug):
        return getattr(self, "s" + sid)()

    # ---- shared HUD parts (options override what they change)
    def room_plate(self, x, y, d, w=270):
        return (f'<div class="pl room abs" style="left:{x}px;top:{y}px;width:{w}px;height:40px">'
                f'<span class="abs" style="left:18px;top:9px;font-size:19px;font-weight:600">{d["room"]}</span>'
                f'<span class="abs num muted" style="right:24px;top:11px;font-size:15px">{d["idx"]}</span></div>')

    def progress_plate(self, x, y, d, caption="CLEANED"):
        return (f'<div class="fixed f-progress abs" style="left:{x}px;top:{y}px">'
                f'<span class="abs num" style="left:64px;top:6px;width:64px;height:25px;display:flex;align-items:center;justify-content:center;font-size:15px;font-weight:700">{d["pct"]}%</span>'
                f'<span class="abs" style="left:141px;top:9px;width:210px;height:20px;display:flex;align-items:center;justify-content:space-between;color:var(--ink)">'
                f'<b class="caps" style="font-size:11px">{caption}</b><b class="num" style="font-size:14px">{d["cleaned"]} / {d["total"]}</b></span>'
                f'<span class="meter" style="left:23px;top:36px;width:360px;height:8px"><i style="width:{d["pct"]}%"></i></span></div>')

    def cash_plate(self, x, y, cash, w=214, delta=""):
        dl = (f'<div class="pl delta abs num" style="right:0;top:44px;height:28px;padding:0 16px;display:flex;align-items:center;font-weight:700;color:var(--amber)">{delta}</div>' if delta else "")
        return (f'<div class="abs" style="left:{x}px;top:{y}px;width:{w}px"><div class="pl cash" style="height:40px;width:{w}px">'
                f'<span class="abs" style="left:24px;top:9px;width:22px;height:22px;border-radius:50%;background:radial-gradient(#f6d27a,#c89a4b);'
                f'color:#522e14;font-size:13px;font-weight:800;display:flex;align-items:center;justify-content:center">$</span>'
                f'<span class="abs num" style="right:22px;top:6px;font-size:23px;font-weight:700">{cash}</span></div>{dl}</div>')

    def bag_plate(self, x, y, d):
        return (f'<div class="fixed f-bag abs" style="left:{x}px;top:{y}px">'
                f'<b class="abs caps" style="left:46px;top:10px;font-size:11px;color:var(--ivory)">BAG</b>'
                f'<b class="abs num" style="left:170px;top:9px;font-size:14px;color:var(--ink)">{d["bag"]} / {d["bagmax"]}</b>'
                f'<span class="meter" style="left:12px;top:36px;width:305px;height:13px"><span class="bagfill" style="width:{int(d["bagfrac"] * 100)}%"></span></span></div>')

    def shelf(self, x, y, cds):
        out = [f'<div class="fixed f-shelf abs" style="left:{x}px;top:{y}px">']
        for i, (k, nm, ic, st, secs, p) in enumerate(cds):
            sx = (31.5, 98.5, 165)[i]
            inner = ""
            if st == "empty":
                inner = svg("lock", "ic", "width:20px;height:20px;opacity:.28")
            else:
                inner = svg(ic, "ic", "width:30px;height:30px")
                if st == "cool":
                    inner += f'<span class="cd" style="--p:{p};border-radius:6px"></span><span class="cdnum">{secs}</span>'
                else:
                    inner += '<span class="abs" style="inset:2px;border-radius:6px;box-shadow:inset 0 0 12px rgba(67,209,193,.55)"></span>'
            key = "" if st == "empty" else f'<b class="abs" style="left:4px;top:1px;font-size:10px;color:var(--ivory-dim)">{k}</b>'
            out.append(f'<div class="abs" style="left:{sx}px;top:10px;width:53.5px;height:52px;display:flex;align-items:center;justify-content:center;border-radius:6px">{inner}{key}</div>')
        out.append("</div>")
        return "".join(out)

    # ---- the 14 states. Options override the menus and overlays.
    def frame(self, sid, slug, bg, inner):
        return f'<div class="frame {bg}" id="{self.fid(sid, slug)}">{inner}</div>'

    def s01(self):
        return self.frame("01", "play-hud", "bg-arena", '<i class="crosshair"></i>' + self.hud(ARENA, CDS_PLAY, stamina=.64))

    def s02(self):
        return self.frame("02", "find-marks", "bg-lobby", find_scene() + '<i class="crosshair"></i>' + self.hud(LOBBY, CDS_LOBBY) + self.find_overlay())

    def s03(self):
        return self.frame("03", "shop-supplies", "bg-lobby", self.shop("supplies"))

    def s04(self):
        return self.frame("04", "shop-abilities", "bg-lobby", self.shop("abilities"))

    def s05(self):
        d = dict(ARENA, pct=93, cleaned="55,812", left="4,188", cash="$3,101")
        return self.frame("05", "shockwave", "bg-arena", shock_scene() + '<i class="crosshair"></i>' + self.hud(d, CDS_FIRED) + self.shock_overlay())

    def s06(self):
        d = dict(ARENA, pct=100, cleaned="60,000", left="0", cash="$3,580")
        return self.frame("06", "gallery", "", gallery_scene() + '<i class="crosshair"></i>' + self.hud(d, CDS_LOBBY) + self.gallery_overlay()
                          + '<div class="sub"><b>Cleaner</b>Exhibit C: a trophy for “Most Confetti Per Square Metre.” Earned it.</div>')

    def s07(self):
        d = dict(ARENA, pct=100, cleaned="60,000", left="0", cash="$3,580")
        return self.frame("07", "doors", "", doors_scene() + '<i class="crosshair"></i>' + self.hud(d, CDS_LOBBY) + self.door_overlay())

    def s08(self):
        return self.frame("08", "travel-stats", "", self.travel())

    def s09(self):
        return self.frame("09", "lobby-wall", "", self.wall())

    def s10(self):
        return self.frame("10", "pause", "bg-arena", '<div class="scrim"></div>' + self.pause())

    def s11(self):
        return self.frame("11", "settings", "bg-arena", '<div class="scrim"></div>' + self.settings())

    def s12(self):
        return self.frame("12", "prestige-reveal", "bg-lobby", self.prestige_reveal())

    def s13(self):
        return self.frame("13", "prestige-perks", "bg-lobby", '<div class="scrim"></div>' + self.perks())

    def s14(self):
        return self.frame("14", "prestige-confirm", "bg-lobby", '<div class="scrim"></div>' + self.confirm())


def lamp(x, y, label, on=True):
    c = "#43d1c1" if on else "#4a4f52"
    return (f'<div class="abs" style="left:{x}px;top:{y}px;display:flex;align-items:center;gap:6px;font-size:13px;font-weight:700;color:#1d2022">'
            f'<i style="width:12px;height:12px;border-radius:50%;background:{c};box-shadow:0 0 10px {c}"></i>{label}</div>')


# =============================================================== A · Front Desk
class FrontDesk(Option):
    id, slug, name = "A", "front-desk", "Front Desk"
    pitch = ("The faithful one. The Hotel Lobby Supplies menu exactly as it shipped, with one extra tab in its title bar. "
             "HUD keeps today's corners; the three active abilities move into the bottom-right shelf where items used to be. "
             "Prestige is a separate Late Checkout ledger at the front desk bell.")
    bullets = ["Shop: original left vac card + right rows; tab sits in the ivory title bar",
               "Cooldowns: relic shelf sockets with a dark sweep and seconds",
               "Prompts: one small prompt plate, bottom centre, only on approach",
               "Travel: one dialog card with a %-over-time line and four stat plates",
               "Pause: one top card, four buttons in a row",
               "Prestige: Late Checkout ledger, three columns of perks"]

    def hud(self, d, cds, stamina=None):
        st = ""
        if stamina is not None:
            st = (f'<div class="abs" style="left:24px;top:620px;width:320px;height:14px;display:flex;align-items:center;gap:8px">'
                  f'<b class="caps" style="font-size:10px;color:var(--amber)">SPRINT</b><span class="meter" style="left:62px;width:258px;height:6px;top:4px">'
                  f'<i style="width:{int(stamina * 100)}%;filter:hue-rotate(-120deg) saturate(1.6)"></i></span></div>')
        return (self.room_plate(20, 18, d) + self.progress_plate(441, 14, d) + self.cash_plate(1046, 18, d["cash"])
                + st + self.bag_plate(18, 644, d) + self.shelf(1012, 630, cds))

    def prompt(self, key, text, y=560):
        return (f'<div class="abs" style="left:0;right:0;top:{y}px;display:flex;justify-content:center">'
                f'<div class="pl prompt" style="height:40px;padding:0 20px 0 14px;display:flex;align-items:center;gap:22px;font-size:17px;font-weight:600">'
                f'{keyc(key)}<span>{text}</span></div></div>')

    def find_overlay(self):
        return ('<div class="abs" style="left:0;right:0;top:76px;display:flex;justify-content:center">'
                '<div style="background:rgba(21,23,25,.82);border:1px solid rgba(167,171,173,.5);border-radius:3px;padding:3px 12px;font-size:14px;font-weight:600">'
                f'<span class="teal">{LOBBY["left"]} left</span> · marked</div></div>')

    def shock_overlay(self):
        return ('<div class="abs" style="left:0;right:0;top:250px;text-align:center">'
                '<div class="num" style="font-size:54px;font-weight:700;text-shadow:0 0 18px rgba(67,209,193,.9),0 2px 0 #000">11,412</div>'
                '<div class="caps teal" style="font-size:13px">pieces · shockwave</div></div>'
                '<div class="pl delta abs num" style="right:20px;top:64px;height:28px;padding:0 16px;display:flex;align-items:center;font-weight:700;color:var(--amber)">+$1,141</div>')

    def gallery_overlay(self):
        return ('<div class="abs" style="left:0;right:0;top:76px;display:flex;justify-content:center">'
                '<div style="background:rgba(21,23,25,.82);border:1px solid rgba(167,171,173,.5);border-radius:3px;padding:3px 12px;font-size:14px;font-weight:600">'
                'Exhibits <span class="teal">3 / 3</span></div></div>')

    def door_overlay(self):
        return ('<div class="abs" style="left:535px;top:86px;width:210px;height:30px;background:#efe4d4;border:2px solid #c89a4b"></div>'
                + lamp(552, 94, "100%") + lamp(664, 94, "3/3") + self.prompt("E", "Sunrise Ballroom", 606))

    def shop(self, tab):
        x, y, w, h = 150, 48, 980, 624
        sup = tab == "supplies"
        t_on = 'style="color:var(--ink)"'
        t_off = 'style="color:#6b6f70"'
        tabs = (f'<div class="abs" style="left:70px;top:11px;display:flex;gap:26px;font-size:19px;font-weight:600">'
                f'<span {t_on if sup else t_off}>Supplies{"<i class=abs style=left:0;right:0;bottom:-4px;height:3px;background:var(--teal)></i>" if sup else ""}</span>'
                f'<span {t_off if sup else t_on}>Unlock Abilities{"" if sup else "<i class=abs style=left:0;right:0;bottom:-4px;height:3px;background:var(--teal)></i>"}</span></div>')
        cash = (f'<div class="abs" style="right:92px;top:12px;display:flex;align-items:baseline;gap:10px;color:var(--ink)">'
                f'<span class="caps" style="font-size:11px;color:var(--ink-muted)">CASH ON HAND</span><b class="num" style="font-size:20px">{CASH_AFTER}</b></div>'
                f'<div class="pl delta abs num" style="right:86px;top:44px;height:28px;padding:0 16px;display:flex;align-items:center;font-weight:700;color:var(--amber)">{SPENT}</div>')
        if sup:
            left = (f'<div class="pl slot own abs" style="left:44px;top:70px;width:250px;height:448px;display:flex;flex-direction:column;align-items:center">'
                    f'{img("item_vac", "", "width:180px;margin-top:46px")}<div style="font-size:24px;font-weight:600;margin-top:22px">Lobby Vac</div>'
                    f'<div class="teal" style="margin-top:6px;font-size:16px">Motor 2/4 · 1,732 per pulse</div>'
                    f'<div class="muted" style="margin-top:4px;font-size:15px">Bag 300k · walk 4.5 m/s</div></div>')
            rows = "".join(row(r, sel=r.get("bought"), x=318, y=70 + i * 66, w=616, h=64, flash=r.get("bought")) for i, r in enumerate(SUPPLIES))
        else:
            left = (f'<div class="pl slot own abs" style="left:44px;top:70px;width:250px;height:448px;display:flex;flex-direction:column;align-items:center">'
                    f'<div class="caps teal" style="margin-top:34px">ON YOUR HUD</div>'
                    f'<div style="margin-top:14px;transform:scale(.92)">{self.shelf(0, 0, CDS_LOBBY).replace("abs", "", 1)}</div>'
                    f'<div class="muted" style="margin:22px 26px 0;font-size:15px;text-align:center">Find uses F and leaves all three slots free.</div>'
                    f'<div style="margin-top:26px;display:flex;align-items:center;gap:10px;font-size:16px">{svg("find", "ic t", "width:26px;height:26px")}Find · owned</div></div>')
            rows = "".join(row(r, x=318, y=70 + i * 78, w=616, h=70) for i, r in enumerate(ABILITIES))
        back = btn("Back to the floor", 44, 540, 250, "sec")
        return (f'<div class="scrim"></div><div class="pl shell abs" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px">'
                f'{tabs}{cash}{left}{rows}{back}</div>')

    def travel(self):
        stats = [(TRAVEL["time"], "TIME · BEST 8:15"), (TRAVEL["pieces"], "PIECES · 100%"), (TRAVEL["cash"], "EARNED"), (TRAVEL["shocks"], "SHOCKWAVES")]
        plates = "".join(f'<div class="pl stat abs" style="left:{40 + i * 186}px;top:332px;width:174px;height:64px;text-align:center;color:var(--ink)">'
                         f'<div class="num" style="font-size:24px;font-weight:700;margin-top:6px">{v}</div><div class="caps" style="font-size:10px;color:var(--ink-muted)">{c}</div></div>'
                         for i, (v, c) in enumerate(stats))
        return (corridor_scene() + '<div class="scrim light"></div>'
                f'<div class="pl dialog abs" style="left:250px;top:120px;width:780px;height:480px">'
                f'<div class="caps teal abs" style="left:40px;top:48px">THE AFTER HOURS · CLEARED · EXHIBITS 3/3</div>'
                f'<div class="abs" style="left:40px;top:68px;font-size:34px;font-weight:700">On to the Sunrise Ballroom</div>'
                f'<div class="abs" style="left:40px;top:128px">{line_graph(700, 170)}</div>'
                f'<div class="abs muted" style="left:40px;top:304px;font-size:12px"><span class="coral">●</span> Shockwave · dashed = best run</div>'
                f'{plates}{btn("Continue", 520, 412, 220, "focus")}'
                f'<div class="abs" style="left:432px;top:424px">{keyc("E")}</div></div>')

    def wall(self):
        items = []
        for i, (nm, art, boost, room, found) in enumerate(COLLECTIBLES):
            x = 60 + i * 172
            body = img(art, "", "max-width:120px;max-height:120px") if found else '<div style="width:90px;height:110px;border-radius:40px 40px 10px 10px;background:rgba(29,32,34,.25)"></div>'
            items.append(f'<div class="abs" style="left:{x}px;top:250px;width:150px;display:flex;flex-direction:column;align-items:center">'
                         f'<div style="height:140px;display:flex;align-items:flex-end">{body}</div>'
                         f'<div style="width:150px;height:14px;background:linear-gradient(#c89a4b,#8a6326);margin-top:4px"></div>'
                         f'<div style="margin-top:10px;padding:3px 8px;background:{"#c89a4b" if found else "rgba(29,32,34,.35)"};color:#1d2022;font-size:12px;font-weight:700;letter-spacing:.08em">{nm.upper() if found else "???"}</div></div>')
        tip = (f'<div class="pl objective abs" style="left:500px;top:470px;width:330px;height:46px;padding-left:44px;display:flex;flex-direction:column;justify-content:center">'
               f'<b style="font-size:15px">Disco Skate</b><span class="teal" style="font-size:13px">+15 bag slots on every trip · kept forever</span></div>')
        title = '<div class="abs" style="left:0;right:0;top:120px;text-align:center;font-size:30px;font-weight:700;letter-spacing:.3em;color:#0f3332">LOST &amp; FOUND</div>'
        return wall_backdrop() + title + "".join(items) + '<i class="crosshair" style="left:476px;top:330px;border-color:#1d2022"></i>' + tip + self.hud(LOBBY, CDS_LOBBY).split('<div class="fixed f-bag')[0]

    def pause(self):
        return (f'<div class="pl dialog abs" style="left:170px;top:40px;width:940px;height:200px">'
                f'<div class="caps teal abs" style="left:40px;top:46px">ROOM 02 · 74% CLEAN · EXHIBITS 2/3</div>'
                f'<div class="abs" style="left:40px;top:66px;font-size:32px;font-weight:700">The After Hours</div>'
                + btn("Resume", 40, 128, 200, "focus") + btn("Settings", 254, 128, 200, "sec") + btn("Hotel Lobby", 468, 128, 200, "sec")
                + btn("Quit to title", 682, 128, 218, "sec") + '</div>')

    def settings(self):
        return (f'<div class="pl dialog abs" style="left:170px;top:60px;width:940px;height:520px">'
                f'<div class="caps teal abs" style="left:40px;top:46px">PAUSE / SETTINGS</div>'
                f'<div class="abs" style="left:40px;top:66px;font-size:32px;font-weight:700">Settings</div>'
                f'<div class="caps muted abs" style="left:40px;top:130px">SOUND</div><div class="caps muted abs" style="left:490px;top:130px">PLAY</div>'
                + settings_rows(40, 160, 400, 52, SETTINGS[:3]) + settings_rows(490, 160, 410, 52, SETTINGS[3:])
                + btn("Back", 40, 440, 200, "focus") + "</div>")

    def prestige_reveal(self):
        ladder = "".join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:4px;width:70px">'
                         f'<i style="width:14px;height:14px;transform:rotate(45deg);background:{"var(--amber)" if i == 0 else "transparent"};border:2px solid {"var(--amber)" if i == 0 else "rgba(239,228,212,.4)"}"></i>'
                         f'<b class="num" style="font-size:13px;color:{"var(--amber)" if i == 0 else "var(--ivory-dim)"}">{m}</b></div>' for i, m in enumerate(MILESTONES))
        return (self.hud(dict(LOBBY, pct=100, cleaned="520", left="0"), CDS_LOBBY)
                + '<div class="abs" style="left:115px;top:270px;width:120px;height:80px;border-radius:50%;background:radial-gradient(closest-side,rgba(241,178,60,.7),transparent)"></div>'
                + '<div class="abs" style="left:96px;top:232px;padding:3px 10px;background:rgba(21,23,25,.85);border:1px solid var(--amber);font-size:13px;font-weight:600;border-radius:3px">'
                  '<span class="amber">●</span> Late Checkout · ring the bell</div>'
                + f'<div class="pl alert abs" style="left:390px;top:86px;width:500px;height:120px;padding:18px 26px">'
                  f'<div class="caps amber">LIFETIME 1,000,000 PIECES</div><div style="font-size:22px;font-weight:700;margin-top:2px">Late Checkout is open</div>'
                  f'<div style="display:flex;justify-content:space-between;margin-top:10px">{ladder}</div></div>')

    def perks(self):
        cols = {}
        for br, pid, nm, eff, ch in PERKS:
            cols.setdefault(br, []).append((nm, eff, ch))
        out = []
        for ci, (br, ps) in enumerate(cols.items()):
            x = 40 + ci * 296
            out.append(f'<div class="caps teal abs" style="left:{x}px;top:204px">{br}</div>')
            for pi, (nm, eff, ch) in enumerate(ps):
                out.append(f'<div class="pl slot{" own" if ch else ""} abs" style="left:{x}px;top:{232 + pi * 120}px;width:280px;height:108px;padding:18px 20px">'
                           f'<div style="display:flex;justify-content:space-between;align-items:center"><b style="font-size:19px">{nm}</b>'
                           f'{svg("check", "ic t", "width:22px;height:22px") if ch else ""}</div>'
                           f'<div class="muted" style="font-size:14px;margin-top:6px">{eff}</div></div>')
        pts = "".join(f'<i style="width:16px;height:16px;transform:rotate(45deg);background:var(--amber);display:inline-block;margin-right:12px"></i>' for _ in range(3))
        return (f'<div class="pl dialog abs" style="left:150px;top:30px;width:980px;height:660px">'
                f'<div class="caps teal abs" style="left:40px;top:46px">LATE CHECKOUT · PERMANENT · VOLUNTARY</div>'
                f'<div class="abs" style="left:40px;top:66px;font-size:32px;font-weight:700">Choose what stays with you</div>'
                f'<div class="abs" style="left:40px;top:124px;display:flex;align-items:center;gap:6px">{pts}<span style="font-size:16px">3 of 3 points placed · '
                f'<span class="muted">earned at 1M, 2.5M, 5M · next at 10M</span></span></div>'
                + "".join(out) + btn("Check out…", 640, 588, 300, "focus") + btn("Not yet", 40, 588, 200, "sec") + "</div>")

    def confirm(self):
        keep = "".join(f'<li>{k}</li>' for k in KEEP)
        reset = "".join(f'<li>{k}</li>' for k in RESET)
        return (f'<div class="pl dialog abs" style="left:290px;top:110px;width:700px;height:500px">'
                f'<div class="caps amber abs" style="left:40px;top:46px">LATE CHECKOUT</div>'
                f'<div class="abs" style="left:40px;top:66px;font-size:30px;font-weight:700">Restart at the Hotel Lobby?</div>'
                f'<div class="abs" style="left:40px;top:116px;font-size:16px" >Big Tipper · Marathon · Short Fuse become permanent.</div>'
                f'<div class="abs" style="left:40px;top:160px;width:300px"><div class="caps teal">YOU KEEP</div><ul style="margin:8px 0 0 18px;line-height:1.7">{keep}</ul></div>'
                f'<div class="abs" style="left:370px;top:160px;width:300px"><div class="caps coral">STARTS OVER</div><ul style="margin:8px 0 0 18px;line-height:1.7">{reset}</ul></div>'
                + btn("Not yet", 40, 410, 220, "sec") + btn("Check out and restart", 300, 410, 360, "focus") + "</div>")


# =============================================================== B · Inspector
class Inspector(Option):
    id, slug, name = "B", "inspector", "Inspector"
    pitch = ("The original Supplies shell, but its left card becomes a live inspector for whatever row you point at: "
             "now versus next, in real numbers, with one Buy button. Prompts attach to the object you are looking at. "
             "Cooldowns are three round dials. Prestige is a Guest Book you sign.")
    bullets = ["Shop: left card = inspector (now › next, measured numbers); rows are name, pips, price only",
               "Cooldowns: three brass dials with a conic sweep",
               "Prompts: small world tag with a leader line to the object",
               "Travel: door opens left, a tall shift report slides in right",
               "Pause: left rail over the frozen room",
               "Prestige: Guest Book, stamps on the left page, perks on the right"]
    css = """
.dial{position:absolute;width:62px;height:62px;border-radius:50%;background:radial-gradient(circle at 35% 30%,#3a3d40,#151719 70%);
 box-shadow:0 0 0 3px #a7abad,0 0 0 5px #2a2c2e,0 4px 10px rgba(0,0,0,.6);display:flex;align-items:center;justify-content:center}
.dial.ready{box-shadow:0 0 0 3px #43d1c1,0 0 0 5px #2a2c2e,0 0 16px rgba(67,209,193,.6)}
.dial.empty{background:rgba(21,23,25,.5);box-shadow:0 0 0 2px rgba(167,171,173,.35)}
.dial .k{position:absolute;bottom:-20px;left:0;right:0;text-align:center;font-size:11px;font-weight:700;color:var(--ivory-dim)}
.wtag{position:absolute;display:flex;align-items:center;gap:8px;padding:4px 10px 4px 5px;background:rgba(21,23,25,.86);
 border:1px solid rgba(167,171,173,.55);border-radius:3px;font-size:14px;font-weight:600;white-space:nowrap}
.wtag::after{content:"";position:absolute;left:-26px;top:50%;width:26px;height:1px;background:rgba(239,228,212,.7)}
.wdot{position:absolute;width:8px;height:8px;margin:-4px;border-radius:50%;background:var(--ivory);box-shadow:0 0 8px #000}
.book{position:absolute;background:linear-gradient(90deg,#efe4d4,#e6d7c0 48%,#c9b597 50%,#e6d7c0 52%,#efe4d4);color:var(--ink);
 border-radius:6px;box-shadow:0 0 0 8px #12393b,0 0 0 11px #c89a4b,0 30px 60px rgba(0,0,0,.6)}
.stamp{position:absolute;width:96px;height:96px;border-radius:50%;border:3px solid;display:flex;flex-direction:column;align-items:center;justify-content:center;
 font-weight:800;transform:rotate(-12deg)}
"""

    def dials(self, cds):
        out = []
        pos = [(1052, 612), (1124, 596), (1196, 612)]
        for (k, nm, ic, st, secs, p), (x, y) in zip(cds, pos):
            cls = {"ready": "dial ready", "cool": "dial", "empty": "dial empty"}[st]
            inner = svg("lock", "ic", "width:18px;height:18px;opacity:.35") if st == "empty" else svg(ic, "ic", "width:28px;height:28px")
            if st == "cool":
                inner += f'<span class="cd" style="--p:{p}"></span><span class="cdnum">{secs}</span>'
            out.append(f'<div class="{cls}" style="left:{x}px;top:{y}px">{inner}<span class="k">{"" if st == "empty" else k}</span></div>')
        return "".join(out)

    def hud(self, d, cds, stamina=None):
        st = ""
        if stamina is not None:
            r, c = 26, 2 * 3.14159 * 26
            st = (f'<svg class="abs" style="left:610px;top:330px" width="60" height="60" viewBox="0 0 60 60">'
                  f'<circle cx="30" cy="30" r="{r}" fill="none" stroke="rgba(239,228,212,.18)" stroke-width="3" stroke-dasharray="{c * .3:.1f} {c:.1f}" transform="rotate(-50 30 30)"/>'
                  f'<circle cx="30" cy="30" r="{r}" fill="none" stroke="#f1b23c" stroke-width="3" stroke-linecap="round" stroke-dasharray="{c * .3 * stamina:.1f} {c:.1f}" transform="rotate(-50 30 30)"/></svg>')
        top = (f'<div class="abs" style="left:440px;top:20px;width:400px;text-align:center">'
               f'<div style="display:flex;justify-content:space-between;font-size:13px;font-weight:600;margin-bottom:5px"><span class="muted">{d["room"]}</span>'
               f'<span class="num">{d["pct"]}%</span></div><span class="meter" style="position:relative;display:block;width:400px;height:7px"><i style="width:{d["pct"]}%"></i></span></div>')
        return top + self.cash_plate(1046, 18, d["cash"]) + st + self.bag_plate(18, 644, d) + self.dials(cds)

    def wtag(self, ax, ay, key, text, sub=""):
        k = keyc(key, True) if key else ""
        s = f'<span class="muted" style="font-weight:400;font-size:13px">{sub}</span>' if sub else ""
        return f'<i class="wdot" style="left:{ax}px;top:{ay}px"></i><div class="wtag" style="left:{ax + 26}px;top:{ay - 15}px">{k}{text}{s}</div>'

    def find_overlay(self):
        return f'<div class="abs muted" style="left:600px;top:380px;width:80px;text-align:center;font-size:13px;font-weight:600"><span class="teal">{LOBBY["left"]}</span> left</div>'

    def shock_overlay(self):
        return (self.wtag(1040, 520, "", '<span class="num" style="font-size:22px">11,412</span>', "pieces")
                + '<div class="abs num" style="left:1180px;top:62px;font-weight:700;color:var(--amber)">+$1,141</div>')

    def gallery_overlay(self):
        return self.wtag(690, 380, "E", "Place", "Exhibit C · 3 of 3")

    def door_overlay(self):
        return (self.wtag(720, 330, "E", "Sunrise Ballroom")
                + f'<div class="abs" style="left:746px;top:352px;padding:4px 10px;font-size:13px;background:rgba(21,23,25,.86);border:1px solid rgba(167,171,173,.4);border-top:0;line-height:1.5">'
                  f'<span class="teal">✓</span> 100% clean<br><span class="teal">✓</span> Exhibits 3/3</div>')

    def shop(self, tab):
        sup = tab == "supplies"
        tabs = (f'<div class="abs" style="left:70px;top:11px;font-size:19px;font-weight:600;color:var(--ink)">Supplies</div>'
                + btn("Supplies", 410, 62, 200, "" if sup else "sec") + btn("Unlock Abilities", 624, 62, 250, "sec" if sup else ""))
        tabs = tabs.replace(">Supplies</div>", ">" + ("Supplies" if sup else "Unlock Abilities") + "</div>", 1)
        cash = (f'<div class="abs" style="right:92px;top:12px;display:flex;align-items:baseline;gap:10px;color:var(--ink)"><span class="caps" style="font-size:11px;color:var(--ink-muted)">CASH</span>'
                f'<b class="num" style="font-size:20px">{CASH_AFTER}</b></div>')
        if sup:
            d = SUPPLIES[1]
            insp = (f'<div class="abs" style="left:0;right:0;top:28px;display:flex;justify-content:center">{img("icon_speed", "", "width:84px")}</div>'
                    f'<div class="abs" style="left:28px;top:112px;font-size:28px;font-weight:700">Fast Motor</div>'
                    f'<div class="abs" style="left:28px;top:150px;display:flex;gap:10px;align-items:center">{pips((2, 4), True)}<span class="teal" style="font-size:14px;font-weight:600">Bought · level 2</span></div>'
                    f'<div class="abs muted" style="left:28px;top:186px;font-size:14px">Pulse interval. Lower is faster slurping.</div>'
                    + self.cmp(28, 218, "Now", "80 ms", .62) + self.cmp(28, 262, "Next", "70 ms", .71, True)
                    + f'<div class="abs muted" style="left:28px;top:310px;font-size:14px">≈ +14% pieces per second</div>'
                    + f'<div class="abs" style="left:28px;top:350px;width:300px;display:flex;justify-content:space-between;align-items:baseline"><span class="caps teal">LEVEL 3</span><b class="num" style="font-size:26px">$1,280</b></div>'
                    + btn("Buy level 3", 24, 392, 312, "focus"))
            rows = "".join(row(r, sel=r.get("bought"), x=420, y=120 + i * 64, w=560, h=62, show_detail="desc") for i, r in enumerate(SUPPLIES))
        else:
            insp = (f'<div class="abs" style="left:0;right:0;top:20px;display:flex;justify-content:center">'
                    f'<svg width="150" height="96" viewBox="0 0 150 96"><ellipse cx="75" cy="48" rx="46" ry="30" fill="rgba(67,209,193,.15)" stroke="#43d1c1" stroke-width="2"/>'
                    f'<ellipse cx="75" cy="48" rx="70" ry="44" fill="none" stroke="#f1b23c" stroke-width="2" stroke-dasharray="6 5"/><circle cx="75" cy="48" r="4" fill="#efe4d4"/></svg></div>'
                    f'<div class="abs" style="left:28px;top:122px;font-size:28px;font-weight:700;display:flex;gap:10px;align-items:center">Shockwave {keyc("Q", True)}</div>'
                    f'<div class="abs" style="left:28px;top:160px;display:flex;gap:10px;align-items:center">{pips((2, 4), True)}<span class="muted" style="font-size:14px">level 2 · refill by sweeping</span></div>'
                    f'<div class="abs caps muted" style="left:28px;top:194px;font-size:11px">MEASURED IN THIS ROOM</div>'
                    + self.cmp(28, 214, "Radius", "5.5 m › 7.0 m", .55) + self.cmp(28, 258, "Per blast", "11,412 › ≈18,500", .62, True)
                    + f'<div class="abs muted" style="left:28px;top:306px;font-size:14px">Last blast here cleared 11,412 pieces.</div>'
                    + f'<div class="abs" style="left:28px;top:350px;width:300px;display:flex;justify-content:space-between;align-items:baseline"><span class="caps coral">NEED $1,150</span><b class="num" style="font-size:26px">$5,400</b></div>'
                    + btn("Buy level 3", 24, 392, 312, "off"))
            rows = "".join(row(r, sel=(i == 1), x=420, y=120 + i * 78, w=560, h=70, show_detail="desc") for i, r in enumerate(ABILITIES))
        left = f'<div class="pl slot own abs" style="left:44px;top:62px;width:360px;height:470px">{insp}</div>'
        return (f'<div class="scrim"></div><div class="pl shell abs" style="left:110px;top:56px;width:1060px;height:600px">'
                f'{tabs}{cash}{left}{rows}{btn("Back", 44, 540, 360, "sec")}</div>')

    def cmp(self, x, y, label, val, frac, nxt=False):
        col = "var(--amber)" if nxt else "var(--teal-l)"
        return (f'<div class="abs" style="left:{x}px;top:{y}px;width:304px">'
                f'<div style="display:flex;justify-content:space-between;font-size:14px"><span class="muted">{label}</span><b class="num" style="color:{col}">{val}</b></div>'
                f'<div style="height:8px;margin-top:5px;background:rgba(0,0,0,.5);border-radius:2px"><div style="width:{int(frac * 100)}%;height:8px;background:{col};border-radius:2px"></div></div></div>')

    def travel(self):
        rows = [("Time", TRAVEL["time"], "best 8:15"), ("Pieces", TRAVEL["pieces"], "100%"), ("Earned", TRAVEL["cash"], ""),
                ("Peak", TRAVEL["best"], ""), ("Shockwaves", TRAVEL["shocks"], "≈68k blasted"), ("Exhibits", TRAVEL["exhibits"], "")]
        body = "".join(f'<div style="display:flex;justify-content:space-between;align-items:baseline;padding:9px 0;border-bottom:1px solid rgba(167,171,173,.18)">'
                       f'<span class="muted">{a}</span><span><b class="num" style="font-size:20px">{b}</b> <span class="muted" style="font-size:12px">{c}</span></span></div>' for a, b, c in rows)
        return (corridor_scene()
                + f'<div class="pl dialog abs" style="left:760px;top:30px;width:490px;height:660px">'
                  f'<div class="caps teal abs" style="left:34px;top:46px">SHIFT REPORT · THE AFTER HOURS</div>'
                  f'<div class="abs" style="left:34px;top:66px;font-size:28px;font-weight:700">Spotless in 7:42</div>'
                  f'<div class="abs" style="left:34px;top:120px">{line_graph(420, 150, label=False)}</div>'
                  f'<div class="abs" style="left:34px;top:288px;width:420px">{body}</div>'
                  f'<div class="abs muted" style="left:34px;top:612px;font-size:13px">Keep walking to enter the Sunrise Ballroom</div></div>')

    def wall(self):
        items = []
        order = [COLLECTIBLES[k] for k in (0, 1, 3, 4, 2)]  # Disco Skate last, under the crosshair
        for i, (nm, art, boost, room, found) in enumerate(order):
            x = 70 + i * 140
            items.append(f'<div class="abs" style="left:{x}px;top:{250 + (i % 2) * 30}px;width:120px;height:140px;display:flex;align-items:flex-end;justify-content:center">'
                         f'{img(art, "", "max-width:110px;max-height:120px")}</div>'
                         f'<div class="abs" style="left:{x}px;top:{394 + (i % 2) * 30}px;width:120px;height:10px;background:linear-gradient(#c89a4b,#8a6326)"></div>')
        card = (f'<div class="pl slot own abs" style="left:880px;top:150px;width:340px;height:330px;padding:26px">'
                f'<div class="caps teal">COLLECTIBLE · KEPT FOREVER</div><div style="font-size:28px;font-weight:700;margin-top:6px">Disco Skate</div>'
                f'<div style="font-size:18px;margin-top:14px">+15 bag slots on every trip</div>'
                f'<div class="muted" style="font-size:14px;margin-top:6px">Found under the DJ riser, The After Hours</div>'
                f'<div style="margin-top:22px;display:flex;gap:8px;align-items:center;font-size:14px">5 of 7 found '
                + "".join(f'<i style="width:12px;height:12px;transform:rotate(45deg);background:{"var(--teal-l)" if k < 5 else "transparent"};border:1.5px solid var(--teal-l)"></i>' for k in range(7))
                + '</div></div>')
        return (wall_backdrop() + "".join(items) + '<i class="wdot" style="left:690px;top:330px"></i>'
                + '<div class="abs" style="left:696px;top:330px;width:184px;height:1px;background:rgba(29,32,34,.7)"></div>' + card
                + '<i class="crosshair" style="left:687px;top:327px;border-color:#1d2022"></i>')

    def rail(self, active):
        items = [("Resume", "play"), ("Settings", "gear"), ("Hotel Lobby", "home"), ("Quit to title", "exit")]
        out = [f'<div class="abs" style="left:0;top:0;width:400px;height:720px;background:linear-gradient(90deg,rgba(13,20,22,.96),rgba(13,20,22,.75))"></div>'
               f'<div class="abs caps teal" style="left:56px;top:150px">THE AFTER HOURS · 74%</div>'
               f'<div class="abs" style="left:56px;top:172px;font-size:34px;font-weight:700">Paused</div>']
        for i, (lbl, ic) in enumerate(items):
            out.append(btn(lbl, 48, 240 + i * 62, 300, ("focus" if lbl == active else "sec"), ic))
        return "".join(out)

    def pause(self):
        return self.rail("Resume")

    def settings(self):
        return (self.rail("Settings") + f'<div class="pl dialog abs" style="left:440px;top:120px;width:780px;height:480px">'
                f'<div class="caps teal abs" style="left:36px;top:46px">SETTINGS</div>' + settings_rows(36, 84, 700, 48) + "</div>")

    def prestige_reveal(self):
        return (self.hud(dict(LOBBY, pct=100, cleaned="520", left="0"), CDS_LOBBY)
                + self.wtag(175, 310, "E", "Guest Book", "new")
                + '<div class="abs" style="left:130px;top:285px;width:90px;height:50px;border-radius:50%;background:radial-gradient(closest-side,rgba(241,178,60,.75),transparent)"></div>'
                + '<div class="stamp abs" style="left:592px;top:120px;color:var(--amber);border-color:var(--amber);background:rgba(21,23,25,.8);transform:rotate(-12deg) scale(1.3)">'
                  '<span style="font-size:22px">1M</span><span style="font-size:9px;letter-spacing:.12em">PIECES</span></div>'
                + '<div class="abs" style="left:0;right:0;top:268px;text-align:center;font-size:16px;font-weight:600;text-shadow:0 1px 3px #000">The Guest Book has a page for you.</div>')

    def book(self, right):
        stamps = []
        for i, m in enumerate(MILESTONES):
            got = i < 3
            col = "#0b7a70" if got else "rgba(29,32,34,.2)"
            stamps.append(f'<div class="stamp" style="left:{40 + (i % 4) * 100}px;top:{110 + (i // 4) * 120}px;color:{col};border-color:{col};transform:rotate({-14 + i * 5}deg) scale(.78)">'
                          f'<span style="font-size:22px">{m}</span><span style="font-size:9px;letter-spacing:.12em">{"BANKED" if got else "PIECES"}</span></div>')
        left = (f'<div class="abs" style="left:40px;top:40px;font-size:13px;letter-spacing:.2em;font-weight:700;color:#0b7a70">GUEST BOOK</div>'
                f'<div class="abs" style="left:40px;top:60px;font-size:26px;font-weight:700">5,031,880 pieces</div>' + "".join(stamps)
                + '<div class="abs" style="left:40px;top:370px;font-size:14px;color:#4a4f52;width:400px">Each stamp is a point. Next stamp at 10,000,000.</div>')
        return f'<div class="book abs" style="left:110px;top:80px;width:1060px;height:560px">{left}<div class="abs" style="left:560px;top:40px;width:460px;height:490px">{right}</div></div>'

    def perks(self):
        out = ['<div style="font-size:13px;letter-spacing:.2em;font-weight:700;color:#0b7a70">SIGN FOR 3 PERKS</div>']
        for br, pid, nm, eff, ch in PERKS:
            box = '<span style="width:20px;height:20px;border:2px solid #1d2022;display:inline-flex;align-items:center;justify-content:center">' + (
                '<svg viewBox="0 0 32 32" width="18" height="18" style="stroke:#0b7a70;stroke-width:4;fill:none"><use href="#i-check"/></svg>' if ch else "") + "</span>"
            out.append(f'<div style="display:flex;gap:14px;align-items:center;padding:11px 0;border-bottom:1px solid rgba(29,32,34,.18)">{box}'
                       f'<div><b style="font-size:18px">{nm}</b> <span style="font-size:12px;color:#4a4f52">{br}</span><div style="font-size:14px;color:#4a4f52">{eff}</div></div></div>')
        right = "".join(out) + '<div style="margin-top:22px;display:flex;gap:12px"><div class="pl btn sec" style="width:150px">Close</div><div class="pl btn focus" style="width:240px">Sign out…</div></div>'
        return self.book(right)

    def confirm(self):
        keep = "".join(f'<li>{k}</li>' for k in KEEP)
        reset = "".join(f'<li>{k}</li>' for k in RESET)
        right = (f'<div style="font-size:13px;letter-spacing:.2em;font-weight:700;color:#ec7448">SIGN OUT</div>'
                 f'<div style="font-size:26px;font-weight:700;margin-top:4px">Start again at the Hotel Lobby</div>'
                 f'<div style="margin-top:14px;font-weight:700;color:#0b7a70">Kept</div><ul style="margin:4px 0 0 18px;line-height:1.45">{keep}</ul>'
                 f'<div style="margin-top:12px;font-weight:700;color:#ec7448">Starts over</div><ul style="margin:4px 0 0 18px;line-height:1.45">{reset}</ul>'
                 f'<div style="margin-top:26px;border-bottom:2px solid #1d2022;width:360px;height:44px;font-size:21px;font-style:italic;color:#0b3d3c;font-family:Georgia,serif">Big Tipper, Marathon, Short Fuse</div>'
                 f'<div style="margin-top:18px;display:flex;gap:12px"><div class="pl btn sec" style="width:150px">Not yet</div><div class="pl btn focus" style="width:240px">Hold E to sign</div></div>')
        return self.book(right)


# =============================================================== C · In-World
class InWorld(Option):
    id, slug, name = "C", "in-world", "In-World"
    pitch = ("Everything that can live in the hotel does. The Supplies menu is the station's own mounted terminal; "
             "the three cooldowns are lamps on the vac's dashboard; doors and pedestals carry their own lit plaques, so "
             "almost nothing floats on screen. Prestige is a renovation blueprint that appears on the lobby wall.")
    bullets = ["Shop: original rows inside a terminal mounted on the cleanup station",
               "Cooldowns: three lamps on the vac dashboard, bottom right; bag is the vac's window",
               "Prompts: printed on the object (door plaque, pedestal plate) and lit on approach",
               "Travel: split-flap departure board in the doorway",
               "Pause: an ivory room key card",
               "Prestige: Renovation blueprint pinned in the lobby"]
    css = """
.vac{position:absolute;left:930px;top:470px;width:420px;height:260px;border-radius:120px 60px 0 0;background:linear-gradient(160deg,#f4ead9,#d9c9ae);
 box-shadow:inset -20px -10px 40px rgba(0,0,0,.25),0 -6px 20px rgba(0,0,0,.4);transform:rotate(-6deg)}
.vac .stripe{position:absolute;left:0;right:0;top:70px;height:12px;background:#ec7448}
.vac .dash{position:absolute;left:60px;top:104px;width:230px;height:84px;border-radius:12px;background:#151719;box-shadow:inset 0 0 0 3px #a7abad,inset 0 0 20px rgba(67,209,193,.15)}
.lampc{position:absolute;top:14px;width:56px;height:56px;border-radius:50%;background:#0d1416;box-shadow:inset 0 0 0 2px #4a4f52;display:flex;align-items:center;justify-content:center}
.lampc.ready{box-shadow:inset 0 0 0 2px #43d1c1,0 0 14px rgba(67,209,193,.7)}
.term{position:absolute;transform:perspective(1800px) rotateX(6deg) rotateY(-7deg);transform-origin:50% 100%}
.flap{display:inline-flex;gap:3px}.flap i{font-style:normal;width:24px;height:36px;background:linear-gradient(#26292b 50%,#1b1d1f 50%);color:#f1d18a;font-weight:700;font-size:24px;
 display:flex;align-items:center;justify-content:center;border-radius:2px;box-shadow:inset 0 -1px 0 #000}
.bp{position:absolute;background:#0f4643;background-image:linear-gradient(rgba(239,228,212,.08) 1px,transparent 1px),linear-gradient(90deg,rgba(239,228,212,.08) 1px,transparent 1px);
 background-size:24px 24px;border:3px solid #efe4d4;box-shadow:0 0 0 6px #c89a4b,0 30px 50px rgba(0,0,0,.6)}
.key{position:absolute;background:linear-gradient(135deg,#f4ead9,#e1d0b6);color:var(--ink);border-radius:18px;box-shadow:0 30px 60px rgba(0,0,0,.6),inset 0 0 0 2px #c89a4b}
"""

    def vac(self, d, cds, screen=""):
        lamps = []
        for i, (k, nm, ic, st, secs, p) in enumerate(cds):
            x = 12 + i * 72
            inner = svg("lock", "ic", "width:16px;height:16px;opacity:.3") if st == "empty" else svg(ic, "ic", "width:26px;height:26px")
            if st == "cool":
                inner += f'<span class="cd" style="--p:{p}"></span><span class="cdnum" style="font-size:16px">{secs}</span>'
            lamps.append(f'<div class="lampc {"ready" if st == "ready" else ""}" style="left:{x}px">{inner}</div>')
        window = (f'<div class="abs" style="left:310px;top:96px;width:36px;height:110px;border-radius:8px;background:#151719;box-shadow:inset 0 0 0 2px #a7abad;overflow:hidden">'
                  f'<div class="abs" style="left:4px;right:4px;bottom:4px;height:{int(d["bagfrac"] * 100)}px;border-radius:4px;background:linear-gradient(#f1b23c,#43d1c1)"></div></div>')
        scr = f'<div class="abs num" style="left:64px;top:-38px;font-size:15px;font-weight:700;color:var(--teal-l)">{screen}</div>' if screen else ""
        return f'<div class="vac"><div class="stripe"></div><div class="dash">{"".join(lamps)}</div>{window}{scr}</div>'

    def hud(self, d, cds, stamina=None):
        top = (f'<div class="pl readout abs num" style="left:590px;top:16px;width:100px;height:30px;display:flex;align-items:center;justify-content:center;font-weight:700">{d["pct"]}%</div>'
               f'<div class="pl readout abs num" style="left:1130px;top:16px;width:130px;height:30px;display:flex;align-items:center;justify-content:center;font-weight:700">{d["cash"]}</div>')
        breath = ""
        if stamina is not None:
            breath = '<div class="abs" style="inset:0;box-shadow:inset 0 0 120px rgba(241,178,60,.22);pointer-events:none"></div>'
        return top + breath + self.vac(d, cds)

    def find_overlay(self):
        return ""

    def shock_overlay(self):
        return ('<div class="abs num" style="left:1000px;top:520px;padding:2px 12px;background:#151719;border-radius:6px;box-shadow:inset 0 0 0 2px #a7abad;'
                'transform:rotate(-6deg);font-size:24px;font-weight:800;color:var(--teal-l);text-shadow:0 0 10px rgba(67,209,193,.8)">−11,412</div>')

    def gallery_overlay(self):
        return ('<div class="abs" style="left:596px;top:506px;padding:2px 10px;background:#43d1c1;color:#1d2022;font-weight:800;font-size:14px;letter-spacing:.1em;'
                'box-shadow:0 0 16px rgba(67,209,193,.9);border-radius:2px">E · PLACE</div>')

    def door_overlay(self):
        return ('<div class="abs" style="left:553px;top:92px;width:174px;height:30px;background:#151719;border:2px solid #c89a4b;display:flex;align-items:center;'
                'justify-content:space-around;font-weight:700;font-size:13px;color:#43d1c1;text-shadow:0 0 6px rgba(67,209,193,.8)">'
                '<span>100%</span><span>•</span><span>3/3</span></div>'
                '<div class="abs" style="left:588px;top:612px;padding:2px 12px;background:#f1d18a;color:#1d2022;font-weight:800;font-size:14px;letter-spacing:.14em;'
                'box-shadow:0 0 18px rgba(241,178,60,.8)">E · ENTER</div>')

    def shop(self, tab):
        sup = tab == "supplies"
        tabs = "".join(f'<div class="pl stat abs" style="left:{60 + i * 230}px;top:-40px;width:220px;height:52px;display:flex;align-items:center;justify-content:center;'
                       f'color:var(--ink);font-weight:700;font-size:16px;{"" if (i == 0) == sup else "filter:brightness(.6)"}">{t}</div>'
                       for i, t in enumerate(["SUPPLIES", "UNLOCK ABILITIES"]))
        cash = (f'<div class="abs" style="right:92px;top:12px;display:flex;align-items:baseline;gap:10px;color:var(--ink)"><span class="caps" style="font-size:11px;color:var(--ink-muted)">CASH ON HAND</span>'
                f'<b class="num" style="font-size:20px">{CASH_AFTER}</b></div>')
        if sup:
            rows = "".join(row(r, sel=r.get("bought"), x=40, y=60 + i * 64, w=700, h=62, flash=r.get("bought")) for i, r in enumerate(SUPPLIES))
            h = 540
        else:
            rows = "".join(row(r, sel=(i == 1), x=40, y=60 + i * 76, w=700, h=70) for i, r in enumerate(ABILITIES))
            h = 400
        counter = ('<div class="abs" style="left:0;top:600px;width:1280px;height:120px;background:linear-gradient(#c8873f,#8a5a26);border-top:6px solid #f1d18a"></div>'
                   '<div class="abs" style="left:0;top:560px;width:1280px;height:40px;background:linear-gradient(#0f5c57,#0b3d3c)"></div>')
        vac = img("item_vac", "abs", "left:30px;top:380px;width:250px;transform:scaleX(-1)")
        return ('<div class="scrim light"></div>' + counter + vac
                + f'<div class="term" style="left:290px;top:{560 - h}px;width:820px;height:{h}px"><div class="pl shell abs" style="inset:0">'
                  f'<div class="abs" style="left:70px;top:11px;font-size:19px;font-weight:600;color:var(--ink)">Cleanup Station</div>{cash}{tabs}{rows}</div></div>'
                + '<div class="abs muted" style="left:0;right:0;top:686px;text-align:center;font-size:14px;color:#1d2022">Step back to close</div>'
                + '<div class="pl delta abs num" style="left:960px;top:40px;height:28px;padding:0 16px;display:flex;align-items:center;font-weight:700;color:var(--amber)">' + SPENT + '</div>')

    def travel(self):
        def flap(text):
            return '<span class="flap">' + "".join(f"<i>{c if c != ' ' else '&nbsp;'}</i>" for c in text) + "</span>"
        rows = [("TIME", "7:42", "BEST 8:15"), ("PIECES", "60,000", "100%"), ("EARNED", "$6,240", ""), ("SHOCKWAVES", "9", ""), ("EXHIBITS", "3/3", "")]
        bars = bar_graph(560, 110, "#f1d18a", "#43d1c1")
        body = "".join(f'<div style="display:flex;align-items:center;gap:16px;margin-top:8px"><span style="width:150px;font-size:14px;letter-spacing:.16em;color:#f1d18a">{a}</span>{flap(b)}'
                       f'<span class="muted" style="font-size:13px">{c}</span></div>' for a, b, c in rows)
        return (corridor_scene()
                + f'<div class="abs" style="left:270px;top:40px;width:740px;height:640px;background:#111314;border:6px solid #c89a4b;border-radius:6px;padding:26px 30px;box-shadow:0 30px 60px rgba(0,0,0,.7)">'
                  f'<div style="display:flex;justify-content:space-between;align-items:center"><span style="letter-spacing:.24em;font-weight:700;color:#f1d18a">DEPARTURES</span>'
                  f'<span class="muted" style="font-size:13px">Platform 02</span></div>'
                  f'<div style="margin-top:14px">{flap("THE AFTER HOURS")}</div><div style="margin:8px 0 4px;color:#f1d18a">↓</div><div>{flap("SUNRISE BALLROOM")}</div>'
                  f'<div style="margin-top:18px">{bars}</div><div class="muted" style="font-size:12px;margin-top:2px">pieces every 30 s · <span class="teal">■</span> peak · <span class="coral">◆</span> shockwave</div>'
                  f'{body}</div>')

    def wall(self):
        items = []
        for i, (nm, art, boost, room, found) in enumerate(COLLECTIBLES):
            x = 40 + i * 176
            body = img(art, "", "max-width:120px;max-height:120px") if found else '<div style="width:80px;height:100px;border-radius:40px 40px 8px 8px;border:3px dashed rgba(29,32,34,.3)"></div>'
            items.append(f'<div class="abs" style="left:{x}px;top:200px;width:160px;display:flex;flex-direction:column;align-items:center">'
                         f'<div style="height:140px;display:flex;align-items:flex-end">{body}</div><div style="width:160px;height:14px;background:linear-gradient(#c89a4b,#8a6326)"></div>'
                         f'<div style="margin-top:12px;width:150px;padding:6px 6px;background:linear-gradient(#f1d18a,#c89a4b);color:#1d2022;text-align:center;border-radius:2px;'
                         f'box-shadow:0 2px 0 #8a6326{",0 0 18px rgba(241,178,60,.9)" if nm == "Disco Skate" else ""}">'
                         f'<b style="font-size:13px;letter-spacing:.06em">{nm.upper() if found else "—"}</b><div style="font-size:11px;line-height:1.2;margin-top:2px">{boost}</div></div></div>')
        return wall_backdrop() + "".join(items) + '<i class="crosshair" style="left:477px;top:320px;border-color:#1d2022"></i>' + self.vac(LOBBY, CDS_LOBBY)

    def keycard(self, inner, w=560, h=440):
        return (f'<div class="key" style="left:{640 - w // 2}px;top:{360 - h // 2}px;width:{w}px;height:{h}px">'
                f'<div class="abs" style="left:0;top:0;width:{w}px;height:64px;background:linear-gradient(#12514e,#0b3d3c);border-radius:18px 18px 0 0;border-bottom:4px solid #c89a4b"></div>'
                f'<div class="abs" style="left:28px;top:18px;color:#f1d18a;letter-spacing:.3em;font-weight:700">CONFETTI AFTERPARTY</div>'
                f'<div class="abs" style="right:28px;top:22px;width:40px;height:26px;border-radius:4px;background:linear-gradient(135deg,#f1d18a,#c89a4b)"></div>{inner}</div>')

    def pause(self):
        inner = ('<div class="abs" style="left:28px;top:84px;font-size:13px;letter-spacing:.2em;color:#4a4f52;font-weight:700">ROOM 02 · 74% · EXHIBITS 2/3</div>'
                 '<div class="abs" style="left:28px;top:104px;font-size:34px;font-weight:700">The After Hours</div>'
                 + btn("Resume", 28, 170, 504, "focus") + btn("Settings", 28, 228, 504, "sec") + btn("Hotel Lobby", 28, 286, 504, "sec") + btn("Quit to title", 28, 344, 504, "sec"))
        return self.keycard(inner)

    def settings(self):
        inner = ('<div class="abs" style="left:28px;top:84px;font-size:13px;letter-spacing:.2em;color:#4a4f52;font-weight:700">SETTINGS · BACK OF THE CARD</div>'
                 f'<div class="abs" style="left:28px;top:110px;width:660px;height:430px;background:#1d2022;border-radius:10px;color:var(--ivory)">{settings_rows(24, 22, 612, 48)}</div>')
        return self.keycard(inner, 716, 580)

    def blueprint(self, inner, x=170, y=50, w=940, h=620):
        return f'<div class="bp" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px">{inner}</div>'

    def prestige_reveal(self):
        bp = self.blueprint('<div class="abs" style="left:14px;top:10px;font-size:10px;letter-spacing:.2em;color:#efe4d4">RENOVATION</div>'
                            '<div class="abs" style="left:14px;top:30px;width:120px;height:60px;border:1.5px solid #efe4d4"></div>', 1405 * 1280 / 1672, 252, 150, 110)
        return (bp + '<div class="abs" style="left:1060px;top:236px;width:200px;height:150px;border-radius:50%;background:radial-gradient(closest-side,rgba(241,178,60,.4),transparent)"></div>'
                + '<div class="abs" style="left:1078px;top:370px;padding:2px 10px;background:#f1d18a;color:#1d2022;font-weight:800;font-size:13px;letter-spacing:.12em;box-shadow:0 0 14px rgba(241,178,60,.8)">NEW · E</div>'
                + self.hud(dict(LOBBY, pct=100, cleaned="520", left="0"), CDS_LOBBY)
                + '<div class="sub" style="bottom:auto;top:90px"><b>Cleaner</b>A million pieces. Someone pinned plans for the place on the wall.</div>')

    def perks(self):
        out = ['<div class="abs" style="left:30px;top:22px;letter-spacing:.3em;font-weight:700;color:#efe4d4">RENOVATION PLANS</div>',
               '<div class="abs" style="left:30px;top:46px;font-size:28px;font-weight:700">Approve three permits</div>']
        for i, m in enumerate(MILESTONES):
            got = i < 3
            out.append(f'<div class="abs" style="left:{30 + i * 108}px;top:100px;width:98px;height:34px;border:1.5px {"solid" if got else "dashed"} rgba(239,228,212,{1 if got else .4});'
                       f'display:flex;align-items:center;justify-content:center;font-weight:700;color:{"#f1d18a" if got else "rgba(239,228,212,.5)"}">{m}{" ✓" if got else ""}</div>')
        for i, (br, pid, nm, eff, ch) in enumerate(PERKS):
            x, y = 30 + (i // 2) * 300, 170 + (i % 2) * 190
            stamp = ('<div class="abs" style="right:12px;top:12px;padding:2px 8px;border:2px solid #f1b23c;color:#f1b23c;font-weight:800;font-size:12px;letter-spacing:.14em;transform:rotate(-8deg)">APPROVED</div>' if ch else "")
            out.append(f'<div class="abs" style="left:{x}px;top:{y}px;width:280px;height:170px;border:1.5px solid rgba(239,228,212,{.95 if ch else .45});padding:16px;background:{"rgba(67,209,193,.12)" if ch else "transparent"}">'
                       f'<div style="font-size:11px;letter-spacing:.2em;color:#43d1c1">{br.upper()} WING</div><div style="font-size:22px;font-weight:700;margin-top:4px">{nm}</div>'
                       f'<div style="font-size:14px;margin-top:6px;color:rgba(239,228,212,.8)">{eff}</div>{stamp}</div>')
        out.append(btn("Leave the plans", 30, 560, 260, "sec") + btn("Start renovation…", 620, 560, 290, "focus"))
        return self.blueprint("".join(out))

    def confirm(self):
        keep = "".join(f'<li>{k}</li>' for k in KEEP)
        reset = "".join(f'<li>{k}</li>' for k in RESET)
        inner = ('<div class="abs" style="left:30px;top:22px;letter-spacing:.3em;font-weight:700;color:#efe4d4">RENOVATION</div>'
                 '<div class="abs" style="left:30px;top:46px;font-size:30px;font-weight:700">Close the hotel for renovation?</div>'
                 '<div class="abs" style="left:30px;top:94px;font-size:16px;color:rgba(239,228,212,.85)">You reopen in the Hotel Lobby with Big Tipper, Marathon and Short Fuse built in.</div>'
                 f'<div class="abs" style="left:30px;top:150px;width:380px;border:1.5px solid #43d1c1;padding:16px"><div class="caps teal">STAYS IN THE BUILDING</div><ul style="margin:8px 0 0 18px;line-height:1.7">{keep}</ul></div>'
                 f'<div class="abs" style="left:440px;top:150px;width:340px;border:1.5px dashed #ec7448;padding:16px"><div class="caps coral">TORN OUT</div><ul style="margin:8px 0 0 18px;line-height:1.7">{reset}</ul></div>'
                 + btn("Not yet", 30, 420, 220, "sec") + btn("Hold E · Renovate", 440, 420, 340, "focus"))
        return self.blueprint(inner, 230, 110, 820, 500)


# =============================================================== D · Catalogue
class Catalogue(Option):
    id, slug, name = "D", "catalogue", "Catalogue"
    pitch = ("Everything at once, nothing hidden behind scrolling. The Supplies shell grows side tabs and a two-column grid "
             "of the same rows, so vac, movement and abilities each fit on one page. The HUD is a tidy action bar; prompts sit "
             "right under the crosshair. Prestige is the hotel elevator: each milestone lights a floor.")
    bullets = ["Shop: side tabs (Supplies / Unlock Abilities), two-column row grid, loadout strip",
               "Cooldowns: three square sockets in a bar, draining fill and keycap below",
               "Prompts: micro chip directly under the crosshair",
               "Travel: full-width pieces-per-30 s bars with best-run splits",
               "Pause: centred column with three run chips",
               "Prestige: elevator panel, 1M–1B floors, perks as floor buttons"]
    css = """
.sock{position:absolute;width:62px;height:62px;display:flex;align-items:center;justify-content:center;overflow:hidden;border-radius:8px}
.sock .drain{position:absolute;left:4px;right:4px;top:4px;background:rgba(8,12,13,.78);border-radius:6px}
.xchip{position:absolute;left:0;right:0;top:384px;display:flex;justify-content:center}
.xchip>div{display:flex;align-items:center;gap:8px;padding:3px 10px 3px 4px;background:rgba(21,23,25,.8);border-radius:3px;font-size:14px;font-weight:600}
.elev{position:absolute;background:linear-gradient(90deg,#8a6326,#f1d18a 30%,#c89a4b 70%,#8a6326);border-radius:10px;box-shadow:0 30px 60px rgba(0,0,0,.6)}
.fb{width:64px;height:64px;border-radius:50%;background:radial-gradient(circle at 40% 35%,#3a3d40,#151719);box-shadow:0 0 0 3px #8a6326,inset 0 -3px 6px rgba(0,0,0,.6);
 display:flex;align-items:center;justify-content:center;font-weight:800;font-size:15px;color:rgba(239,228,212,.45)}
.fb.lit{color:#f1b23c;box-shadow:0 0 0 3px #f1d18a,0 0 18px rgba(241,178,60,.8),inset 0 -3px 6px rgba(0,0,0,.6)}
"""

    def bar(self, cds, x=1042, y=612):
        out = []
        for i, (k, nm, ic, st, secs, p) in enumerate(cds):
            sx = x + i * 74
            inner = svg("lock", "ic", "width:18px;height:18px;opacity:.3") if st == "empty" else svg(ic, "ic", "width:28px;height:28px")
            if st == "cool":
                inner += f'<span class="drain" style="height:{int(54 * p)}px"></span><span class="cdnum">{secs}</span>'
            out.append(f'<div class="pl slot{" own" if st == "ready" else ""} sock" style="left:{sx}px;top:{y}px">{inner}</div>')
            if st != "empty":
                out.append(f'<div class="abs" style="left:{sx + 19}px;top:{y + 66}px">{keyc(k, True)}</div>')
        return "".join(out)

    def hud(self, d, cds, stamina=None):
        top = (f'<div class="pl objective abs" style="left:420px;top:16px;width:440px;height:44px;padding-left:46px">'
               f'<span class="abs" style="left:46px;top:6px;font-size:16px;font-weight:600">{d["room"]}</span>'
               f'<span class="abs num" style="right:20px;top:6px;font-size:16px;font-weight:700">{d["pct"]}%</span>'
               f'<span class="meter" style="left:46px;top:29px;width:372px;height:5px"><i style="width:{d["pct"]}%"></i></span></div>')
        st = ""
        if stamina is not None:
            st = (f'<span class="meter" style="left:610px;top:376px;width:60px;height:4px"><i style="width:{int(stamina * 100)}%;filter:hue-rotate(-120deg) saturate(1.6)"></i></span>')
        return top + self.cash_plate(1046, 18, d["cash"]) + st + self.bag_plate(18, 644, d) + self.bar(cds)

    def chip(self, key, text):
        return f'<div class="xchip"><div>{keyc(key, True)}{text}</div></div>'

    def find_overlay(self):
        return f'<div class="xchip"><div style="padding-left:10px"><span class="teal">{LOBBY["left"]}</span>&nbsp;left</div></div>'

    def shock_overlay(self):
        return ('<div class="xchip" style="top:384px"><div style="padding:4px 12px;font-size:20px" class="num">−11,412</div></div>'
                '<div class="pl delta abs num" style="right:20px;top:64px;height:28px;padding:0 16px;display:flex;align-items:center;font-weight:700;color:var(--amber)">+$1,141</div>')

    def gallery_overlay(self):
        return self.chip("E", "Place exhibit C")

    def door_overlay(self):
        return self.chip("E", 'Sunrise Ballroom <span class="teal" style="margin-left:6px">100% · 3/3</span>')

    def shop(self, tab):
        sup = tab == "supplies"
        side = (f'<div class="pl slot own abs" style="left:40px;top:62px;width:220px;height:240px;display:flex;flex-direction:column;align-items:center">'
                f'{img("item_vac", "", "width:150px;margin-top:20px")}<b style="font-size:19px;margin-top:10px">Lobby Vac</b>'
                f'<span class="teal" style="font-size:13px">1,732 per pulse</span></div>')
        tabs = (btn("Supplies", 40, 324, 220, "" if sup else "sec") + btn("Unlock Abilities", 40, 382, 220, "sec" if sup else ""))
        cash = (f'<div class="abs" style="right:92px;top:12px;display:flex;align-items:baseline;gap:10px;color:var(--ink)"><span class="caps" style="font-size:11px;color:var(--ink-muted)">CASH ON HAND</span>'
                f'<b class="num" style="font-size:20px">{CASH_AFTER}</b></div>'
                f'<div class="pl delta abs num" style="right:86px;top:44px;height:28px;padding:0 16px;display:flex;align-items:center;font-weight:700;color:var(--amber)">{SPENT}</div>')
        if sup:
            groups = [("VAC", SUPPLIES[:5]), ("MOVEMENT", SUPPLIES[5:])]
            cells, i = [], 0
            cells.append('<div class="caps teal abs" style="left:290px;top:66px">VAC</div><div class="caps teal abs" style="left:290px;top:374px">MOVEMENT</div>')
            for k, r in enumerate(SUPPLIES):
                if k < 5:
                    x, y = 284 + (k % 2) * 446, 86 + (k // 2) * 94
                    if k == 4:
                        x, y = 284, 274
                else:
                    x, y = 284 + (k - 5) * 446, 396
                cells.append(row(r, sel=r.get("bought"), x=x, y=y, w=440, h=86, flash=r.get("bought")))
            grid = "".join(cells)
            loadout = ""
        else:
            grid = ('<div class="caps teal abs" style="left:290px;top:66px">UTILITY</div>' + row(ABILITIES[0], x=284, y=86, w=886, h=74)
                    + '<div class="caps teal abs" style="left:290px;top:174px">ACTIVE · ONE SOCKET EACH</div>'
                    + row(ABILITIES[1], sel=True, x=284, y=194, w=440, h=86, show_detail="short") + row(ABILITIES[2], x=730, y=194, w=440, h=86, show_detail="short")
                    + row(ABILITIES[3], x=284, y=290, w=440, h=86, show_detail="short"))
            loadout = (f'<div class="abs" style="left:730px;top:286px;width:440px;height:100px;border:1px dashed rgba(167,171,173,.35);border-radius:6px">'
                       f'<span class="caps muted abs" style="left:14px;top:8px;font-size:10px">YOUR BAR</span>{self.bar(CDS_LOBBY, 150, 6)}</div>')
        return (f'<div class="scrim"></div><div class="pl shell abs" style="left:30px;top:90px;width:1220px;height:500px">'
                f'<div class="abs" style="left:70px;top:11px;font-size:19px;font-weight:600;color:var(--ink)">Supplies</div>{cash}{side}{tabs}{grid}{loadout}'
                f'{btn("Back", 40, 440, 220, "sec")}</div>')

    def travel(self):
        splits = "".join(f'<div style="display:flex;justify-content:space-between;padding:6px 0;border-bottom:1px solid rgba(167,171,173,.16)"><span class="muted">{a}</span><b class="num">{b}</b>'
                         f'<span class="num" style="width:70px;text-align:right;color:{c}">{dlt}</span></div>'
                         for a, b, dlt, c in [("50%", "3:06", "−0:21", "var(--teal-l)"), ("90%", "5:58", "−0:30", "var(--teal-l)"), ("100%", "7:42", "−0:33", "var(--teal-l)")])
        chips = "".join(f'<div class="pl stat" style="width:180px;height:62px;text-align:center;color:var(--ink)"><div class="num" style="font-size:22px;font-weight:700;margin-top:6px">{v}</div>'
                        f'<div class="caps" style="font-size:10px;color:var(--ink-muted)">{c}</div></div>'
                        for v, c in [(TRAVEL["pieces"], "PIECES"), (TRAVEL["cash"], "EARNED"), (TRAVEL["shocks"], "SHOCKWAVES"), (TRAVEL["exhibits"], "EXHIBITS")])
        return (corridor_scene() + '<div class="scrim"></div>'
                + f'<div class="pl dialog abs" style="left:60px;top:60px;width:1160px;height:600px">'
                  f'<div class="caps teal abs" style="left:40px;top:46px">THE AFTER HOURS → SUNRISE BALLROOM</div>'
                  f'<div class="abs" style="left:40px;top:66px;font-size:34px;font-weight:700">7:42 · <span class="teal">new best by 0:33</span></div>'
                  f'<div class="abs" style="left:40px;top:136px">{bar_graph(720, 220)}</div>'
                  f'<div class="abs muted" style="left:40px;top:364px;font-size:12px">pieces every 30 s · <span class="amber">■</span> peak 6,900 · <span class="coral">◆</span> shockwave</div>'
                  f'<div class="abs" style="left:800px;top:136px;width:320px"><div class="caps muted" style="font-size:11px">SPLITS VS BEST</div>{splits}</div>'
                  f'<div class="abs" style="left:40px;top:404px;display:flex;gap:16px">{chips}</div>'
                  + btn("Continue", 880, 504, 240, "focus") + "</div>")

    def wall(self):
        items = []
        for i, (nm, art, boost, room, found) in enumerate(COLLECTIBLES):
            x = 50 + (i % 4) * 300
            y = 100 if i < 4 else 300
            body = img(art, "", "max-width:110px;max-height:110px") if found else '<div style="width:70px;height:90px;border-radius:35px 35px 8px 8px;background:rgba(29,32,34,.25)"></div>'
            items.append(f'<div class="abs" style="left:{x}px;top:{y}px;width:200px;display:flex;flex-direction:column;align-items:center">'
                         f'<div style="height:120px;display:flex;align-items:flex-end">{body}</div><div style="width:200px;height:12px;background:linear-gradient(#c89a4b,#8a6326)"></div></div>')
        card = (f'<div class="pl dialog abs" style="left:330px;top:470px;width:620px;height:150px">'
                f'<div class="abs" style="left:30px;top:40px">{img("item_skate", "", "width:70px")}</div>'
                f'<div class="caps teal abs" style="left:120px;top:44px">KEPT FOREVER · 5 / 7 FOUND</div>'
                f'<div class="abs" style="left:120px;top:62px;font-size:24px;font-weight:700">Disco Skate</div>'
                f'<div class="abs" style="left:120px;top:96px;font-size:16px">+15 bag slots on every trip <span class="muted">· The After Hours</span></div></div>')
        return wall_backdrop() + "".join(items) + '<i class="crosshair" style="left:747px;top:170px;border-color:#1d2022"></i>' + card

    def pause(self):
        chips = "".join(f'<div class="pl readout" style="width:118px;height:30px;display:flex;align-items:center;justify-content:center;font-size:14px;font-weight:600">{c}</div>'
                        for c in ["74% clean", "Exhibits 2/3", "4:51"])
        return (f'<div class="abs" style="left:0;right:0;top:140px;text-align:center"><div class="caps teal">THE AFTER HOURS</div><div style="font-size:40px;font-weight:700">Paused</div></div>'
                f'<div class="abs" style="left:0;right:0;top:220px;display:flex;justify-content:center;gap:10px">{chips}</div>'
                + btn("Resume", 490, 290, 300, "focus") + btn("Settings", 490, 350, 300, "sec") + btn("Hotel Lobby", 490, 410, 300, "sec") + btn("Quit to title", 490, 470, 300, "sec"))

    def settings(self):
        tabs = btn("Sound", 160, 96, 220, "") + btn("Controls", 394, 96, 220, "sec") + btn("Video", 628, 96, 220, "sec") + btn("Subtitles", 862, 96, 220, "sec")
        return (tabs + f'<div class="pl dialog abs" style="left:160px;top:170px;width:922px;height:330px">'
                + settings_rows(40, 60, 840, 56, SETTINGS[:3] + [("Footsteps", "s", .7)]) + "</div>" + btn("Back", 160, 530, 220, "sec"))

    def elevator(self, inner, x=200, y=40, w=880, h=640):
        return f'<div class="elev" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px"><div class="abs" style="inset:14px;background:#1d2022;border-radius:6px">{inner}</div></div>'

    def floors(self, x, y, lit=3):
        cells = "".join(f'<div class="fb{" lit" if k < lit else ""}">{m}</div>' for k, m in enumerate(MILESTONES))
        return f'<div class="abs" style="left:{x}px;top:{y}px;width:156px;display:flex;flex-wrap:wrap-reverse;gap:14px 20px">{cells}</div>'

    def prestige_reveal(self):
        ind = ('<div class="abs" style="left:540px;top:90px;width:200px;height:110px;background:linear-gradient(#f1d18a,#8a6326);border-radius:100px 100px 6px 6px;padding:10px">'
               '<div style="width:180px;height:90px;border-radius:90px 90px 4px 4px;background:#1d2022;display:flex;align-items:flex-end;justify-content:center;padding-bottom:10px">'
               '<span class="num" style="font-size:30px;font-weight:800;color:#f1b23c;text-shadow:0 0 10px rgba(241,178,60,.8)">1M</span></div></div>'
               '<div class="abs" style="left:0;right:0;top:212px;text-align:center;font-size:20px;font-weight:700;text-shadow:0 2px 4px #000">Ding. The service elevator now stops at 1M.</div>'
               '<div class="abs muted" style="left:0;right:0;top:240px;text-align:center;font-size:14px;text-shadow:0 1px 3px #000">It waits by the front desk. Ride it whenever you like.</div>')
        return self.hud(dict(LOBBY, pct=100, cleaned="520", left="0"), CDS_LOBBY) + ind

    def perks(self):
        cells = []
        for i, (br, pid, nm, eff, ch) in enumerate(PERKS):
            x, y = 250 + (i % 2) * 300, 120 + (i // 2) * 140
            cells.append(f'<div class="abs" style="left:{x}px;top:{y}px;width:284px;height:124px;border-radius:8px;padding:14px 16px;background:{"rgba(241,178,60,.14)" if ch else "rgba(0,0,0,.25)"};'
                         f'box-shadow:inset 0 0 0 2px {"#f1b23c" if ch else "rgba(167,171,173,.3)"}"><div class="caps {"amber" if ch else "muted"}" style="font-size:10px">{br}</div>'
                         f'<b style="font-size:19px">{nm}</b><div class="muted" style="font-size:14px;margin-top:4px">{eff}</div></div>')
        inner = (self.floors(40, 90)
                 + '<div class="caps amber abs" style="left:40px;top:24px">SERVICE ELEVATOR</div><div class="abs" style="left:40px;top:44px;font-size:22px;font-weight:700">3 floors lit</div>'
                 + '<div class="abs" style="left:250px;top:44px;font-size:26px;font-weight:700">Press three perk buttons</div>' + "".join(cells)
                 + '<div class="abs muted" style="left:40px;top:470px;width:160px;font-size:13px">Next floor at 10M lifetime pieces</div>'
                 + btn("Step out", 250, 548, 240, "sec") + btn("Ride down…", 600, 548, 240, "focus"))
        return self.elevator(inner)

    def confirm(self):
        keep = "".join(f'<li>{k}</li>' for k in KEEP)
        reset = "".join(f'<li>{k}</li>' for k in RESET)
        doors = ('<div class="abs" style="left:0;top:0;width:426px;height:612px;background:linear-gradient(90deg,#8a6326,#d6b06a 60%,#8a6326);border-right:2px solid #1d2022"></div>'
                 '<div class="abs" style="left:426px;top:0;width:426px;height:612px;background:linear-gradient(90deg,#8a6326,#d6b06a 40%,#8a6326)"></div>')
        panel = (f'<div class="pl dialog abs" style="left:146px;top:90px;width:560px;height:430px">'
                 f'<div class="caps amber abs" style="left:34px;top:46px">GOING DOWN · HOTEL LOBBY</div>'
                 f'<div class="abs" style="left:34px;top:66px;font-size:28px;font-weight:700">Ride down and start over?</div>'
                 f'<div class="abs" style="left:34px;top:116px;width:240px"><div class="caps teal">RIDES WITH YOU</div><ul style="margin:8px 0 0 18px;line-height:1.6;font-size:15px">{keep}<li>Big Tipper, Marathon, Short Fuse</li></ul></div>'
                 f'<div class="abs" style="left:290px;top:116px;width:240px"><div class="caps coral">STAYS UPSTAIRS</div><ul style="margin:8px 0 0 18px;line-height:1.6;font-size:15px">{reset}</ul></div>'
                 + btn("Cancel", 34, 350, 200, "sec") + btn("Hold E · Ride down", 254, 350, 272, "focus") + "</div>")
        return self.elevator(doors + panel)


# =============================================================== E · Tour Map
class TourMap(Option):
    id, slug, name = "E", "tour-map", "Tour Map"
    pitch = ("Built around the journey through rooms. A small route strip replaces the room plate, the three cooldowns fan "
             "out from the bottom-right corner, and travel shows this room's graph against the whole tour. The shop keeps the "
             "original rows but gives each big, single-column space; abilities become three large socket cards. Prestige is a "
             "constellation skill tree.")
    bullets = ["Shop: wide single-column original rows; abilities as three socket cards + Find banner",
               "Cooldowns: quarter-arc fan in the bottom-right corner, Q largest",
               "Prompts: one glyph + key beside the crosshair (door, hand, star)",
               "Travel: route map; each cleared room keeps its own sparkline",
               "Pause: the tour map with Resume, Settings, Lobby, Quit",
               "Prestige: constellation tree with three branches"]
    css = """
.fan{position:absolute;display:flex;align-items:center;justify-content:center;border-radius:50%;background:radial-gradient(circle at 40% 35%,#34383a,#151719 70%);
 box-shadow:0 0 0 3px #a7abad,0 6px 12px rgba(0,0,0,.6)}
.fan.ready{box-shadow:0 0 0 3px #43d1c1,0 0 18px rgba(67,209,193,.55)}
.fan.empty{background:rgba(21,23,25,.45);box-shadow:0 0 0 2px rgba(167,171,173,.3)}
.fan .k{position:absolute;top:-6px;left:-6px}
.route{position:absolute;left:390px;top:20px;width:500px;height:40px;display:flex;align-items:center;justify-content:space-between}
.route .ln{position:absolute;left:10px;right:10px;top:19px;height:2px;background:rgba(239,228,212,.3)}
.node{width:14px;height:14px;border-radius:50%;border:2px solid rgba(239,228,212,.5);background:#151719;z-index:1}
.node.done{background:var(--teal-l);border-color:var(--teal-l)}
.node.cur{width:22px;height:22px;border-color:var(--amber);box-shadow:0 0 10px rgba(241,178,60,.7)}
.glyph{position:absolute;left:660px;top:346px;display:flex;align-items:center;gap:6px;font-size:14px;font-weight:600;text-shadow:0 1px 3px #000}
.star{position:absolute;width:150px;margin-left:-75px;text-align:center}
.star i{display:block;margin:0 auto 6px;width:34px;height:34px;border-radius:50%;background:radial-gradient(#efe4d4,rgba(239,228,212,.1) 70%);opacity:.45}
.star.on i{background:radial-gradient(#fff6dc,#f1b23c 45%,rgba(241,178,60,0) 72%);opacity:1;width:46px;height:46px}
"""

    def fan(self, cds):
        pos = [(1170, 600, 86), (1052, 624, 62), (1170, 492, 62)]
        out = []
        for (k, nm, ic, st, secs, p), (x, y, s) in zip(cds, pos):
            cls = {"ready": "fan ready", "cool": "fan", "empty": "fan empty"}[st]
            inner = svg("lock", "ic", "width:18px;height:18px;opacity:.3") if st == "empty" else svg(ic, "ic", f"width:{s // 2}px;height:{s // 2}px")
            if st == "cool":
                inner += f'<span class="cd" style="--p:{p}"></span><span class="cdnum" style="font-size:{s // 3}px">{secs}</span>'
            kk = "" if st == "empty" else f'<span class="k">{keyc(k, True)}</span>'
            out.append(f'<div class="{cls}" style="left:{x}px;top:{y}px;width:{s}px;height:{s}px">{inner}{kk}</div>')
        return "".join(out)

    def route(self, cur=1, pct=74):
        names = ["Lobby", "Arena", "Ballroom", "Garden", "Observatory", "Foundry", "Express", "Annex", "Finale"]
        nodes = "".join(f'<span class="node{" done" if i < cur else (" cur" if i == cur else "")}"></span>' for i in range(len(names)))
        return (f'<div class="route"><span class="ln"></span>{nodes}</div>'
                f'<div class="abs" style="left:{390 + cur * 60 - 40}px;top:58px;width:120px;text-align:center;font-size:13px;font-weight:600;text-shadow:0 1px 3px #000">'
                f'{["Hotel Lobby", "The After Hours"][cur]} <span class="amber num">{pct}%</span></div>')

    def hud(self, d, cds, stamina=None):
        cur = 0 if d["room"] == "Hotel Lobby" else 1
        st = ""
        if stamina is not None:
            st = ('<div class="abs" style="left:24px;top:618px;display:flex;gap:4px">' + "".join(
                f'<i style="width:30px;height:8px;transform:skewX(-20deg);background:{"var(--amber)" if k < round(stamina * 10) else "rgba(239,228,212,.2)"}"></i>' for k in range(10)) + "</div>")
        return self.route(cur, d["pct"]) + self.cash_plate(1046, 18, d["cash"]) + st + self.bag_plate(18, 644, d) + self.fan(cds)

    def glyph(self, icon, key, text):
        return f'<div class="glyph">{svg(icon, "ic t", "width:22px;height:22px")}{keyc(key, True)}<span>{text}</span></div>'

    def find_overlay(self):
        return '<div class="glyph">' + svg("find", "ic t", "width:22px;height:22px") + f'<span class="teal">{LOBBY["left"]}</span></div>'

    def shock_overlay(self):
        return ('<div class="abs num" style="left:1060px;top:470px;font-size:30px;font-weight:800;color:var(--teal-l);text-shadow:0 0 12px rgba(67,209,193,.8)">11,412</div>'
                '<div class="abs" style="left:1000px;top:500px;width:180px;height:2px;background:linear-gradient(90deg,transparent,#43d1c1);transform:rotate(30deg)"></div>')

    def gallery_overlay(self):
        return self.glyph("star", "E", "Place")

    def door_overlay(self):
        return self.glyph("door", "E", 'Ballroom <span class="teal">✓✓</span>')

    def shop(self, tab):
        sup = tab == "supplies"
        head = (f'<div class="abs" style="left:70px;top:11px;display:flex;gap:30px;font-size:19px;font-weight:600">'
                f'<span style="color:{"var(--ink)" if sup else "#6b6f70"}">Supplies</span><span style="color:{"#6b6f70" if sup else "var(--ink)"}">Unlock Abilities</span></div>'
                f'<div class="abs" style="right:92px;top:12px;color:var(--ink)"><b class="num" style="font-size:20px">{CASH_AFTER}</b></div>'
                f'<div class="pl delta abs num" style="right:86px;top:44px;height:28px;padding:0 16px;display:flex;align-items:center;font-weight:700;color:var(--amber)">{SPENT}</div>')
        if sup:
            body = "".join(row(r, sel=r.get("bought"), x=60, y=70 + i * 66, w=1000, h=62, flash=r.get("bought")) for i, r in enumerate(SUPPLIES))
            burst = ('<div class="abs" style="left:40px;top:120px;width:1040px;height:80px;border-radius:40px;background:radial-gradient(closest-side,rgba(67,209,193,.28),transparent)"></div>')
            body = burst + body
        else:
            f = ABILITIES[0]
            body = (f'<div class="abs" style="left:60px;top:70px;width:1000px;height:56px;border-radius:6px;background:rgba(67,209,193,.12);box-shadow:inset 0 0 0 1px rgba(67,209,193,.5);'
                    f'display:flex;align-items:center;gap:14px;padding:0 18px">{f["ic"]}<b style="font-size:18px">Find</b><span class="muted">{f["dt"]}</span>'
                    f'<span class="teal" style="margin-left:auto;font-weight:600">Owned · F</span></div>')
            for i, a in enumerate(ABILITIES[1:]):
                x = 60 + i * 340
                buy = btn(a["price"], 24, 290, 272, "off" if a["st"].startswith("Need") else ("focus" if i == 2 else ""))
                body += (f'<div class="pl slot{" own" if i < 2 else ""} abs" style="left:{x}px;top:146px;width:320px;height:370px;padding:22px 24px">'
                         f'<div style="display:flex;justify-content:space-between;align-items:center">{svg(a["svg"] if "svg" in a else ["shock", "vortex", "gust"][i], "ic", "width:54px;height:54px")}{keyc(a["key"])}</div>'
                         f'<div style="font-size:26px;font-weight:700;margin-top:10px">{a["nm"]}</div>'
                         f'<div style="margin-top:4px;display:flex;gap:8px;align-items:center">{pips(a["lv"], True)}<span class="muted" style="font-size:13px">{"Not owned" if a["lv"][0] == 0 else "Level " + str(a["lv"][0])}</span></div>'
                         f'<div style="font-size:15px;margin-top:14px;line-height:1.45">{a["dt"].replace(" · ", "<br>")}</div>'
                         f'<div class="abs {"coral" if a["st"].startswith("Need") else "teal"}" style="left:24px;top:262px;font-size:13px;font-weight:600">{a["st"] if a["st"] != "Ready" else ("Unlock" if a.get("unlock") else "Next level")}</div>{buy}</div>')
        return (f'<div class="scrim"></div><div class="pl shell abs" style="left:80px;top:60px;width:1120px;height:600px">{head}{body}'
                f'{btn("Back", 60, 544, 220, "sec")}</div>')

    def travel(self):
        rooms = [("Hotel Lobby", "520", "1:58", True), ("The After Hours", "60,000", "7:42", True), ("Sunrise Ballroom", "1,000,000", "", False),
                 ("Winter Garden", "", "", False), ("Tidal Observatory", "", "", False)]
        out = []
        for i, (nm, pcs, t, done) in enumerate(rooms):
            x = 70 + i * 236
            cur = i == 1
            spark = line_graph(150, 44, ghost=False, marks=False, label=False) if done else ""
            out.append(f'<div class="abs" style="left:{x}px;top:250px;width:200px;text-align:center">'
                       f'<div style="margin:0 auto;width:{30 if cur else 20}px;height:{30 if cur else 20}px;border-radius:50%;background:{"var(--teal-l)" if done else "#151719"};'
                       f'border:2px solid {"var(--amber)" if cur else ("var(--teal-l)" if done else "rgba(239,228,212,.4)")};{"box-shadow:0 0 14px rgba(241,178,60,.8)" if cur else ""}"></div>'
                       f'<div style="font-weight:700;margin-top:10px;font-size:{18 if cur else 15}px">{nm}</div>'
                       f'<div class="muted num" style="font-size:13px">{pcs}{" · " + t if t else ""}</div><div style="margin-top:10px">{spark}</div></div>')
        line = '<div class="abs" style="left:170px;top:264px;width:944px;height:2px;background:linear-gradient(90deg,#43d1c1 30%,rgba(239,228,212,.25) 30%)"></div>'
        walker = '<div class="abs" style="left:420px;top:248px;width:110px;height:34px;background:linear-gradient(90deg,transparent,rgba(241,178,60,.6));border-radius:17px"></div>'
        stats = "".join(f'<div class="pl stat" style="width:190px;height:62px;text-align:center;color:var(--ink)"><div class="num" style="font-size:22px;font-weight:700;margin-top:6px">{v}</div>'
                        f'<div class="caps" style="font-size:10px;color:var(--ink-muted)">{c}</div></div>'
                        for v, c in [(TRAVEL["time"], "ARENA TIME"), (TRAVEL["cash"], "EARNED"), (TRAVEL["shocks"], "SHOCKWAVES"), ("60,520", "TOUR PIECES")])
        return ('<div class="abs" style="inset:0;background:radial-gradient(ellipse at 50% 40%,#173b3b,#0d1416 70%)"></div>'
                + '<div class="abs" style="left:0;right:0;top:110px;text-align:center"><div class="caps teal">GRAND TOUR · 2 OF 9 CLEARED</div>'
                  '<div style="font-size:36px;font-weight:700">Next stop: Sunrise Ballroom</div></div>'
                + line + walker + "".join(out)
                + f'<div class="abs" style="left:0;right:0;top:470px;display:flex;justify-content:center;gap:16px">{stats}</div>'
                + '<div class="abs muted" style="left:0;right:0;top:600px;text-align:center;font-size:14px">Keep walking — the Ballroom loads behind this</div>')

    def wall(self):
        items = []
        for i, (nm, art, boost, room, found) in enumerate(COLLECTIBLES):
            x = 60 + i * 170
            body = img(art, "", "max-width:110px;max-height:110px") if found else '<div style="width:70px;height:90px;border-radius:35px 35px 8px 8px;background:rgba(29,32,34,.25)"></div>'
            items.append(f'<div class="abs" style="left:{x}px;top:{180 + (i % 2) * 40}px;width:150px;display:flex;flex-direction:column;align-items:center">'
                         f'<div style="height:120px;display:flex;align-items:flex-end">{body}</div><div style="width:150px;height:12px;background:linear-gradient(#c89a4b,#8a6326)"></div>'
                         f'<div style="font-size:11px;font-weight:700;color:#0f3332;margin-top:6px;letter-spacing:.1em">{room.upper()}</div></div>')
        prog = ('<div class="abs" style="left:60px;top:470px;width:1160px;height:6px;background:rgba(29,32,34,.25)"><div style="width:71%;height:6px;background:#0b7a70"></div></div>'
                '<div class="abs" style="left:60px;top:484px;font-size:14px;font-weight:700;color:#1d2022">5 of 7 found · one per room on the tour</div>')
        return (wall_backdrop() + "".join(items) + prog + '<i class="crosshair" style="left:477px;top:300px;border-color:#1d2022"></i>'
                + '<div class="glyph" style="left:500px;top:290px;color:#1d2022;text-shadow:none">' + svg("star", "ic", "width:22px;height:22px;stroke:#0b7a70")
                + '<span><b>Disco Skate</b> · +15 bag slots</span></div>')

    def tour_map(self):
        rooms = ["Hotel Lobby", "The After Hours", "Sunrise Ballroom", "Winter Garden", "Tidal Observatory", "Ember Foundry", "Midnight Express", "Orrery Annex", "Aurora Finale"]
        out = []
        for i, nm in enumerate(rooms):
            x, y = 140 + (i % 5) * 220, 150 + (i // 5) * 140
            st = "done" if i == 0 else ("cur" if i == 1 else "")
            sub = "100%" if i == 0 else ("74% · 2/3 exhibits" if i == 1 else "locked")
            out.append(f'<div class="abs" style="left:{x}px;top:{y}px;width:180px;text-align:center;opacity:{1 if i < 3 else .45}">'
                       f'<span class="node {st}" style="display:block;margin:0 auto"></span><div style="font-weight:700;margin-top:8px">{nm}</div>'
                       f'<div class="muted" style="font-size:13px">{sub}</div></div>')
        return "".join(out)

    def pause(self):
        return (f'<div class="abs" style="left:0;right:0;top:70px;text-align:center"><div class="caps teal">GRAND TOUR</div></div>' + self.tour_map()
                + btn("Resume", 220, 520, 200, "focus") + btn("Settings", 436, 520, 200, "sec") + btn("Hotel Lobby", 652, 520, 200, "sec") + btn("Quit to title", 868, 520, 200, "sec"))

    def settings(self):
        return (f'<div class="pl shell abs" style="left:240px;top:50px;width:800px;height:620px">'
                f'<div class="abs" style="left:70px;top:11px;font-size:19px;font-weight:600;color:var(--ink)">Settings</div>'
                + settings_rows(60, 80, 680, 52) + btn("Back", 60, 520, 220, "focus") + "</div>")

    def sky(self, inner):
        return ('<div class="abs" style="inset:0;background:radial-gradient(ellipse at 50% 30%,#173b3b,#0b1112 75%)"></div>'
                + "".join(f'<i class="abs" style="left:{(i * 137) % 1280}px;top:{(i * 71) % 720}px;width:2px;height:2px;background:rgba(239,228,212,.5);border-radius:50%"></i>' for i in range(60))
                + inner)

    def tree(self, chosen=True):
        nodes = {"root": (640, 560), "tipper": (360, 400), "float": (240, 240), "marathon": (640, 380), "stride": (640, 210),
                 "fuse": (920, 400), "headstart": (1040, 240)}
        edges = [("root", "tipper"), ("tipper", "float"), ("root", "marathon"), ("marathon", "stride"), ("root", "fuse"), ("fuse", "headstart")]
        chosen_ids = {p[1] for p in PERKS if p[4]} if chosen else set()
        lines = "".join(f'<line x1="{nodes[a][0]}" y1="{nodes[a][1]}" x2="{nodes[b][0]}" y2="{nodes[b][1]}" stroke="{"#f1b23c" if b in chosen_ids else "rgba(239,228,212,.25)"}" stroke-width="{3 if b in chosen_ids else 1.5}"/>' for a, b in edges)
        out = [f'<svg class="abs" style="left:0;top:0" width="1280" height="720">{lines}</svg>']
        for br, pid, nm, eff, ch in PERKS:
            x, y = nodes[pid]
            on = pid in chosen_ids
            out.append(f'<div class="star{" on" if on else ""}" style="left:{x}px;top:{y - 24}px"><i></i><b style="font-size:16px">{nm}</b>'
                       f'<div class="muted" style="font-size:12px">{eff}</div></div>')
        out.append('<div class="star on" style="left:640px;top:536px"><i></i><b>You</b></div>')
        return "".join(out)

    def prestige_reveal(self):
        return (self.hud(dict(LOBBY, pct=100, cleaned="520", left="0"), CDS_LOBBY)
                + '<div class="abs" style="left:520px;top:110px;width:240px;height:240px;border-radius:50%;background:radial-gradient(closest-side,rgba(241,178,60,.5),transparent)"></div>'
                + '<div class="star on abs" style="left:640px;top:196px"><i style="width:60px;height:60px"></i></div>'
                + '<div class="abs" style="left:0;right:0;top:270px;text-align:center;font-size:22px;font-weight:700;text-shadow:0 2px 4px #000">A star for 1,000,000 pieces</div>'
                + '<div class="abs" style="left:0;right:0;top:300px;text-align:center;font-size:14px;text-shadow:0 1px 3px #000" >'
                + " · ".join(f'<span class="{"amber" if i == 0 else "muted"}">{m}</span>' for i, m in enumerate(MILESTONES))
                + '</div><div class="glyph" style="left:640px;top:350px;transform:translateX(-50%)">' + svg("star", "ic t", "width:20px;height:20px") + 'Night sky · lobby skylight</div>')

    def perks(self):
        head = ('<div class="abs" style="left:40px;top:30px"><div class="caps amber">NIGHT SKY · 3 STARS TO PLACE</div>'
                '<div style="font-size:28px;font-weight:700">Draw your constellation</div><div class="muted" style="font-size:14px">1M · 2.5M · 5M banked · next star at 10M</div></div>')
        return self.sky(self.tree() + head + btn("Close", 40, 640, 200, "sec") + btn("Begin a new tour…", 1000, 640, 250, "focus"))

    def confirm(self):
        keep = "".join(f'<li>{k}</li>' for k in KEEP)
        reset = "".join(f'<li>{k}</li>' for k in RESET)
        panel = (f'<div class="pl dialog abs" style="left:290px;top:130px;width:700px;height:460px">'
                 f'<div class="caps amber abs" style="left:40px;top:46px">NEW TOUR</div>'
                 f'<div class="abs" style="left:40px;top:66px;font-size:30px;font-weight:700">Start again from the Hotel Lobby?</div>'
                 f'<div class="abs" style="left:40px;top:150px;width:300px"><div class="caps teal">UNDER THE STARS</div><ul style="margin:8px 0 0 18px;line-height:1.7">{keep}</ul></div>'
                 f'<div class="abs" style="left:370px;top:150px;width:300px"><div class="caps coral">LEFT BEHIND</div><ul style="margin:8px 0 0 18px;line-height:1.7">{reset}</ul></div>'
                 + btn("Not yet", 40, 380, 220, "sec") + btn("Hold E · New tour", 300, 380, 360, "focus") + "</div>")
        return self.sky('<div style="opacity:.35">' + self.tree() + "</div>" + panel)


OPTIONS = [FrontDesk(), Inspector(), InWorld(), Catalogue(), TourMap()]


# =============================================================== write
def option_page(o: Option) -> str:
    nav = "".join(f'<a href="#{o.fid(sid, slug)}">{sid} {title}</a>' for sid, slug, title, _ in STATES)
    body = []
    for sid, slug, title, note in STATES:
        body.append(f'<section class="state"><div class="cap"><b>{o.id}-{sid}</b><span>{title}</span><i>{note}</i></div>{o.render_state(sid, slug)}</section>')
    return page(dict(id=o.id, name=o.name, pitch=o.pitch, bullets=o.bullets, css=o.css), "".join(body), nav)


def compare_page() -> str:
    css = "".join(o.css for o in OPTIONS)
    out = [f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Interaction options compared</title>
<link rel="stylesheet" href="shared/core.css"><style>{css}
.cmp{{width:1880px;margin:0 auto 60px}} .cmp h2{{font-size:22px;margin:30px 0 10px}} .cmp h2 small{{color:var(--ivory-dim);font-weight:400;font-size:14px;margin-left:12px}}
.grid{{display:grid;grid-template-columns:repeat(3,620px);gap:10px}} .cell b{{display:block;font-size:13px;margin:4px 0;color:var(--teal-l)}}
.thumb{{width:620px;height:349px;overflow:hidden}} .thumb>.frame{{transform:scale(.484375);transform-origin:0 0}}
</style></head><body>{ICON_SPRITE}<header class="sheet-head" style="width:1880px"><div class="eyebrow">CONFETTI AFTERPARTY · INTERACTION OPTIONS</div>
<h1>Same state, five options</h1><p>Each row is one state. Full-size frames and their export IDs are in the option files.</p></header>''']
    for sid, slug, title, note in STATES:
        cells = "".join(f'<div class="cell"><b>{o.id} · {o.name}</b><div class="thumb">{o.render_state(sid, slug).replace(" id=" + chr(34), " data-id=" + chr(34), 1)}</div></div>' for o in OPTIONS)
        out.append(f'<section class="cmp"><h2>{sid} · {title}<small>{note}</small></h2><div class="grid">{cells}</div></section>')
    out.append("</body></html>")
    return "".join(out)


def index_page() -> str:
    rows = "".join(f'<tr><td><b>{o.id}</b></td><td><a href="{o.id}-{o.slug}.html">{o.name}</a></td><td>{o.pitch}</td></tr>' for o in OPTIONS)
    ids = "".join(f'<li><code>{{opt}}-{sid}-{slug}</code> {title}</li>' for sid, slug, title, _ in STATES)
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Interaction options</title><link rel="stylesheet" href="shared/core.css">
<style>table{{border-collapse:collapse;width:1280px}}td{{padding:10px;border-bottom:1px solid rgba(167,171,173,.25);vertical-align:top}}a{{color:var(--teal-l)}}code{{color:var(--amber)}}</style></head>
<body><header class="sheet-head"><div class="eyebrow">CONFETTI AFTERPARTY</div><h1>Five interaction options</h1>
<p>Open an option file to see all 14 states at 1280×720, or <a href="compare.html">compare.html</a> for the same state side by side.</p></header>
<main class="states"><table>{rows}</table><h2 style="margin:30px 0 10px">Frame IDs</h2><ul style="columns:2;margin-left:18px">{ids}</ul></main></body></html>'''


def main():
    written = []
    for o in OPTIONS:
        p = OUT / f"{o.id}-{o.slug}.html"
        p.write_text(option_page(o), encoding="utf-8")
        written.append(p)
    (OUT / "compare.html").write_text(compare_page(), encoding="utf-8")
    (OUT / "index.html").write_text(index_page(), encoding="utf-8")
    ids = [o.fid(sid, slug) for o in OPTIONS for sid, slug, _, _ in STATES]
    (OUT / "frame-ids.txt").write_text("\n".join(f"{i.split('-')[0]}-{i.split('-', 1)[1].split('-', 1)[0]} {o_file(i)}#{i}" for i in ids) + "\n", encoding="utf-8")
    print(f"wrote {len(written)} option sheets, compare.html, index.html, {len(ids)} frame ids")


def o_file(fid):
    o = next(o for o in OPTIONS if o.id == fid[0])
    return f"{o.id}-{o.slug}.html"


if __name__ == "__main__":
    main()
