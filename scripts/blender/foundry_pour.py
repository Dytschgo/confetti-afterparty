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
    bar, strut, tube, ball, grid, material,
    gold, edge, copper, ink, jade, steel, yellow, glow_low)

fired = material("Fired copper", "a5432b", .62, .34, .10)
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


def fire_plate(c):
    """A spun heat shield and twelve pressed flutes, seen through the burner."""
    # Keep the centre clear of the stationary jets as the pot tips.
    turn(c, -Y, [(1.025, .53), (1.075, .56), (1.135, .48),
                 (1.182, .30), (1.19, .08)], fired, 48)
    ring(c-Y*1.086, .53, .026, gold, Y, 48)
    ring(c-Y*1.186, .235, .025, edge, Y, 32)
    disk(c-Y*1.193, .207, .042, steel, Y, 24)
    disk(c-Y*1.225, .132, .065, gold, Y, 8)
    for i in range(12):
        d = radial(tau*i/12, X, Z)
        side = d.cross(Y)
        # The folded spines cast alternating gold and copper facets.
        for r, h, w, end_r, end_h, paint in [
                (.38, 1.161, .076, .515, 1.11, edge),
                (.697, .968, .084, .799, .871, gold)]:
            shoulder = c+d*r-Y*h
            root = c+d*(.249 if r < .5 else .545)-Y*(1.185 if r < .5 else 1.079)
            pts = [root, shoulder-side*w, c+d*end_r-Y*end_h,
                   shoulder+side*w, shoulder+d*.018-Y*.041]
            add(pts, [(0, 1, 4), (1, 2, 4)], paint)
            add(pts, [(2, 3, 4), (3, 0, 4)], copper)


def gauge(c, glass):
    # The shader measures fill in local Y. Recess each pane in its own
    # arched, two-step copper surround, following the taper of the pot.
    for k in range(20):
        ray = radial(tau*(k+.5)/20, X, Z)
        if abs(ray.z) > .90:
            continue
        side = Y.cross(ray)

        def arch(w, offset):
            outline = [(-w, -.29-w), (w, -.29-w), (w, -.10)]
            outline += [(w*cos(i*pi/6), .10+w*sin(i*pi/6)) for i in range(7)]
            outline.append((-w, -.10))
            return [c+ray*(1.025+offset+min(0, y+.10)*.16)+side*x+Y*y for x, y in outline]

        if glass:
            # Split on the body's change of slope so triangulation cannot
            # pull the middle of a hot window behind the copper shell.
            add(arch(.09, 0), [(0, 1, 2, 10), tuple(range(2, 11))], ports)
        else:
            sweep([arch(.132, -.028), arch(.128, .012), arch(.115, .025)], gold, caps=False)
            sweep([arch(.115, .025), arch(.088, .014), arch(.088, -.007)], fired, caps=False)
            # A stamped diamond above each arch carries the rhythm up to the lip.
            p = c+ray*1.01+Y*.495
            kite = [p-Y*.123+ray*.013, p+side*.109, p+Y*.123-ray*.018, p-side*.109,
                    p+ray*.061]
            add(kite, [(0, 1, 4), (1, 2, 4)], fired)
            add(kite, [(2, 3, 4), (3, 0, 4)], gold)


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
        # Riveted shoulder and a tapering enamel panel on each hanger.
        normal = Z*s
        panel = v(0, 6.31, z+s*.11)
        for flank in (-1, 1):
            strut(panel+X*flank*.204+Y*.49, panel+X*flank*.085-Y*.54, .038, .036, gold, normal)
        for k in range(3):
            p = panel+Y*(.23-k*.226)
            for flank in (-1, 1):
                strut(p+X*flank*(.125-.024*k)+Y*.095, p, .042, .043, edge, normal)
        disk(panel+Y*.421, .083, .07, gold, Z, 8)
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
    fire_plate(c)
    gauge(c, False)
    # Cast sun plaques front and back.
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
    gauge(c, True)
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


def rosette(glass):
    """Twelve lancet-shaped cells, cut to the same template as their glass."""
    for s in (-1, 1):
        normal = Z*s
        base = Z*(.02 if s > 0 else -.09)
        for k in range(12):
            ray = radial(tau*(k+.5)/12)
            side = normal.cross(ray)
            outline = [(.21, 0), (.30, -.062), (.48, -.106), (.58, -.085),
                       (.667, 0), (.58, .085), (.48, .106), (.30, .062)]

            def loop(scale, h):
                return [base+ray*(.45+(x-.45)*scale)+side*y*scale+normal*h for x, y in outline]

            if not glass:
                sweep([loop(1.045, -.004), loop(1.025, .035), loop(.976, .046)], steel, caps=False)
                sweep([loop(.976, .046), loop(.872, .029), loop(.872, .001)], gold, caps=False)
                add(loop(.88, .002), [tuple(range(8))], ink)
            else:
                # Crown facets catch light even from directly below the magnet.
                body, flash = [(g_rose, g_amber), (g_amber, g_honey), (g_honey, g_amber)][k % 3]
                sweep([loop(.92, .01), loop(.926, .054), loop(.78, .084)], body, caps=False)
                pts = loop(.78, .084)+[base+ray*.46+normal*.139]
                add(pts, [(i, (i+1) % 8, 8) for i in (0, 1, 2, 3, 5, 6)], body)
                add(pts, [(4, 5, 8), (7, 0, 8)], flash)
        if glass:
            disk(base+normal*.048, .184, .082, g_honey, Z, 32)
        else:
            ring(base+normal*.025, .195, .025, gold, Z, 36)
            ring(base+normal*.026, .711, .023, steel, Z, 48)
            disk(base+normal*.014, .155, .033, ink, Z, 24)


def sun():
    """Origin at the centre of the disc. Mould first, then what each game adds."""
    turn(O, Z, [(-.09, .02), (-.09, .70), (-.05, .78), (.03, .78), (.05, .72), (.02, .66), (.02, .02)], mould, 56)
    rosette(False)
    for x in (-.30, .30):
        rod(v(x, .70, 0), v(x, 1.02, 0), .028, ink, 8)
        ring(v(x, .74, 0), .05, .018, gold, Z, 14)
    commit("Mould")
    rosette(True)
    commit("Glass")
    # Sun Press: paired long and short rays in line with the recesses.
    turn(O, Z, [(-.15, .70), (-.15, .80), (-.05, .84), (.03, .84), (.09, .80),
                (.09, .70), (.05, .69), (-.11, .69)], gold, 72, True)
    for z in (.092, -.152):
        ring(Z*z, .744, .024, edge, Z, 48)
    for k in range(24):
        a = tau*k/24
        ray = radial(a)
        side = radial(a+pi/2)
        tip = 1.02 if k % 2 else .915
        if abs(ray.x) < .5 and ray.y > .8:
            tip = .90
        p = [ray*.812-side*.083, ray*tip, ray*.812+side*.083]
        pts = [q+Z*.022 for q in p]+[q-Z*.082 for q in p]+[ray*.849+Z*.089, ray*.849-Z*.149]
        add(pts, [(0, 1, 6), (4, 3, 7)], edge)
        add(pts, [(1, 2, 6), (2, 0, 6), (5, 4, 7), (3, 5, 7),
                  (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], gold)
        for z in (.088, -.148):
            disk(ray*.788+Z*z, .022, .024, edge, Z, 6)
    commit("Frame")
    # Crane: the heart that lights it.
    for s in (-1, 1):
        centre = Z*(.12 if s > 0 else -.19)
        turn(centre, Z*s, [(-.029, .136), (.04, .136), (.078, .094), (.091, .038)], heart, 24)
        ring(centre+Z*s*.041, .146, .023, gold, Z, 32)
    commit("Heart")
    export("foundry_sun")


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    crucible()
    sun()
