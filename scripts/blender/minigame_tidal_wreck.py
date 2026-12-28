"""Blender 5.3 --background --factory-startup --python-exit-code 1 --python
scripts/blender/minigame_tidal_wreck.py [-- --render]

The Grand's cutaway follows the playable plan, in Godot metres (Y up, -Z bow).
Batch fittings by assembly and bake their colours, keeping working pivots local.
"""
import json
import random
import re
import struct
import sys
import tempfile
from math import cos, sin, pi, tau
from pathlib import Path

import bpy
from mathutils import Vector as V

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/minigames/tidal_wreck.glb"
RULES = (ROOT / "game/scale/activities/tidal/sunken_grand.gd").read_text()
PLAN = re.findall(r'^\s*"([#.1-3pcGbS]{15})",', RULES, re.MULTILINE)
CELL = float(re.search(r"const CELL := ([\d.]+)", RULES)[1])
assert len(PLAN) == 14 and len(set(map(len, PLAN))) == 1 and CELL == 2.4
rng = random.Random(151915)
bpy.ops.wm.read_factory_settings(use_empty=True)
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
O = V((0, 0, 0))
INK, SEA, TEAL, MINT = "102536", "174456", "237075", "56bbaa"
GOLD, EDGE, BRONZE, RUST = "e6a346", "ffe096", "92572f", "a44031"
WINE, WOOD, IVORY, BLACK = "962f48", "683430", "fff0c6", "091927"
CYAN, LEMON = "78f8ff", "fff2af"
PAINT, METAL, LIT, WARM = range(4)


def linear(rgb):
    def channel(c):
        f = c / 255
        return f / 12.92 if f < .04045 else ((f + .055) / 1.055) ** 2.4
    return tuple(map(channel, bytes.fromhex(rgb))) + (1.,)


def finish(name, metal, rough, glow=None):
    mat = bpy.data.materials.new(name)
    mat.use_backface_culling = True
    tree = mat.node_tree
    shader = tree.nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    dye = tree.nodes.new("ShaderNodeVertexColor")
    dye.layer_name = "COLOR_0"
    tree.links.new(dye.outputs["Color"], shader.inputs["Base Color"])
    if glow:
        shader.inputs["Emission Color"].default_value = linear(glow)
        shader.inputs["Emission Strength"].default_value = 1.6
    return mat


FINISHES = [finish("Saltwashed enamel", .08, .62), finish("Brushed ormolu", .57, .32),
            finish("Phosphor", .22, .19, CYAN), finish("Filament", .1, .24, LEMON)]
objects = {}


def blender(p):
    return p[0], -p[2], p[1]


def cell(c, r):
    return V(((c - 7) * CELL, 0, (r - 7) * CELL))


def spots(letter):
    return [cell(c, r) for r, row in enumerate(PLAN) for c, ch in enumerate(row) if ch == letter]


def angles(n):
    return [i * tau / n for i in range(n)]


class Batch:
    def __init__(self):
        self.v, self.f, self.dye, self.mats, self.smooth = [], [], [], [], []

    def part(self, pts, faces, color, mat, smooth=False):
        base = len(self.v)
        self.v.extend(map(blender, pts))
        self.dye.extend([linear(color)] * len(pts))
        for face in faces:
            self.f.append(tuple(base + i for i in face))
            self.mats.append(mat)
            self.smooth.append(smooth and len(face) <= 4)

    def loft(self, rows, color, mat=PAINT, smooth=False, loop=False):
        # Each row runs counterclockwise looking against the sweep axis.
        n, m = len(rows[0]), len(rows)
        faces = []
        for j in range(m if loop else m - 1):
            a, b = j * n, (j + 1) % m * n
            for i in range(n):
                k = (i + 1) % n
                faces.append((a + i, a + k, b + k, b + i))
        if not loop:
            faces += [tuple(reversed(range(n))), tuple(range((m - 1) * n, m * n))]
        self.part([p for row in rows for p in row], faces, color, mat, smooth)

    def box(self, p, dims, color, mat=PAINT, bevel=0., axes=(X, Y, Z)):
        u, v, w = [a * (d / 2) for a, d in zip(axes, dims)]
        p = V(p)
        if bevel:
            b = min(bevel, min(dims) * .45)
            du, dv, dw = (a * b for a in axes)
            rows = []
            for h, cut in ((-w, True), (-w + dw, False), (w - dw, False), (w, True)):
                a, c = (u - du * .85, v - dv * .85) if cut else (u, v)
                e, f = (du * .14, dv * .14) if cut else (du, dv)
                rows.append([p + h + d for d in (-a-c+e, a-c-e, a-c+f, a+c-f,
                                                    a+c-e, -a+c+e, -a+c-f, -a-c+f)])
        else:
            rows = [[p + h + d for d in (-u-v, u-v, u+v, -u+v)] for h in (-w, w)]
        self.loft(rows, color, mat)

    def turn(self, p, axis, profile, color, mat=METAL, n=16, loop=False):
        axis = axis.normalized()
        u = axis.orthogonal().normalized()
        v = axis.cross(u)
        dirs = [u * cos(t) + v * sin(t) for t in angles(n)]
        self.loft([[V(p) + axis * h + d * r for d in dirs] for h, r in profile],
                  color, mat, True, loop)

    def rod(self, a, b, radius, color, mat=METAL, n=8, tip=None):
        axis = V(b) - V(a)
        self.turn(a, axis, [(0, radius), (axis.length, tip or radius)], color, mat, n)

    def ring(self, p, axis, r, wire, color, mat=METAL, n=28, sides=6):
        self.turn(p, axis, [(wire * sin(a), r + wire * cos(a)) for a in angles(sides)],
                  color, mat, n, True)

    def orb(self, p, size, color, mat=PAINT, n=12, rows=7):
        radii = V(size) if isinstance(size, tuple) else V((size,) * 3)
        grid = []
        for i in range(rows):
            t = (i / (rows - 1) - .5) * (pi - .09)
            grid.append([V(p) + radii * V((cos(a)*cos(t), sin(t), -sin(a)*cos(t)))
                         for a in angles(n)])
        self.loft(grid, color, mat, True)

    def emit(self, name, at=O, parent=None):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.f)
        assert not mesh.validate(verbose=True), name
        slots = sorted(set(self.mats))
        for i in slots:
            mesh.materials.append(FINISHES[i])
        mesh.polygons.foreach_set("material_index", [slots.index(i) for i in self.mats])
        mesh.polygons.foreach_set("use_smooth", self.smooth)
        attr = mesh.color_attributes.new(name="COLOR_0", type="FLOAT_COLOR", domain="POINT")
        attr.data.foreach_set("color", [x for c in self.dye for x in c])
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = parent
        obj.location = blender(at)
        objects[name] = obj
        return obj


def barnacles(b, p, scale, count):
    for i in range(count):
        a, r = 2.4 * i, scale * .78 * i ** .5
        h = scale * rng.uniform(.42, .88)
        q = p + V((cos(a)*r, 0, sin(a)*r))
        b.turn(q, Y, [(0, h), (h*.87, h*.65), (h, h*.39), (h*.46, h*.24)],
               rng.choice([IVORY, "d69978", "ffcca1"]), PAINT, 7)
        b.rod(q+Y*h*.48, q+Y*h*.58, h*.24, WOOD, PAINT, 6)


def coral(b, p, height, tangent=X):
    dye = rng.choice(["ff6658", "fc9167", "e34264", "be68bc"])
    normal = tangent.cross(Y)
    def branch(q, a, length, width, depth):
        end = q + length * (Y*cos(a) + tangent*sin(a) + normal*rng.uniform(-.25, .25))
        b.rod(q, end, width, dye, PAINT, 6, width*.72)
        if depth:
            branch(end, a*.58 + rng.uniform(.32,.95), length*.76, width*.73, depth-1)
            branch(end, a*.58 - rng.uniform(.32,.95), length*.82, width*.76, depth-1)
        else:
            b.orb(end, width, "ffca87", PAINT, 6, 4)
    branch(p, rng.uniform(-.24, .24), height*.36, height*.092, 3)


def deck():
    b = Batch()
    for r, row in enumerate(PLAN):
        for c, ch in enumerate(row):
            if ch == "#":
                continue
            at = cell(c, r)
            b.box(at-Y*.104, (CELL, .18, CELL), BLACK)
            for k in range(8):
                p = at + X * ((k - 3.5) * .3)
                cut = ((k + r) % 4 - 1.5) * .48
                for lo, hi in ((-1.2, cut), (cut, 1.2)):
                    q = p + Z*((lo+hi)*.5) - Y*.028
                    b.box(q, (.291, .056, hi-lo-.012),
                          rng.choice(["9d5642", "a86649", "b87753", "995640", "b56c47", "bd8259"]))
                    if rng.random() < .28:
                        knot = q+X*rng.uniform(-.1, .1)+Y*.029
                        if ch not in "123b" or k not in (2,3,4,5):
                            b.box(knot, (.012,.002,(hi-lo)*.58), WOOD)
                if ch in "123b" and 2 <= k <= 5:
                    continue
                for z in (cut-.057, cut+.057):
                    q = p + Z*z + Y*.001
                    b.part([q+d*.014 for d in (-X-Z,-X+Z,X+Z,X-Z)],[(0,1,2,3)],BRONZE,METAL)
    b.emit("TeakDeck")
    b = Batch()
    for r, width in [(2.02,.045), (1.86,.014), (1.2,.021), (.61,.028), (.38,.012)]:
        b.ring(Y*.009, Y, r, width, GOLD, METAL, 80)
    for i, a in enumerate(angles(16)):
        d = X*cos(a) + Z*sin(a)
        v = d.cross(Y)
        end = d*(1.84 if i%2 == 0 else 1.16)
        for side in (-1, 1):
            q = [d*.4, d*.66+v*.123*side, end]
            if side < 0:
                q.reverse()
            b.part([p+Y*.024 for p in q], [(0,1,2)], EDGE if side > 0 else TEAL, METAL)
        b.box(d*1.94+Y*.016, (.088,.012,.042), IVORY, axes=(d,Y,v))
    b.emit("CompassRose")
    # Twin inlaid runners frame the launch lane and echo the saloon sunbursts.
    b = Batch()
    for s in (-1,1):
        p = X*s*1.85 + Z*7.56
        for offset,width,color in [(0,.48,WINE),(-.23,.027,GOLD),(.23,.027,GOLD),
                                   (-.171,.012,EDGE),(.171,.012,EDGE)]:
            b.box(p+X*offset+Y*(.005 if offset else .001), (width,.006,9.6),color)
        for i in range(12):
            q = p + Z*(i-5.5)*.8 + Y*.012
            for side in (-1,1):
                a = q + Z*.24*side
                for edge in (-1,1):
                    b.rod(a,q+X*.143*edge,.009,GOLD,METAL,5)
            b.box(q,(.084,.01,.084),EDGE,METAL,axes=((X+Z).normalized(),Y,(Z-X).normalized()))
    b.emit("SaloonInlay")


def wall_edges():
    for r, row in enumerate(PLAN):
        for c, ch in enumerate(row):
            if ch == "#":
                continue
            for dc, dr in ((1,0),(0,1),(-1,0),(0,-1)):
                if PLAN[r+dr][c+dc] == "#":
                    out = X*dc + Z*dr
                    yield cell(c,r) + out*1.2, Y.cross(out), out, (c, r)


def hull():
    skin, ribs, rails, reef = Batch(), Batch(), Batch(), Batch()
    corners = {}
    for p,u,w,_ in wall_edges():
        for s in (-1,1):
            key = tuple(round(t,2) for t in p+u*s*1.2)
            corners.setdefault(key,[]).append(w)
    for j, (p, u, w, (_,r)) in enumerate(wall_edges()):
        # Positive depth is inside solid cells. Trim the ends around concave corners.
        def q(x,y,z):
            return p + u*x + Y*y + w*z
        def block(b,x,y,z,width,h,depth,dye,mat=PAINT):
            b.box(q(x,y,z), (width,h,depth), dye,mat,axes=(u,Y,w))
        # Cap angled junctions once, not twice at the same elevation.
        joins = []
        for s in (-1,1):
            key = tuple(round(t,2) for t in p+u*s*1.2)
            joins.append(any(d.dot(w)==0 for d in corners[key]))
        outer = abs(p.x) > 15 or abs(p.z) > 15 or p.z > 3.5
        broken = outer and j%5 in (1,2) or r == 12 and w == Z
        h = .41 if broken else 1.56
        # Stagger transverse coamings just above the longitudinal caps.
        h += .012 if abs(w.x) > .5 else 0
        block(skin,0,(h-1.48)/2,.24,2.399,h+1.48,.23, SEA if j%2 else "1c5361")
        block(skin,0,-.77,.25,2.398,.86,.26,RUST)
        for y, ht, dye in [(.13,.13,WOOD),(h-.15,.09,MINT),(h,.075,GOLD)]:
            block(skin,0,y,.218,2.397,ht,.265,dye,METAL)
        if not broken:
            block(skin,0,.71,.117,2.04,.87,.022,INK)
            for y in (.255,1.175):
                block(skin,0,y,.09,2.09,.031,.036,BRONZE,METAL)
            if j%3 != 1:
                center = q(0,.73,.09)
                skin.rod(center,center-w*.025,.313, "31b7c2" if j%3 else "ffb359", LIT if j%3 else WARM, 20)
                skin.ring(center-w*.014,w,.345,.046,GOLD,METAL,24,5)
                for s in (-1,1):
                    for k in range(3):
                        block(skin,s*(.69 + k*.05),.73+(k-1)*.085,.08,.52-k*.11,.035,.037,EDGE,METAL)
            else:
                for k in range(-5,6):
                    a = k*.211
                    end = q(.94*sin(a), .34+.724*cos(a), .074)
                    skin.rod(q(0,.34,.074),end,.014,GOLD,METAL,5,.034)
                skin.orb(q(0,.34,.065),(.085,.085,.085),EDGE,METAL,8,5)
        for sign in (-1,1):
            x = sign*(.983 if joins[int(sign>0)] else 1.087)
            top = (rng.uniform(.66,1.42) if broken else 1.71)
            # Frames curve inward under the waterline, exposing the double hull.
            spine = [q(x,-1.54,.82),q(x,-.8,.32),q(x,.07,.093),q(x,top,.093)]
            for a,b in zip(spine,spine[1:]):
                ribs.rod(a,b,.086,BRONZE,METAL,8)
            block(ribs,x,top*.5,.082,.115,top,.121,TEAL)
            block(ribs,x,top,.104,.18,.094,.202,GOLD,METAL)
            for k in range(4):
                block(ribs,x,top*(.16+k*.245),.017,.046,.046,.02,EDGE,METAL)
        if broken and not (r == 12 and w == Z and abs(p.x) < .01):
            for x in (-.97,0,.97):
                rails.rod(q(x,.44,.195),q(x,1.28,.195),.041,GOLD)
                rails.orb(q(x,1.29,.195),.068,EDGE,METAL,8,5)
            for y in (.84,1.26):
                rails.rod(q(-1.19,y,.195),q(1.19,y,.195),.043,BRONZE if y<1 else GOLD)
        if j%4 == 1:
            coral(reef,q(.43,h+.025,.262),rng.uniform(.42,.89),u)
            barnacles(reef,q(-.65,h+.035,.21),.071,6)
            for k in range(3):
                a = q(-.2+k*.14,h+.026,.22)
                for m in range(6):
                    b = a + u*.045*sin(k+m) - Y*(.09 if m else 0) + w*(.14 if m<2 else .02)
                    reef.rod(a,b,.044,MINT if k%2 else TEAL,PAINT,5,.03)
                    a = b
    skin.emit("LinerBulkheads")
    ribs.emit("CutawayRibs")
    rails.emit("PromenadeRails")
    reef.emit("CoralGardens")

def seabed():
    b = Batch()
    # Sculpt a shelf of shifting sand waves beneath the fractured hull.
    n = 104
    pts = []
    for j in range(n+1):
        for i in range(n+1):
            x, z = (i-n/2)*.52, (j-n/2)*.52
            a = z*3.33 + x*.73 + 1.76*sin(x*.55+z*.18)
            y = -1.45 + .14*sin(a) + .052*sin(2*a) + .23*cos(x*.54)*cos(z*.58)
            pts.append(V((x, y, z)))
    faces = []
    for j in range(n):
        for i in range(n):
            k = j*(n+1) + i
            faces.append((k,k+n+1,k+n+2,k+1))
    b.part(pts,faces,"9c9175",PAINT,True)
    for i,p in enumerate(pts):
        t = (p.y + 1.9) * .94
        b.dye[i] = tuple(a+(c-a)*t for a,c in zip(linear("346577"),linear("dec087")))
    for p, u, w, _ in wall_edges():
        if rng.random() > .18:
            continue
        q = p+w*rng.uniform(.68,1.32)-Y*1.44
        for _ in range(7):
            a = q + u*rng.uniform(-.57,.57)+w*rng.uniform(-.18,.18)
            r = rng.uniform(.13,.46)
            b.orb(a,(r,r*.92,r*1.13),rng.choice([SEA,"597a73","456477"]),PAINT,7,5)
        coral(b,q+Y*.27,1.16,u)
    b.emit("SandRidges")


def stern():
    # Cut through the fantail. Curved ribs disappear into the sand below
    # shell plating, with two missing strakes and a torn-away upper rail.
    b, rail = Batch(), Batch()
    origin = spots("S")[0] + Z*1.58
    def section(a, depth, inset=0.):
        t = max(0.,-depth)
        return origin + V((sin(a)*(3.74-.53*t*t-inset), depth,
                           cos(a)*(2.82-.46*t*t-inset)))
    count = 16
    for i in range(count+1):
        a = (i/count-.5)*pi
        levels = [-1.58,-1.11,-.69,-.21,.09,.38]
        for lo,hi in zip(levels,levels[1:]):
            b.rod(section(a,lo),section(a,hi),.076,BRONZE,METAL,8)
        b.orb(section(a,.38),.094,GOLD,METAL,8,5)
        if i == count:
            break
        nxt = a+pi/count
        for k,dye in enumerate([RUST,"923e39",SEA,INK,TEAL]):
            if i in (4,5,6,7) and k >= abs(i-6)+1:
                continue
            lo,hi = levels[k]+.009,levels[k+1]-.009
            rows = [[section(t,lo,.044),section(t,hi,.044),section(t,hi,.137),section(t,lo,.137)]
                    for t in (a,(a+nxt)*.5,nxt)]
            b.loft([list(reversed(row)) for row in rows],dye,PAINT)
            for y in [lo+.055,hi-.055]:
                b.orb(section(a+.041,y,.037),.023,EDGE,METAL,6,4)
        if i not in (4,5,6,7):
            rail.rod(section(a,.37),section(nxt,.37),.065,GOLD)
            rail.rod(section(a,.37),section(a,.96),.034,BRONZE)
            if i in (3,count-1):
                rail.rod(section(nxt,.37),section(nxt,.96),.034,BRONZE)
            for h in (.67,.96):
                rail.rod(section(a,h),section(nxt,h),.028,EDGE)
        if i in (1,3,9,11,14):
            coral(b,section(a,.36),.9,V((cos(a),0,-sin(a))))
            barnacles(b,section(a,.34),.087,6)
    b.box(origin-Y*.093+Z*.21,(2.47,.186,1.29),WOOD,PAINT,.049)
    for s in (-1,1):
        p = origin + X*s*.94
        b.turn(p,Y,[(0,.19),(.09,.19),(.15,.119),(.39,.119),(.41,.18),(.48,.18)],TEAL)
        for h in (.17,.228,.286):
            b.ring(p+Y*h,Y,.139,.029,EDGE,PAINT,20)
        # Torn longitudinal stringers run back into the wreck.
        for i in range(3):
            a = origin+X*s*(1.16+.68*i)
            b.rod(a-Y*.081,a+Z*(1.63-.385*i)-Y*(.33+.12*i),.093,WOOD,PAINT,6)
    b.emit("FantailCutaway")
    rail.emit("SternRail")


def helm():
    b = Batch()
    # Binnacle on the far side of the stern rail facing the pilot at launch.
    b.turn(O,Y,[(0,.4),(.1,.4),(.17,.29),(.82,.2),(1.08,.26),(1.19,.18)],TEAL,PAINT,20)
    mid = Y*1.03-Z*.245
    b.rod(mid-Z*.145,mid+Z*.21,.135,GOLD,METAL,20)
    b.ring(mid,Z,.624,.058,WOOD,METAL,48)
    for r in (.56,.68,.165):
        b.ring(mid,Z,r,.019,EDGE,METAL,40)
    for a in angles(10):
        d = X*cos(a)+Y*sin(a)
        b.turn(mid,d,[(.106,.047),(.211,.071),(.26,.048),(.48,.031),(.56,.054),
                      (.69,.051),(.75,.036),(.83,.056),(.91,.028)],"bb6737",PAINT,10)
        for r in (.227,.69,.84):
            b.rod(mid+d*r,mid+d*(r+.038),.057,GOLD)
        b.orb(mid+d*.623-Z*.06,.029,EDGE,METAL,8,4)
    b.orb(mid-Z*.152,(.094,.094,.044),CYAN,LIT)
    for s in (-1,1):
        coral(b,X*s*.46+Y*.47-Z*.195,.42)
        for k in range(4):
            a = mid + X*s*(.37+k*.062) - Y*(.48-.066*k)
            for j in range(6):
                v = a - Y*.104 + X*.046*sin(k+j)
                b.rod(a,v,.042,MINT,PAINT,5,.024)
                a = v
    b.emit("CaptainsWheel",spots("S")[0]+Z*1.96)


def salon():
    b = Batch()
    for p in spots('p'):
        b.turn(p,Y,[(0,.52),(.09,.52),(.18,.44),(.27,.4),(1.59,.33),
                    (1.74,.424),(1.9,.516),(1.98,.516)],"e3c794",PAINT,24)
        for h,r in [(.08,.51),(.21,.43),(1.6,.37),(1.85,.5),(1.98,.51)]:
            b.ring(p+Y*h,Y,r,.029,GOLD)
        for a in angles(16):
            d = X*cos(a)+Z*sin(a)
            b.rod(p+d*.402+Y*.249,p+d*.335+Y*1.6,.021,BRONZE,METAL,6)
        b.rod(p+Y*1.985,p+Y*2.01,.39,SEA,PAINT,24)
        barnacles(b,p+Y*2.01,.091,7)
    top = cell(1,1)
    for k in range(8):
        h = .064*(8-k)
        p = top - X*.57 + Z*(k*.5-.93)
        b.box(p+Y*h*.5,(1.23,h,.495),WINE)
        b.box(p+Y*h+Z*.212,(1.228,.023,.06),GOLD,METAL)
        for s in (-1,1):
            b.box(p+Y*h+X*s*.53,(.1,.016,.491),BRONZE,METAL)
    # Low service desk remains passable after the bell has been taken.
    for k in range(4):
        p = cell(13,10)+X*.82+Z*(k*1.12-.47)
        b.box(p+Y*.228,(.716,.456,1.11),WOOD,PAINT,.044)
        b.box(p+Y*.473,(.755,.054,1.118),GOLD,METAL,.017)
        b.box(p+Y*.51,(.747,.028,1.114),TEAL)
        for i in range(3):
            b.box(p+X*.02+Z*(i-1)*.31+Y*.531,(.495,.021,.24),WINE)
    b.emit("GrandSalon")
    b = Batch()
    for r,h in [(.92,.24),(.8,.45),(.51,.72),(.27,1.03)]:
        b.ring(Y*h,Y,r,.043,GOLD)
        for a in angles(12):
            d = X*cos(a)+Z*sin(a)
            b.rod(Y*h+d*r,Y*(h+.36)+d*r*.57,.023,BRONZE,METAL,6)
            b.orb(Y*(h-.103)+d*r,(.055,.126,.055),IVORY,WARM,6,5)
    b.turn(O,Y,[(0,.35),(.17,.27),(.31,.09),(1.27,.081),(1.4,.18),(1.49,.063)],GOLD)
    b.emit("CrystalChandelier",spots("c")[0])
    b = Batch()
    for i,a in enumerate(angles(32)):
        d = X*cos(a)+Z*sin(a)
        b.box(d*1.04+Y*.014,(.16,.028,.148),GOLD if i%4 else CYAN,
              METAL if i%4 else LIT,axes=(d,Y,d.cross(Y)))
    b.ring(Y*.022,Y,.91,.021,EDGE)
    for i in range(3):
        for s in (-1,1):
            b.rod(Z*(-1.45-i*.53)+Y*.025,Z*(-1.75-i*.53)+X*s*.38+Y*.025,.034,CYAN,LIT)
    b.emit("SalvageDock",spots("S")[0])


def bathysphere():
    b = Batch()
    yellow = "ffab22"
    b.orb(O,(.366,.373,.358),yellow,PAINT,36,21)
    for h,r in [(0,.362),(.229,.288),(-.228,.288)]:
        b.ring(Y*h,Y,r,.018,BRONZE,METAL,40)
    for a in angles(8):
        d = X*cos(a)+Z*sin(a)
        for h in (-.216, .216):
            b.orb(d*.306+Y*h,.014,EDGE,METAL,8,4)
    for s in (-1,1):
        # Twin drop tanks, skids and copper pipework.
        p = X*s*.281-Y*.178
        b.orb(p,(.082,.089,.237),TEAL,PAINT,16,9)
        for z in (-.106,.106):
            b.ring(p+Z*z,Z,.082,.012,EDGE,METAL,16)
            b.rod(p+Z*z,p+Z*z-Y*.132,.024,BRONZE)
        b.rod(p-Z*.206-Y*.132,p+Z*.206-Y*.132,.023,GOLD)
        b.rod(p-Z*.206-Y*.132,p-Z*.264-Y*.087,.022,GOLD)
        b.rod(p+Z*.202,p+Z*.268,.046,BRONZE)
        b.rod(p+Z*.268,p+Z*.276,.034,CYAN,LIT)
    # Layered bull's-eyes, including the upward-facing pilot's dome.
    for d in (X,-X,Y,-Z):
        u = d.orthogonal().normalized()
        v = d.cross(u)
        r = .198 if d == Y else .151
        b.turn(O,d,[(.296,r*1.13),(.34,r*1.07),(.355,r),(.362,r*.82)],GOLD,METAL,28)
        b.ring(d*.363,d,r*.78,.016,INK,METAL)
        b.turn(O,d,[(.36,r*.76),(.386,r*.62),(.404,r*.37),(.412,.018)],"175e81",METAL,28)
        b.ring(d*.381,d,r*.67,.006,CYAN,LIT)
        for a in angles(12):
            b.orb((u*cos(a)+v*sin(a))*r*.94+d*.357,.012,EDGE,METAL,7,4)
        b.orb(d*.402+u*.044+v*.018,(.018,.017,.019),IVORY,WARM,8,5)
    b.rod(Z*.315,Z*.44,.076,BRONZE,METAL,16)
    b.ring(Z*.408,Z,.189,.019,TEAL,METAL,32)
    for a in angles(4):
        d = X*cos(a)+Y*sin(a)
        b.rod(Z*.342+d*.045,Z*.408+d*.19,.015,BRONZE)
    b.turn(O,-Y,[(.292,.16),(.369,.147),(.39,.096)],TEAL,METAL)
    b.rod(-Y*.376,-Y*.376-Z*.225,.054,BRONZE)
    b.orb(-Y*.376-Z*.225,.055,EDGE,METAL)
    pod = b.emit("Bathysphere",spots("S")[0]-Z*.2+Y*1.68)
    b = Batch()
    b.turn(O,-Z,[(-.122,.066),(-.042,.088),(-.03,.103),(0,.103)],BRONZE,METAL,24)
    b.ring(O,Z,.092,.014,EDGE,METAL)
    b.orb(O,(.084,.084,.028),LEMON,WARM,24,10)
    b.emit("SearchlightLens",V((0,.206,-.383)),pod)
    b = Batch()
    for a in angles(5):
        d = X*cos(a)+Y*sin(a)
        v = Z.cross(d)
        b.loft([[d*r+v*(off+w*k)+Z*(w*k*.26+t) for k,t in
                 ((-1,-.007),(1,-.007),(1,.007),(-1,.007))]
                for r,off,w in [(.026,0,.014),(.125,.014,.047),(.166,.04,.024)]], GOLD,METAL)
    b.rod(-Z*.028,Z*.039,.05,EDGE,METAL,14)
    b.emit("Screw",Z*.408,pod)
    # Telescoping ram runs from the keel swivel down to the crosshead.
    b = Batch()
    b.turn(O,-Y,[(0,.046),(.19,.046),(.2,.034),(.9,.034),(.91,.048),(1,.048)],GOLD)
    b.emit("GrappleRam")
    b = Batch()
    b.box(O,(.282,.066,.083),TEAL,METAL,.018)
    for s in (-1,1):
        b.rod(X*s*.111-Z*.053,X*s*.111+Z*.053,.041,EDGE,METAL,12)
    head = b.emit("Crosshead")
    for s,name in [(-1,"PortPincer"),(1,"StarboardPincer")]:
        b = Batch()
        path = [O,X*s*.029-Y*.072,X*s*.013-Y*.129,-X*s*.062-Y*.162]
        for a,c in zip(path,path[1:]):
            b.rod(a,c,.027,BRONZE if a == O else GOLD,METAL,8,.019)
            b.orb(c,.021,EDGE if c==path[-1] else GOLD,METAL,8,5)
        b.rod(-Z*.062,Z*.062,.022,INK,METAL,12)
        b.emit(name,X*s*.111,head)
    head.location = blender(V((0,1.18,11.575)))
    ram = objects["GrappleRam"]
    ram.location = blender(V((0,1.304,11.575)))
    ram.scale.z = .124


def grille():
    # A folding hotel grille in the doorway's local frame. Its three inset
    # enamel lock faces light independently, while the keyholes stay dark.
    b = Batch()
    for i in range(-4, 5):
        x = X * (.28 * i)
        b.turn(x, Y, [(0,.043),(.25,.043),(.31,.022),(1.07,.022),(1.16,.042),
                      (1.31,.042),(1.39,.022),(1.97,.022),(2.05,.044),(2.2,.044)], GOLD, n=10)
        for y in (.25,1.07,1.39,1.97):
            b.rod(x+Y*(y-.023), x+Y*(y+.023), .047, EDGE, n=10)
        if i == 4:
            continue
        for y, span in ((.65,.29),(1.68,.21)):
            # Repeating diamond lights between the fluted uprights.
            p = x+X*.14+Y*y
            for s in (-1,1):
                for d in (-1,1):
                    b.rod(p+X*(.14*s),p+Y*(span*d),.013,BRONZE,n=6)
            b.orb(p+Y*span,(.033,.055,.033),GOLD,METAL,8,5)
    for y in (.12,1.23,2.1):
        b.box(Y*y,(2.39,.155,.117),SEA,PAINT,.019)
        for s in (-1,1):
            b.box(Y*(y+s*.077),(2.395,.028,.143),GOLD,METAL,.008)
            for i in range(-4,5):
                b.rod(V((i*.28,y,.056*s)), V((i*.28,y,.072*s)),.023,EDGE)
    for i in (-1,0,1):
        p = X*(i*.56)+Y*1.23
        b.turn(p,Z,[(-.105,.159),(-.074,.187),(.074,.187),(.105,.159)],BRONZE,n=24)
        for s in (-1,1):
            b.ring(p+Z*(s*.103),Z,.15,.018,EDGE,n=24)
            b.rod(p+Z*(s*.124),p+Z*(s*.136),.041,BLACK,n=16)
            b.box(p+Z*(s*.13)-Y*.043,(.035,.076,.012),BLACK)
    assert all(abs(v[0]) <= CELL*.5 and 0 <= v[2] <= 2.201 for v in b.v)
    gate = b.emit("DeskGrille",spots("G")[0])
    for i in range(3):
        b = Batch()
        b.turn(O,Z,[(-.123,.122),(-.102,.139),(.102,.139),(.123,.122)],TEAL,PAINT,24)
        b.emit(f"Lock{i}",X*((i-1)*.56)+Y*1.23,gate)


def relics():
    b = Batch()
    b.box(Y*.033,(.726,.066,.406),WOOD,PAINT,.015)
    for s in (-1,1):
        b.box(X*s*.341+Y*.124,(.044,.133,.394),WINE)
        b.box(Z*s*.18+Y*.124,(.642,.133,.039),WINE)
        for z in (-.182,.182):
            b.box(V((s*.342,.127,z)),(.057,.143,.055),GOLD,METAL,.009)
        for z in (-.201,.201):
            b.box(V((s*.202,.111,z)),(.062,.184,.013),GOLD,METAL)
            for h in (.058,.146):
                b.orb(V((s*.202,h,z*1.035)),.012,EDGE,METAL,7,4)
        b.ring(X*s*.377+Y*.113,X,.054,.009,EDGE,METAL,12)
        b.rod(X*s*.35+Y*.163,X*s*.388+Y*.163,.016,GOLD)
        for y in (.026,.184):
            b.box(V((0,y,s*.201)),(.731,.023,.012),BRONZE,METAL)
        b.rod(X*s*.174+Y*.2-Z*.208,X*s*.279+Y*.2-Z*.208,.017,GOLD)
    b.box(V((0,.125,.215)),(.11,.126,.027),EDGE,METAL,.013)
    b.orb(V((0,.132,.231)),(.021,.029,.008),INK)
    for i in range(4):
        barnacles(b,V((-.312+i*.036,.05,.217)),.019,6)
    chest = b.emit("RelicTrunk",spots("1")[0])
    # Barrel lid swept from its back hinge. Local +Z lifts with negative X rotation.
    b = Batch()
    def arch(x, r):
        base = .009 if r == .2 else .005
        return [V((x,r*.57*sin(t)+base,.208+r*cos(t))) for t in
                [pi*i/14 for i in range(15)]]
    for a,c,r,dye in [(-.363,.363,.2,WOOD),(-.368,-.34,.208,GOLD),
                       (.34,.368,.208,GOLD),(-.232,-.172,.207,GOLD),(.172,.232,.207,GOLD)]:
        b.loft([arch(a,r)[::-1],arch(c,r)[::-1]],dye,METAL if dye==GOLD else PAINT)
    for x in (-.202,.202):
        for p in arch(x,.208)[2::3]:
            b.orb(p,.011,EDGE,METAL,8,4)
    for k in range(3):
        barnacles(b,V((-.31+.034*k,.102,.238+.028*k)),.028,7)
    b.emit("BarrelLid",Y*.20-Z*.208,chest)
    b = Batch()
    b.box(O,(.587,.045,.281),WINE,PAINT,.014)
    for s in (-1,1):
        b.box(Z*s*.133+Y*.021,(.569,.009,.011),EDGE,METAL)
    tray = b.emit("VelvetTray",Y*.104,chest)
    b = Batch()
    p = Y*.049
    b.ring(p-X*.134,Y,.092,.024,EDGE,METAL)
    b.ring(p-X*.134,Y,.065,.008,GOLD,METAL)
    b.rod(p-X*.047,p+X*.239,.023,GOLD,METAL,12)
    for x in (.02,.149,.206):
        b.rod(p+X*x,p+X*(x+.018),.031,EDGE,METAL,12)
    for x in (.129,.203):
        b.box(p+X*x+Z*.057,(.042,.039,.091),EDGE,METAL,.007)
    b.emit("RoomKey",O,tray)
    b = Batch()
    b.turn(O,Y,[(0,.404),(.045,.432),(.113,.388),(.329,.389),(.365,.426),(.385,.426)],WINE,PAINT,32)
    for h in (.066,.332):
        b.ring(Y*h,Y,.404,.019,GOLD)
    b.emit("BellPlinth",spots("b")[0])
    b = Batch()
    b.turn(O,Y,[(0,.196),(.024,.219),(.047,.212),(.06,.184)],WOOD,PAINT,32)
    b.turn(O,Y,[(.059,.174),(.084,.188),(.15,.163),(.192,.12),(.217,.077),(.221,.043)],GOLD,METAL,32)
    b.ring(Y*.067,Y,.181,.012,EDGE)
    b.rod(Y*.219,Y*.312,.028,BRONZE,METAL,16)
    b.turn(O,Y,[(.302,.05),(.318,.063),(.337,.059),(.342,.026)],EDGE,METAL,20)
    b.emit("HotelBell",spots("b")[0]+Y*.385)


def validate():
    data = OUT.read_bytes()
    assert data[:4] == b"glTF" and len(data) == struct.unpack_from("<I",data,8)[0]
    gltf = json.loads(data[20:20+struct.unpack_from("<I",data,12)[0]])
    assert set(objects) == {node["name"] for node in gltf["nodes"]}
    count = 0
    for mesh in gltf["meshes"]:
        for part in mesh["primitives"]:
            assert {"POSITION","NORMAL","COLOR_0"} <= part["attributes"].keys()
            count += gltf["accessors"][part["indices"]]["count"]//3
    print("GLB", len(data), "bytes", count, "triangles", list(objects))
    # Check moving geometry in the model's horizontal contact disc.
    bpy.context.view_layer.update()
    pod = objects["Bathysphere"]
    from mathutils import Matrix
    for obj in [pod, *pod.children]:
        transform = pod.matrix_world.inverted() @ obj.matrix_world
        radius = max((transform @ v.co).length for v in obj.data.vertices)
        print(obj.name, "bounding radius", radius)
        assert radius < .5
    assert min(v.co.z for v in objects["RelicTrunk"].data.vertices) == 0
    lid = objects["BarrelLid"]
    high = max((Matrix.Rotation(-i*.01, 3, 'X') @ v.co).z + .2
               for i in range(181) for v in lid.data.vertices)
    print("Maximum lid height",high)
    bell = objects["HotelBell"]
    rim = max(v.co.xy.length for v in bell.data.vertices)
    assert rim + .225 < .5
    assert high < 1.18 - .434
    for name in ("PortPincer","StarboardPincer"):
        jaw = objects[name]
        sign = 1 if jaw.location.x > 0 else -1
        for step in range(75):
            swing = Matrix.Rotation(-sign*step*.01, 3, 'Y')
            for v in jaw.data.vertices:
                tip = jaw.location + swing @ v.co
                # Open and closed tips stay inside the body's collision disc.
                assert (tip.xy + V((0,.225))).length < .5
                # Bell stem and push button in the grip frame.
                height = tip.z + .434
                if height <= .342:
                    assert tip.xy.length >= (.063 if height >= .302 else .028) - 1.e-5
    for name in ("CaptainsWheel", "CoralGardens", "PromenadeRails", "LinerBulkheads",
                 "CutawayRibs", "GrandSalon", "SandRidges", "FantailCutaway", "SternRail"):
        obj = objects[name]
        for v in obj.data.vertices:
            x, neg_z, y = v.co + obj.location
            if y < .69:
                continue
            c, r = round(x/CELL)+7, round(-neg_z/CELL)+7
            if not (0 <= r < len(PLAN) and 0 <= c < len(PLAN[0])) or PLAN[r][c] == "#":
                continue
            local = V((x,0,-neg_z)) - cell(c,r)
            if PLAN[r][c] == "p" and local.length <= .55:
                continue
            assert max(abs(local.x),abs(local.z)) >= 1.1999, (name, c, r, v.co)


def preview():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 6
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.render.resolution_x,scene.render.resolution_y = 1080,720
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Water")
    scene.world.color = (.16,.34,.45)
    def aim(obj, at, target):
        obj.location = blender(at)
        obj.rotation_euler = (V(blender(target))-obj.location).to_track_quat('-Z','Y').to_euler()
    for p, tint, energy in [((-6,9,-5),(1,.83,.56),2100),((4,7,5),(.4,.88,1),1800)]:
        bpy.ops.object.light_add(type="AREA")
        light = bpy.context.object
        aim(light,p,O)
        light.data.energy = energy
        light.data.color = tint
        light.data.shape = 'DISK'
        light.data.size = 6
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    scene.camera.data.lens = 44
    def shot(name, at, target):
        aim(scene.camera, at, target)
        scene.render.filepath = str(Path(tempfile.gettempdir()) / ("grand_"+name+".png"))
        print("Render",scene.render.filepath)
        bpy.ops.render.render(write_still=True)
    shot("deck",(8,15,18),(0,.3,1))
    shot("stern",(-5,7.5,21),(0,.75,13.68))
    shot("pilot",(1.92,2.92,9.53),(0,1.34,11.74))
    objects["HotelBell"].location = blender(V((0,1.18-.434,11.575)))
    shot("haul",(.88,1.32,10.33),(0,1.17,11.68))
    light.location = blender((-11, 3.5, -10.1))
    light.data.energy = 225
    light.data.size = 2.5
    objects["BarrelLid"].rotation_euler.x = -1.78
    objects["VelvetTray"].location.z = .38
    post = Batch()
    post.rod(Y*.066,Y*.361,.046,BRONZE,METAL,12)
    post.emit("PreviewSupport",spots("1")[0])
    shot("relic",(-11.04,.95,-10.58),(-12,.29,-12))


deck()
hull()
stern()
seabed()
helm()
salon()
bathysphere()
relics()
grille()
OUT.parent.mkdir(exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT),export_format="GLB",export_yup=True,
                          export_vertex_color="ACTIVE",export_texcoords=False,
                          export_animations=False,export_cameras=False,export_lights=False)
validate()
if "--render" in sys.argv:
    preview()
