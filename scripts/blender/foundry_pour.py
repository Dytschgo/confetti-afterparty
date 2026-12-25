"""The great crucible of the Ember Foundry and the sun its games build.

Run with Blender --background --factory-startup --python this_file.py.
Godot metres, +Y up, +Z front. The crucible hangs from the overhead crane:
the trolley's origin is on the crane rail at y 0, the pot turns about its
trunnions, which are the pot's origin. The sun hangs under the magnet.
"""
import sys
from math import cos, sin, pi, tau
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
from hero_foundry_orbital_aurora import (
    O, X, Y, Z, v, add, commit, export, radial, sweep, turn, disk, rod, ring,
    bar, strut, tube, ball, star, grid, material,
    gold, edge, copper, ink, jade, steel, yellow, ruby, glow_low, light)

fired = material("Fired copper", "a5432b", .62, .34, .10)
soot = material("Sooted iron", "2c2027", .35, .62, .04)
brick = material("Fire clay", "7b3a30", .05, .85, .08)
ports = material("Mica port", "ff9a35", .0, .35, 1.0)      # recoloured by the heat gauge
melt = material("Crucible melt", "ffb13a", .0, .3, 2.2)    # replaced by the melt shader
flame = material("Burner flame", "ff8a2a", .0, .5, 2.0)    # replaced by the flame shader
g_amber = material("Sun glass amber", "ff9f1c", .15, .10, .9)
g_rose = material("Sun glass rose", "f2356f", .15, .10, .8)
g_honey = material("Sun glass honey", "ffd35a", .15, .10, 1.0)
heart = material("Sun heart", "fff0b8", .0, .2, 2.4)
mould = material("Mould slate", "3a3142", .25, .6, .05)

PIVOT = 5.35      # trunnions above the floor
RAIL = 8.79


def crucible():
    # ---- Trolley: end carriages, drum and four falls outside the girder.
    for side in (-1, 1):
        x = side*.78
        bar(v(x, 8.90, 0), (.34, .36, 1.62), ink)
        bar(v(x, 9.10, 0), (.30, .07, 1.50), gold)
        for z in (-.34, .34):
            disk(v(x, 8.80, z), .17, .16, gold, X, 18)
    bar(v(0, 8.96, 0), (1.5, .16, .62), yellow)
    disk(v(0, 9.36, 0), .30, 1.12, steel, X, 26)
    for k in range(-6, 7):
        ring(v(k*.08, 9.36, 0), .305, .034, ink, X, 20)
    for side in (-1, 1):
        disk(v(side*.62, 9.36, 0), .42, .10, yellow, X, 26)
        disk(v(side*.68, 9.36, 0), .12, .08, gold, X, 14)
        strut(v(side*.62, 9.0, -.18), v(side*.62, 9.36, -.05), .10, .10, ink, X)
        strut(v(side*.62, 9.0, .18), v(side*.62, 9.36, .05), .10, .10, ink, X)
    for x in (-.15, .15):
        for z in (-.66, .66):
            rod(v(x, 8.85, z), v(x, 7.12, z), .034, ink, 8)
            disk(v(x, 8.72, z), .075, .10, gold, Y, 12)
            disk(v(x, 7.24, z), .085, .16, gold, Y, 12)
    # ---- Yoke: a narrow stepped lintel, high enough for the rim to pass
    # under it, and two arms down to the trunnions.
    for w, h, y, m in ((.50, .07, 7.17, gold), (.42, .22, 7.03, jade), (.50, .06, 6.90, gold)):
        bar(v(0, y, 0), (w, h, 2.90), m)
    for z in (-.95, -.32, .32, .95):
        bar(v(0, 7.03, z), (.46, .12, .20), gold)
    for z in (-1.30, 1.30):
        s = 1 if z > 0 else -1
        bar(v(0, 6.24, z), (.50, 1.86, .20), jade)
        for x in (-.27, .27):
            bar(v(x, 6.24, z), (.05, 1.86, .24), gold)
        for k in range(5):
            bar(v(0, 6.70-k*.22, z+s*.11), (.38-.05*k, .05, .05), gold)
        disk(v(0, PIVOT, z), .40, .22, jade, Z, 32)
        ring(v(0, PIVOT, z+s*.11), .36, .04, gold, Z, 32)
        disk(v(0, PIVOT, z+s*.14), .15, .12, gold, Z, 20)
        for k in range(8):
            disk(v(0, PIVOT, z+s*.12)+radial(tau*k/8, X, Y)*.26, .026, .05, edge, Z, 8)
        # Lamp on each shoulder.
        ball(v(0, 7.31, z), .11, glow_low, 12)
        ring(v(0, 7.27, z), .12, .022, gold, Y, 18)
    commit("Trolley")

    c = v(0, PIVOT, 0)
    # ---- Pot, seen mostly from below and in front.
    outer = [(-1.16, .02), (-1.15, .30), (-1.06, .55), (-.86, .78), (-.56, .93),
             (-.10, 1.01), (.36, 1.02), (.66, .97), (.80, .95), (.88, 1.06),
             (.97, 1.08), (1.02, 1.02), (1.00, .90)]
    # Open at the mouth: the outside and the clay lining have no lids.
    for profile, paint in ((outer, copper), ([(1.00, .90), (.62, .88), (.10, .84)], brick)):
        sweep([[c+Y*h+radial(-tau*i/56, X, Z)*r for i in range(56)] for h, r in profile], paint, caps=False)
    for h, r, w, m in ((-.86, .80, .045, gold), (-.56, .95, .035, gold), (.30, 1.045, .055, gold),
                       (.66, .995, .035, edge), (.93, 1.09, .05, gold)):
        ring(c+Y*h, r, w, m, Y, 56)
    # Fins between the ports and cast sun plaques front and back.
    for k in range(20):
        a = tau*k/20
        ray = radial(a, X, Z)
        if abs(ray.z) > .93:
            continue
        strut(c+ray*1.035-Y*.40, c+ray*1.045+Y*.22, .05, .05, gold, ray)
    for s in (-1, 1):
        face = c+Z*s*1.03-Y*.08
        disk(face, .40, .10, fired, Z, 36)
        ring(face+Z*s*.05, .38, .035, gold, Z, 40)
        for k in range(12):
            ray = radial(tau*k/12, X, Y)
            strut(face+ray*.13+Z*s*.06, face+ray*(.33 if k % 2 else .26)+Z*s*.06, .045, .04, edge, Z)
        disk(face+Z*s*.06, .11, .07, gold, Z, 20)
    # Trunnions reach the arms.
    for s in (-1, 1):
        rod(c+Z*s*.98, c+Z*s*1.34, .17, steel, 20)
        ring(c+Z*s*1.10, .19, .03, gold, Z, 20)
    # Pouring lip on the left side.
    rows = []
    for j in range(7):
        t = j/6
        half, drop = .40*(1-.45*t), .10*t*t
        base = -X*(.96+.42*t)+Y*(.98+.07*sin(pi*t*.6)-drop)
        rows.append([c+base+Z*half*q+Y*(.13*q*q) for q in (-1, -.66, -.33, 0, .33, .66, 1)])
    grid(rows, gold)
    grid([[p-Y*.07 for p in reversed(row)] for row in rows], copper)
    for q in (0, -1):
        tube([row[q]+Y*.01 for row in rows], .035, edge, 8)
    tube(rows[-1], .035, edge, 8)
    commit("Pot", c)
    # Gauge windows fill with heat from below. One part, one material.
    for k in range(20):
        a = tau*(k+.5)/20
        ray = radial(a, X, Z)
        if abs(ray.z) > .90:
            continue
        side = Y.cross(ray)
        outline = [(-.09, -.38), (.09, -.38), (.09, .10), (.063, .163), (0, .19), (-.063, .163), (-.09, .10)]
        add([c+ray*(1.022 if y > -.2 else 1.0)+side*x+Y*y for x, y in outline], [tuple(range(7))], ports)
    commit("Ports", c)
    disk(c+Y*.70, .87, .02, melt, Y, 40)
    commit("Melt", c)
    # Burner: a brass ring with jets, hung from the trolley under the pot.
    b = c-Y*1.12
    ring(b, .78, .05, gold, Y, 40)
    ring(b-Y*.10, .78, .03, ink, Y, 40)
    for k in range(10):
        a = tau*(k+.5)/10
        ray = radial(a, X, Z)
        disk(b+ray*.78-Y*.02, .075, .14, ink, Y, 12)
        disk(b+ray*.78+Y*.06, .085, .03, edge, Y, 12)
    for s in (-1, 1):
        tube([b+Z*s*.80, b+Z*s*1.06+Y*.10, b+Z*s*1.24+Y*.42, b+Z*s*1.30+Y*.86], .045, copper, 10)
    commit("Burner")
    for k in range(10):
        a = tau*(k+.5)/10
        ray = radial(a, X, Z)
        at = b+ray*.78+Y*.07
        # Unit flames: the shader reads height above the jet from y.
        turn(at, Y+ray*.22, [(0, .035), (.10, .075), (.22, .055), (.38, .004)], flame, 8)
    commit("Flames", b)
    export("foundry_crucible")


def sun():
    """Origin at the centre of the disc. Mould first, then what each game adds."""
    turn(O, Z, [(-.09, .02), (-.09, .70), (-.05, .78), (.03, .78), (.05, .72), (.02, .66), (.02, .02)], mould, 56)
    ring(O+Z*.05, .75, .022, steel, Z, 56)
    for k in range(12):
        a = tau*k/12
        ray = radial(a)
        strut(ray*.20+Z*.03, ray*.64+Z*.03, .022, .02, steel, Z)
    ring(O+Z*.03, .20, .018, steel, Z, 32)
    for x in (-.30, .30):
        rod(v(x, .70, 0), v(x, 1.02, 0), .028, ink, 8)
        ring(v(x, .74, 0), .05, .018, gold, Z, 14)
    commit("Mould")
    # Glassworks: twelve petals of coloured glass on both faces, and an inner rose.
    for s in (-1, 1):
        lift = Z*(.055 if s > 0 else -.105)
        for k in range(12):
            a0, a1 = tau*(k+.10)/12, tau*(k+.90)/12
            paint = (g_amber, g_rose, g_honey, g_amber)[k % 4]
            pts = []
            for r, a in ((.225, a0), (.225, a1), (.45, a1), (.62, (a0*.25+a1*.75)), (.67, (a0+a1)/2),
                         (.62, (a0*.75+a1*.25)), (.45, a0)):
                pts.append(radial(a)*r+lift+Z*s*.05*(1-((r-.45)/.26)**2))
            face = tuple(range(len(pts)))
            add(pts, [face if s > 0 else tuple(reversed(face))], paint)
        disk(lift+Z*s*.02, .185, .05, g_honey, Z, 32)
    commit("Glass")
    # Sun Press: the golden frame with sixteen forged rays.
    turn(O, Z, [(-.12, .70), (-.12, .80), (-.05, .84), (.03, .84), (.09, .80), (.09, .70), (.05, .69), (-.08, .69), (-.12, .70)], gold, 64)
    ring(O+Z*.10, .755, .028, edge, Z, 64)
    for k in range(16):
        a = tau*k/16
        ray = radial(a)
        side = radial(a+pi/2)
        tip = 1.02 if k % 2 == 0 else .95
        if abs(ray.x) < .5 and ray.y > .8:
            tip = .90
        p = [ray*.82-side*.085, ray*.82+side*.085, ray*tip]
        add([q+Z*.045 for q in p]+[q-Z*.06 for q in p]+[ray*.86+Z*.085],
            [(0, 1, 6), (1, 2, 6), (2, 0, 6), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], gold)
    for k in range(32):
        ball(radial(tau*(k+.5)/32)*.80+Z*.085, .016, edge, 6)
    commit("Frame")
    # Crane: the heart that lights it.
    for s in (-1, 1):
        disk(Z*(.10 if s > 0 else -.15), .135, .06, heart, Z, 32)
        ring(Z*(.13 if s > 0 else -.18), .145, .02, gold, Z, 32)
    commit("Heart")
    export("foundry_sun")


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    crucible()
    sun()
