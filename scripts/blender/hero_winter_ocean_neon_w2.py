"""Blender 5.3 scenery for Winter Garden, Ocean Terminal and Neon Arena.

Dimensions use game coordinates (Y up, +Z toward the viewer). Each named
variant exports as a separate mesh at the origin for placement by the maps.
"""

from functools import lru_cache
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random
import json
import struct
import sys

import bmesh
import bpy
from mathutils import Vector

SCRIPT = Path(__file__).resolve()
sys.dont_write_bytecode = True
sys.path.insert(0, str(SCRIPT.parent))
from prop_mesh import material, point

OUTPUT = SCRIPT.parents[2] / "assets" / "props" / "rebuild"
X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))
SIDES = (-1, 1)


@lru_cache(maxsize=None)
def finish(name, rgb, metal=0.0, rough=0.46, glow=0.0, alpha=1.0):
    result = material(name, rgb, metal, rough, glow)
    result.node_tree.nodes.get("Principled BSDF").inputs["Alpha"].default_value = alpha
    return result


def palette():
    return {
        "brass": finish("Polished brass", "E5A746", .72, .27),
        "gilt": finish("Champagne metal", "FFD887", .62, .22),
        "bronze": finish("Dark bronze", "905330", .54, .34),
        "silver": finish("Satin chrome", "BBC9D6", .74, .25),
        "iron": finish("Blackened steel", "253747", .52, .33),
        "rubber": finish("Rubber and ribbed tread", "151C25", 0, .71),
        "ivory": finish("Warm porcelain", "F6E6CD", .05, .29),
        "navy": finish("Midnight enamel", "193451", .31, .29),
        "teal": finish("Marine enamel", "167E7D", .35, .27),
        "amber": finish("Amber lamp", "FFD889", .06, .25, .78),
        "cyan": finish("Ice blue neon", "59EFFF", .12, .25, 1.45),
        "pink": finish("Rose neon", "FF50A2", .12, .25, 1.45),
        "mint": finish("Jade neon", "63FFC6", .12, .25, 1.4),
        "violet": finish("Lavender neon", "AA86FF", .12, .26, 1.2),
        "glass": finish("Smoked ocean glass", "64B8D2", .19, .17, .08, .36),
    }


M = palette()


def rounded(width, depth, radius, steps=3):
    radius = min(radius, width * .48, depth * .48)
    points = []
    for i, (sx, sz) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for j in range(steps + 1):
            a = (i + j / steps) * pi / 2
            points.append((sx * (width / 2 - radius) + radius * cos(a),
                           sz * (depth / 2 - radius) + radius * sin(a)))
    return points


class Model:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.materials = []
        self.face_finishes = []
        self.smooth = []

    def add(self, vertices, faces, mat, smooth=False):
        start = len(self.vertices)
        self.vertices.extend(tuple(v) for v in vertices)
        if mat not in self.materials:
            self.materials.append(mat)
        index = self.materials.index(mat)
        self.faces.extend(tuple(start + i for i in face) for face in faces)
        self.face_finishes.extend([index] * len(faces))
        self.smooth.extend([smooth] * len(faces))

    def loft(self, rings, mat, smooth=False, caps=True, loop=False):
        count = len(rings[0])
        faces = []
        for i in range(len(rings) if loop else len(rings) - 1):
            other = (i + 1) % len(rings)
            for j in range(count):
                end = (j + 1) % count
                faces.append((i * count + j, i * count + end,
                              other * count + end, other * count + j))
        if caps and not loop:
            faces.extend((tuple(reversed(range(count))),
                          tuple(range((len(rings) - 1) * count, len(rings) * count))))
        self.add([v for ring in rings for v in ring], faces, mat, smooth)

    def prism(self, center, contour, depth, mat, u=X, v=Y, bevel=0.0, smooth=False):
        center = Vector(center)
        normal = u.cross(v)
        shrink = max(.7, 1 - bevel / max(max(abs(x) for x, _ in contour), .01))
        sections = [(-depth / 2, 1), (depth / 2, 1)]
        if bevel:
            lip = min(bevel, depth * .35)
            sections = [(-depth / 2, shrink), (-depth / 2 + lip, 1),
                        (depth / 2 - lip, 1), (depth / 2, shrink)]
        self.loft([[center + a*k*u + b*k*v + normal*h for a, b in contour]
                   for h, k in sections], mat, smooth)

    def box(self, center, size, mat, radius=.02, u=X, v=Z):
        w, h, d = size
        self.prism(center, rounded(w, d, radius) if radius else
                   [(w/2, d/2), (-w/2, d/2), (-w/2, -d/2), (w/2, -d/2)],
                   h, mat, u, v, radius * .55)

    def bar(self, start, end, width, mat, depth=None):
        start, end = Vector(start), Vector(end)
        tangent = (end - start).normalized()
        normal = tangent.cross(Z).normalized() if abs(tangent.dot(Z)) < .95 else X
        self.box((start + end) / 2, (width, (end-start).length, depth or width),
                 mat, width*.12, normal, normal.cross(tangent))

    def tube(self, path, radii, mat, count=8, loop=False):
        path = [Vector(p) for p in path]
        rings = []
        for i, (p, radius) in enumerate(zip(path, radii)):
            if loop:
                t = (path[(i+1) % len(path)] - path[i-1]).normalized()
            else:
                t = (path[min(i+1, len(path)-1)] - path[max(i-1, 0)]).normalized()
            u = t.cross(Y).normalized() if abs(t.dot(Y)) < .98 else t.cross(X).normalized()
            v = t.cross(u)
            rings.append([p + radius * (u*cos(j*tau/count) + v*sin(j*tau/count))
                          for j in range(count)])
        self.loft(rings, mat, True, loop=loop)

    def rod(self, a, b, radius, mat, tip=None, count=10):
        self.tube((a, b), (radius, radius if tip is None else tip), mat, count)

    def turn(self, center, profile, mat, axis=Y, count=32, loop=False, modulation=None):
        center = Vector(center)
        u = axis.cross(Z).normalized() if abs(axis.dot(Z)) < .95 else X
        v = axis.cross(u)
        rings = []
        for row, (radius, level) in enumerate(profile):
            ring = []
            for i in range(count):
                a = i*tau/count
                r, h = modulation(a, row, radius, level) if modulation else (radius, level)
                ring.append(center + axis*h + r*(u*cos(a) + v*sin(a)))
            rings.append(ring)
        self.loft(rings, mat, True, loop=loop)

    def disk(self, center, radius, depth, mat, axis=Y, count=24):
        rim = min(.10*depth, .09*radius)
        self.turn(center, [(radius-rim, -depth/2), (radius, -depth/2+rim),
                           (radius, depth/2-rim), (radius-rim, depth/2)], mat, axis, count)

    def ring(self, center, radius, wire, mat, axis=Y, count=36):
        self.turn(center, [(radius+wire*cos(i*tau/6), wire*sin(i*tau/6))
                           for i in range(6)], mat, axis, count, True)

    def oval(self, center, radii, mat, count=12, rows=7, warp=0.0, seed=0, axes=(X, Y, Z)):
        center = Vector(center)
        rng = Random(seed)
        rings = []
        for j in range(1, rows):
            b = j*pi/rows
            ring = []
            for i in range(count):
                a = i*tau/count
                change = 1 + rng.uniform(-warp, warp)
                coords = (sin(b)*cos(a), cos(b), sin(b)*sin(a))
                ring.append(center + sum((c*r*change*u for c,r,u in zip(coords,radii,axes)), Vector((0,0,0))))
            rings.append(ring)
        self.loft(rings, mat, warp < .12)

    def text(self, words, at, height, mat, max_width=None):
        curve = bpy.data.curves.new(words, "FONT")
        curve.body = words
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        curve.size = height
        curve.extrude = min(.008, height*.045)
        obj = bpy.data.objects.new(words, curve)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.update()
        scale = min(1, max_width / obj.dimensions.x) if max_width else 1
        geometry = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        self.add([(at[0]+v.co.x*scale, at[1]+v.co.y, at[2]+v.co.z) for v in geometry.vertices],
                 [tuple(face.vertices) for face in geometry.polygons], mat)
        bpy.data.meshes.remove(geometry)
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.curves.remove(curve)

    def build(self, name):
        raw = bpy.data.meshes.new(name)
        raw.from_pydata([point(v) for v in self.vertices], [], self.faces)
        for mat in self.materials:
            raw.materials.append(mat)
        for polygon, index, smooth in zip(raw.polygons, self.face_finishes, self.smooth):
            polygon.material_index = index
            polygon.use_smooth = smooth
        if raw.validate():
            raise ValueError(f"Invalid mesh topology: {name}")
        edit = bmesh.new()
        edit.from_mesh(raw)
        bmesh.ops.recalc_face_normals(edit, faces=list(edit.faces))
        edit.to_mesh(raw)
        edit.free()
        raw.update()
        obj = bpy.data.objects.new(name, raw)
        bpy.context.collection.objects.link(obj)
        obj.select_set(True)
        return obj


def arc(k, center, u, v, r, mat, start=0, stop=pi, steps=18):
    path = [Vector(center) + u*cos(a) + v*sin(a)
            for a in (start+(stop-start)*j/steps for j in range(steps+1))]
    k.tube(path, [r]*len(path), mat)


def star(k, center, radius, mat, u=X, v=Y, depth=.026):
    outline = [(cos(a)*r, sin(a)*r) for i in range(10)
               for a, r in [(pi/2+i*pi/5, radius*(1 if i%2==0 else .43))]]
    k.prism(center, outline, depth, mat, u, v, depth*.16)


def export(stem, variants):
    bpy.ops.object.select_all(action="DESELECT")
    for name, model in variants.items():
        if not model.faces:
            raise ValueError(f"Empty export {stem}/{name}")
        model.build(name)
    path = OUTPUT / (stem + ".glb")
    status = bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                                      export_texcoords=False, export_normals=True, export_cameras=False,
                                      export_lights=False, export_apply=False)
    data = path.read_bytes()
    magic, version, length, size, kind = struct.unpack_from("<4sIIII", data)
    gltf = json.loads(data[20:20+size])
    names = {node["name"] for node in gltf["nodes"] if "mesh" in node}
    if (status != {"FINISHED"} or (magic, version, length, kind) != (b"glTF", 2, len(data), 0x4E4F534A)
            or names != variants.keys() or len(gltf["meshes"]) != len(variants)):
        raise ValueError(f"Unexpected GLB structure: {path}")
    print(f"VERIFIED {path.name} {length:,} bytes ({', '.join(sorted(names))})", flush=True)
    for obj in list(bpy.context.selected_objects):
        raw = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(raw)


# Winter Garden

SNOW = finish("Blue shadow snow", "E9F2FF", 0, .82)
FRESH = finish("Fresh snow highlights", "FFF8F5", 0, .73)
BARK = finish("Warm larch heartwood", "734433", 0, .73)
BOUGHS = [finish("Needles " + str(i), rgb, 0, .78)
          for i, rgb in enumerate(("173F40", "245C50", "326A62", "244E51"))]


def pine(variant, distant=False):
    k = Model()
    rng = Random(819 + variant)
    height = (.84, 1, 1.16)[variant]
    spread = (.29, .255, .218)[variant] * height
    k.rod((0, 0, 0), (.012, height*.94, -.006), .033, BARK, .004)
    for tier in range(7):
        t = tier/7
        roots = .17 + .775*t
        count = ((6, 6, 5, 5, 4, 4, 3) if distant else (8, 7, 7, 6, 6, 5, 4))[tier]
        for j in range(count):
            a = j*tau/count + tier*1.17 + rng.uniform(-.17, .17)
            d = Vector((cos(a), 0, sin(a)))
            wing = d.cross(Y)
            reach = spread*(1-.77*t)*rng.uniform(.81, 1.16)
            foot = Y*height*(roots+rng.uniform(-.024,.024))
            k.rod(foot, foot+d*reach*.96-Y*.064*(1-t), .009*(1-.55*t), BARK, .002, 6)
            for fork in range(2 if distant else 3):
                reach_factor = .82 if fork == 0 else .64
                side = 0 if fork == 0 else (-1 if fork == 1 else 1)
                core = foot+d*reach*(.45+fork*.076)+wing*reach*.24*side
                core.y += (-.023 + rng.uniform(-.014,.014))*(1-.55*t)
                radii = (reach*reach_factor, .077*(1-.46*t)*height, reach*(.28 if fork else .36))
                detail = (7,4) if distant else (9,5)
                k.oval(core, radii, BOUGHS[(tier+j+fork)%4], *detail, .095, j+13*tier+fork, (d,Y,wing))
                if (tier*3+j+fork)%7 != 0:
                    cap = core-Y*.004+d*reach*.05+Y*radii[1]*.68
                    k.oval(cap, (radii[0]*.89, radii[1]*.51, radii[2]*.87),
                           FRESH if (tier+j)%3 else SNOW, *detail, .13, j+5*tier, (d,Y,wing))
    k.oval((.007,height*.924,0), (spread*.22,height*.084,spread*.21), BOUGHS[2], 10, 7, .12, 8)
    k.oval((.009,height*.95,.006), (spread*.17,height*.057,spread*.16), FRESH, 10, 7, .08, 9)
    return k


def chalet(variant):
    k = Model()
    rng = Random(41+variant)
    w,d,eave,ridge = [(4.32,3.59,2.43,4.06),(4.44,3.38,2.32,3.84),(3.91,3.73,2.59,4.22)][variant]
    plaster = finish("Chalet lime plaster " + str(variant), ("F3DAB3","F4E6D4","E6BF99")[variant], 0, .85)
    board = finish("Split larch siding " + str(variant), ("8D543C","AD6546","775044")[variant], 0, .72)
    slate = finish("Chalet dry stone", "777383", 0, .89)
    shutters = finish("Carved chalet shutters " + str(variant), ("8F323A","326D66","354B74")[variant], 0, .5)
    k.box((0,.16,0),(w,.32,d),slate,.10)
    k.box((0,(.29+eave)/2,0),(w-.09,eave-.29,d-.085),plaster,.06)
    k.prism((0,eave,0),[(-w/2,-.09),(w/2,-.09),(0,ridge-eave)],d-.09, board)
    for s in SIDES:
        z = s*d/2
        for level in [.36, 1.27, eave-.08]:
            k.box((0,level,z), (w,.105,.095), BARK,.017)
        for x in (-w*.46, -w*.156, w*.156, w*.46):
            k.box((x,1.37,z),(.124,2.11,.105),BARK,.014)
            k.bar((x,.45,z),(x+(.40 if x<0 else -.40),1.22,z),.09,BARK)
        k.box((0, .8, z),(.76,1.20,.10),BARK,.05)
        for x in (-w*.30, w*.30):
            for level in (.88, 1.82):
                k.box((x,level,z+s*.06),(.72,.72,.102),BARK,.045)
                k.box((x,level,z+s*.119),(.52,.53,.049),M["amber"],.025)
                k.box((x,level,z+s*.151),(.046,.58,.022),BARK,.005)
                k.box((x,level,z+s*.151),(.565,.045,.023),BARK,.005)
                for a in SIDES:
                    k.box((x+a*.409,level,z+s*.111),(.16,.64,.067),shutters,.022)
                k.box((x,level-.39,z+s*.172),(.81,.153,.24),board,.028)
                for i in range(5):
                    p = (x+(i-2)*.132,level-.286+rng.uniform(-.015,.09),z+s*.216)
                    k.oval(p,(.10,.085,.081),BOUGHS[i%4],8,4,.09,i)
                    k.oval(Vector(p)+Y*.057,(.051,.044,.042),
                           finish("Alpine geraniums", "CA4058",0,.65),8,4)
        k.bar((-w*.52,eave-.22,z+s*.18),(0,ridge,z+s*.18),.155,BARK)
        k.bar((w*.52,eave-.22,z+s*.18),(0,ridge,z+s*.18),.155,BARK)
        for i in range(1,6):
            y = eave+i*(ridge-eave)/6
            width = w*(1-i/6)
            k.box((0,y,z),(width,.027,.07),BARK,.006)
        k.box((0,eave+.41,z+s*.078),(.51,.46,.096),BARK,.05)
        k.box((0,eave+.41,z+s*.138),(.36,.32,.032),M["amber"],.027)
    for s in SIDES:
        u = Vector((s*w*.57,eave-.16-ridge,0)).normalized()
        inner = Vector((0,ridge,0))
        outer = Vector((s*w*.57,eave-.16,0))
        k.box((inner+outer)/2,((inner-outer).length,.162,d+.70),BARK,.031,u,Z)
        rows = []
        for i in range(10):
            f = i/9
            row = []
            for j in range(13):
                along = j/12
                r = inner.lerp(outer, f)
                r.z = (along-.5)*(d+.79)
                r.y += .14 + .055*sin(along*18+variant+f*9)+.044*rng.random()
                if i == 9:
                    r.x += s*(.065+.09*sin(along*24)**2)
                    r.y -= .042+.07*sin(along*23)**4
                row.append(r)
            rows.append(row)
        vertices = [p for row in rows for p in row]
        faces = [(i*13+j,(i+1)*13+j,(i+1)*13+j+1,i*13+j+1)
                 for i in range(9) for j in range(12)]
        if s == 1:
            faces = [tuple(reversed(f)) for f in faces]
        k.add(vertices,faces,FRESH,True)
        for j in range(9):
            z = (j/8-.5)*(d+.69)
            k.oval((outer.x,outer.y+.082,z),(.13,.10+rng.random()*.09,.24),SNOW,9,5,.08,j)
        for x in (-w*.42, w*.42):
            k.box((x,1.96,s*(d*.10)),(.16,.16,d+.16),BARK,.012)
    cx,cz = w*.23,-d*.20
    k.box((cx,ridge-.32,cz),(.55,1.44,.55),slate,.06)
    for i in range(6):
        k.box((cx,ridge-.90+i*.21,cz),(.565,.029,.563),BARK,.008)
    k.box((cx,ridge+.43,cz),(.66,.15,.65),slate,.036)
    k.box((cx,ridge+.535,cz),(.67,.09,.66),SNOW,.035)
    k.box((cx,ridge+.585,cz),(.36,.065,.34),M["iron"],.024)
    return k


def fountain():
    k = Model()
    dark = finish("Deep fluted celadon", "105258", .27, .31)
    green = finish("Glazed fountain jade", "1B7772", .21, .29)
    marble = finish("Rose ivory coping", "ECD2AD", .06, .36)

    def flute(a, row, r, h):
        return r + (.044 if row in (1,2,3,4) else .011) * cos(a*24), h

    k.turn((0,0,0),[(2.025,.025),(2.066,.086),(2.025,.16),
                    (2.012,.39),(2.063,.44),(2.075,.484),(1.91,.49),(1.91,.24),(1.92,.027)],
           dark,count=144,loop=True,modulation=flute)
    for r,y,wire,mat in [(2.079,.085,.028,M["bronze"]),(2.061,.139,.018,M["brass"]),
                         (2.085,.444,.019,M["gilt"]),(2.081,.505,.018,M["brass"])]:
        k.ring((0,y,0),r,wire,mat,count=144)
    k.turn((0,0,0),[(2.087,.479),(2.126,.51),(2.126,.546),(2.105,.575),
                    (2.066,.587),(1.972,.587),(1.928,.568),(1.921,.537),
                    (1.935,.49),(1.971,.479)],marble,count=144,loop=True,modulation=flute)
    k.ring((0,.579,0),2.073,.0095,M["gilt"],count=144)
    for i in range(24):
        angle = (i+.5)*tau/24
        radial = Vector((cos(angle),0,sin(angle)))
        right = Y.cross(radial)
        base = radial*2.065+Y*.155
        arc(k, base, right*.215, Y*.253, .014, M["brass"],steps=10)
        k.oval(base+radial*.01+Y*.105,(.041,.064,.023),green,8,5,axes=(right,Y,radial))
        if i%4 == 0:
            a = i*tau/24
            q = Vector((cos(a)*2.05,.586,sin(a)*2.05))
            k.disk(q,.165,.079,M["bronze"],count=16)
            k.ring(q+Y*.039,.137,.013,M["gilt"],count=20)
    return k


def planter():
    k = Model()
    jade = finish("Turned jade enamel", "157468", .26, .33)
    soil = finish("Planter compost", "513B2D", 0, .92)
    k.turn((0,0,0),[(.19,0),(.231,.022),(.227,.058),(.164,.083),(.17,.113),
                    (.205,.146),(.272,.204),(.322,.263),(.338,.312),(.319,.344),
                    (.291,.336),(.27,.287),(.182,.161),(.098,.117),(.10,0)], jade,count=56,loop=True,
           modulation=lambda a,row,r,h:(r+(.012*cos(a*18) if 4<=row<=8 else 0),h))
    for r,y,t in [(.225,.041,.014),(.189,.126,.012),(.324,.289,.019),(.327,.326,.018)]:
        k.ring((0,y,0),r,t,M["brass"],count=56)
    k.disk((0,.303,0),.289,.029,soil,count=42)
    return k


# Ocean Terminal

ORANGE = finish("Harbor crane safety orange", "EE6923", .32, .3)
RED = finish("Signal vermilion", "CB382E", .19, .39)
LEMON = finish("Freight ochre", "ECA226", .22, .33)


def corrugated(k, center, width, height, outward, paint, ribs, amplitude):
    center = Vector(center)
    x_axis = Y.cross(outward)
    points = []
    for rib in range(ribs):
        for u,h in [(0,0),(.23,0),(.39,1),(.65,1),(.84,0)]:
            points.append(center+x_axis*((rib+u)/ribs-.5)*width+outward*h*amplitude)
    points.append(center+x_axis*width*.5)
    for i in range(len(points)-1):
        a,b = points[i:i+2]
        k.add([a-Y*height/2,b-Y*height/2,b+Y*height/2,a+Y*height/2],[(0,1,2,3)],paint)


def cargo_container(name, color, dark_color):
    k = Model()
    paint = finish(name+" freight enamel",color,.27,.38)
    dark = finish(name+" freight rails",dark_color,.36,.42)
    for side in SIDES:
        corrugated(k,(side*.46,.5,0),.93,.88,X*side,paint,16,.034)
        for h in (.039,.961):
            k.box((side*.469,h,0),(.062,.078,1),dark,.012)
            k.box((0,h,side*.472),(1,.078,.056),dark,.012)
        for end in SIDES:
            k.box((side*.466,.5,end*.468),(.068,.902,.064),dark,.011)
            for h in (.046,.954):
                k.box((side*.455,h,end*.451),(.09,.092,.098),dark,.015)
                k.box((side*.456,h,end*.501),(.039,.044,.008),M["rubber"],.008)
                k.box((side*.501,h,end*.455),(.008,.044,.039),M["rubber"],.008)
    corrugated(k,(0,.5,-.462),.91,.88,-Z,paint,12,.032)
    k.box((0,.966,0),(.91,.046,.93),paint,.018)
    for i in range(13):
        k.box((0,.993,(i-6)*.068),(.867,.013,.025),dark,.005)
    for s in SIDES:
        x = s*.233
        k.box((x,.5,.468),(.449,.824,.047),dark,.015)
        corrugated(k,(x,.50,.491),.407,.764,Z,paint,5,.007)
        for dx in [-.134,.134]:
            p = x+dx
            k.rod((p,.102,.510),(p,.898,.510),.009,M["silver"],count=7)
            for h in (.14,.32,.7,.856):
                k.box((p,h,.504),(.042,.023,.024),dark,.006)
            k.box((p+.027,.444,.514),(.076,.019,.016),M["silver"],.003)
        for h in (.194,.437,.668,.806):
            k.box((s*.435,h,.502),(.06,.036,.018),M["iron"],.005)
    k.box((.233,.61,.508),(.168,.104,.007),M["ivory"],.004)
    k.text("C  06",(.233,.612,.514),.057,M["iron"],.140)
    return k


def open_container():
    k = Model()
    dark = finish("Transit deep teal", "135253", .38, .35)
    aqua = finish("Transit turquoise", "188981", .30, .36)
    for s in SIDES:
        for t in SIDES:
            corrugated(k,(s*1.65+t*.071,2.09,0),4.02,3.99,X*t,aqua,18,.049)
        for h in [.092,4.108]:
            k.box((s*1.66,h,0),(.244,.184,4.17),dark,.028)
        for z in [-2.057,2.057]:
            k.box((s*1.66,2.085,z),(.245,4.17,.132),aqua,.024)
            for h in [.145,4.038]:
                k.box((s*1.65,h,z),(.266,.281,.186),M["iron"],.036)
        panel_x=s*1.532
        k.box((panel_x,1.99,0),(.062,3.43,2.74),dark,.027)
        for z in [-1.12,1.12]:
            k.rod((s*1.487,.40,z),(s*1.487,3.52,z),.031,M["silver"])
            for y in [.32,2.05,3.59]:
                k.box((panel_x,y,z),(.077,.102,.188),M["iron"],.018)
    k.box((0,4.24,0),(3.58,.22,4.20),dark,.035)
    for i in range(11):
        k.box((0,4.108,(i-5)*.384),(3.19,.082,.087),M["iron"],.013)
    for s in SIDES:
        k.box((0,4.157,s*2.094),(3.56,.246,.086),aqua,.025)
        for i in range(15):
            k.box(((i-7)*.182,4.178,s*2.145),(.089,.106,.018),
                  LEMON if i%2 else M["iron"],.006)
        for side in SIDES:
            lamp = Vector((side*1.264,3.765,s*1.68))
            k.rod(lamp,lamp+Y*.33,.036,M["iron"])
            k.disk(lamp+Y*.062,.123,.138,M["iron"],count=12)
            k.disk(lamp-Y*.03,.103,.086,M["amber"],count=12)
    return k


def truss(k, top, bottom, width, mat, braces, bays):
    top, bottom = [Vector(p) for p in top], [Vector(p) for p in bottom]
    k.bar(*top,width,mat)
    k.bar(*bottom,width,mat)
    for i in range(bays+1):
        t = i/bays
        a,b = top[0].lerp(top[1],t),bottom[0].lerp(bottom[1],t)
        k.bar(a,b,width*.72,mat)
        if i < bays:
            u = (i+1)/bays
            c,d = top[0].lerp(top[1],u),bottom[0].lerp(bottom[1],u)
            k.bar(a,d,width*.60,braces)
            k.bar(b,c,width*.60,braces)
        k.box((a+b)/2,(width*.72,width*.46,width*.9),mat,.012)


def gantry():
    k = Model()
    for s in SIDES:
        x = s*5.8
        k.box((x,.225,0),(1.21,.45,2.45),M["iron"],.11)
        k.box((x,.47,0),(1.12,.22,2.19),ORANGE,.058)
        for z in SIDES:
            o = z*.88
            for h in (.22,.54):
                k.disk((x,h,o),.13,.15,M["silver"],Z,12)
            for side in SIDES:
                a=(x+side*.49,.58,o)
                b=(x-s*.69+side*.28,8.82,z*.60)
                k.bar(a,b,.197,ORANGE)
            truss(k, ((x-.46,.65,o),(x-s*.69-.27,8.73,z*.60)),
                  ((x+.46,.65,o),(x-s*.69+.27,8.73,z*.60)),.147,ORANGE,LEMON,8)
        for h in [1.16,2.09,3.48,4.91,6.42,7.75]:
            t = (h-.58)/8.24
            center = x-s*.69*t
            k.bar((center,h,-.89+t*.27),(center,h,.89-t*.27),.138,ORANGE)
        for side in SIDES:
            k.rod((x+.62,.58,.90+side*.21),(x-s*.69+.54,9.57,.90+side*.21),.034,M["gilt"])
        for i in range(29):
            h=.62+i*.311
            px=x+.62-s*.69*i/28
            k.rod((px,h,.69),(px,h,1.11),.026,M["gilt"],count=7)
            if i%4==0 and i>5:
                arc(k,(px,h,.9),X*.35,Z*.258,.026,M["brass"],-pi/2,pi/2,9)
    for s in SIDES:
        z=s*.67
        truss(k, ((-5.48,9.48,z),(5.48,9.48,z)),
              ((-5.48,8.25,z),(5.48,8.25,z)),.192,ORANGE,LEMON,12)
        k.bar((-5.57,8.20,z),(5.57,8.20,z),.109,M["iron"])
        for y in [9.75,10.03]:
            k.rod((-5.58,y,z*1.47),(5.58,y,z*1.47),.029,M["gilt"])
        for i in range(15):
            x=(i-7)*.79
            k.rod((x,9.46,z*1.47),(x,10.04,z*1.47),.028,M["gilt"])
            if i%3==0:
                k.box((x,8.145,z),(.52,.13,.23),M["iron"],.043)
                k.box((x,8.073,z),(.38,.041,.18),M["amber"],.016)
    for i in range(13):
        x=(i-6)*.906
        k.bar((x,9.41,-.8),(x,9.41,.8),.136,M["iron"])
    k.box((-3.77,6.03,.64),(2.05,.26,1.73),M["iron"],.085)
    k.box((-3.77,6.37,.64),(1.90,.52,1.54),ORANGE,.11)
    k.box((-3.77,7.63,.64),(1.96,.24,1.65),ORANGE,.08)
    for z in SIDES:
        for x in SIDES:
            p=Vector((-3.77+x*.88,6.56,.64+z*.72))
            k.bar(p,p+Y*.99,.084,M["iron"])
        k.box((-3.77,7.052,.64+z*.721),(1.72,.93,.025),M["glass"],.024)
        for i in range(5):
            k.box((-3.77+(i-2)*.276,6.39,.64+z*.779),(.117,.20,.023),M["ivory"],.012)
    for x in SIDES:
        k.box((-3.77+x*.875,7.05,.64),(.023,.93,1.43),M["glass"],.022)
    k.box((-3.87,6.72,.58),(.48,.3,.39),M["rubber"],.033)
    k.box((-4.08,6.98,.58),(.18,.42,.37),M["rubber"],.036)
    k.box((-3.28,6.79,.72),(.29,.25,.54),M["navy"],.038)
    return k


def travelling_gear():
    k = Model()
    k.box((0,8.22,0),(1.72,.297,1.75),ORANGE,.073)
    k.box((0,8.645,0),(1.55,.604,1.18),M["iron"],.133)
    k.box((0,9.015,0),(1.68,.239,1.22),LEMON,.081)
    for s in SIDES:
        for z in SIDES:
            center = Vector((s*.548,8.24,z*.68))
            k.disk(center,.234,.182,M["rubber"],Z,20)
            k.disk(center+Z*z*.107,.164,.063,M["brass"],Z,18)
            k.disk(center+Z*z*.147,.075,.075,M["silver"],Z,16)
    reel = Vector((0,9.21,0))
    k.disk(reel,.287,1.254,M["iron"],X,28)
    for s in SIDES:
        k.disk(reel+X*s*.56,.384,.148,ORANGE,X,28)
        k.disk(reel+X*s*.657,.179,.102,M["silver"],X,18)
        for z in SIDES:
            top = Vector((s*.337,8.09,z*.43))
            block = Vector((s*.267,7.20,z*.31))
            bottom = Vector((s*1.907,6.432,z*.79))
            k.rod(top,block,.027,M["iron"],count=8)
            k.rod(block,bottom,.033,M["iron"],count=8)
        p = Vector((0,7.20,s*.29))
        k.disk(p,.226,.217,M["iron"],Z,24)
        k.ring(p+Z*s*.122,.162,.037,M["brass"],Z,22)
        k.disk(p+Z*s*.151,.068,.060,M["silver"],Z,15)
    for i in range(12):
        k.ring(reel+X*(i-5.5)*.077,.292,.018,M["silver"],X,22)
    k.box((0,6.34,0),(4.22,.299,1.87),ORANGE,.079)
    k.box((0,6.511,0),(3.75,.103,.387),M["iron"],.042)
    for s in SIDES:
        for i in range(12):
            k.box(((i-5.5)*.327,6.33,s*.936),(.165,.128,.026),
                  LEMON if i%2 else M["iron"],.012)
        for z in SIDES:
            shoe = Vector((s*1.937,6.34,z*.789))
            k.box(shoe,(.30,.431,.275),M["iron"],.057)
            k.disk(shoe+Y*.23,.082,.101,M["amber"],count=14)
            k.disk(shoe-Y*.209,.095,.138,M["silver"],count=14)
    return k


def trolley_scale():
    k = Model()
    red_leather = finish("Oxblood leather", "92393A", .03,.52)
    teal_leather = finish("Teal leather", "306E69", .04,.49)
    gold_leather = finish("Cognac leather", "BA7644", .04,.54)
    k.box((0,.073,0),(2.56,.146,1.35),M["iron"],.062)
    k.box((0,.159,0),(2.50,.071,1.29),M["brass"],.047)
    k.box((0,.19,0),(2.39,.022,1.21),M["iron"],.041)
    for i in range(19):
        k.box(((i-9)*.119,.206,0),(.028,.021,1.14),M["silver"],.006)
    for s in SIDES:
        for z in SIDES:
            p=Vector((-.443+s*.65,.345,z*.397))
            k.ring(p,.133,.032,M["rubber"],Z,20)
            k.ring(p,.113,.014,M["brass"],Z,20)
            k.disk(p,.052,.099,M["bronze"],Z,14)
            for i in range(8):
                a=i*tau/8
                k.rod(p,p+Vector((cos(a),sin(a),0))*.116,.009,M["gilt"],count=6)
            k.rod(p,p+Z*z*.061,.031,M["silver"])
    k.box((-.445,.515,0),(1.61,.15,.936),M["bronze"],.073)
    k.box((-.445,.581,0),(1.53,.031,.855),red_leather,.045)
    for z in SIDES:
        c=Vector((-.445,1.42,z*.378))
        arc(k,c,X*.753,Y*.506,.038,M["brass"],steps=23)
        for side in SIDES:
            foot=c+X*side*.753
            k.rod(foot-Y*.83,foot,.036,M["brass"])
            for y in (.65,.78,1.42):
                k.disk((foot.x,y,foot.z),.047,.054,M["gilt"],count=12)
        k.rod(c-X*.63-Y*.32,c+X*.63-Y*.32,.026,M["brass"])
    k.rod((-.445,1.926,-.406),(-.445,1.926,.406),.038,M["brass"])
    k.oval((-.445,1.987,0),(.084,.091,.084),M["gilt"])
    for x,y,z,w,h,d,mat in [(-.75,.798,.075,.65,.411,.581,teal_leather),
                             (-.08,.759,.035,.60,.326,.511,gold_leather),
                             (-.63,1.155,.04,.64,.302,.48,red_leather)]:
        k.box((x,y,z),(w,h,d),mat,.066)
        k.box((x,y+h*.31,z),(w*.99,.024,d*.996),M["bronze"],.025)
        for side in SIDES:
            dx=side*w*.29
            k.box((x+dx,y,z+d*.49),(.052,h*.94,.034),gold_leather,.010)
            k.box((x+dx,y+h*.49,z),(.052,.029,d*.932),gold_leather,.009)
            k.box((x+dx,y+h*.20,z+d*.514),(.097,.060,.026),M["brass"],.013)
        arc(k,(x,y+h*.51,z),X*.122,Y*.092,.021,M["bronze"],steps=10)
        k.prism((x+.12,y+.01,z+d*.515),[(-.036,-.054),(.047,-.048),(.045,.038),(0,.064),(-.036,.043)],
                .012,M["ivory"],bevel=.006)
    head=Vector((.855,1.67,.05))
    k.turn((head.x,0,0),[(.23,.197),(.24,.23),(.17,.29),(.144,.39),(.108,.79),(.104,1.25),(.19,1.48)],
           M["teal"],count=22)
    for y,r in [(.241,.211),(.344,.15),(1.22,.109),(1.45,.16)]:
        k.ring((head.x,y,0),r,.014,M["brass"])
    k.disk(head,.405,.387,M["teal"],Z,36)
    for s in SIDES:
        dial=head+Z*s*.196
        k.disk(dial,.369,.029,M["ivory"],Z,36)
        k.ring(dial+Z*s*.019,.379,.026,M["brass"],Z,42)
        for i in range(21):
            a=.16+i*(pi-.32)/20
            d=Vector((cos(a),sin(a),0))
            k.rod(dial+d*(.267 if i%5==0 else .295)+Z*s*.017,
                  dial+d*.325+Z*s*.017,.009 if i%5==0 else .0047,M["navy"],count=6)
        k.rod(dial+Z*s*.033,dial+Vector((.145,.273,s*.033)),.019,RED,.006)
        k.disk(dial+Z*s*.038,.045,.023,M["bronze"],Z,14)
        if s>0:
            k.text("PORT  •  KG",(head.x,1.543,dial.z+.018),.067,M["navy"],.38)
    return k


def lighthouse():
    k=Model()
    limestone=finish("Cream limestone", "F3DFC4",0,.73)
    scarlet=finish("Vermilion masonry", "CA3C38",.03,.56)
    lime_joint=finish("Limestone shadow joints", "AD9A86",0,.78)
    red_joint=finish("Red brick shadow joints", "9F302D",0,.75)
    copper=finish("Oxide red copper cupola", "A64A35",.57,.29)
    k.turn((0,0,0),[(2.17,-.44),(2.17,.20),(2.10,.33),(2.08,.47),(1.964,.59)],M["iron"],count=56)
    k.ring((0,.474,0),2.049,.044,limestone,count=56)
    for i in range(38):
        y=.57+i*.228
        rad=1.95-(y-.57)*.095
        red=i//7%2==1
        masonry=scarlet if red else limestone
        mortar=red_joint if red else lime_joint
        k.turn((0,0,0),[(rad-.005,y),(rad,y+.014),(rad-.019,y+.221)],masonry,count=56)
        if i<37:
            k.ring((0,y+.222,0),rad-.022,.0068,mortar,count=56)
        for j in range(18):
            a=(j+i*.5)*tau/18
            d=Vector((cos(a),0,sin(a)))
            k.rod(d*(rad-.001)+Y*(y+.02),d*(rad-.018)+Y*(y+.213),.006,mortar,count=5)
    for i in range(4):
        a=i*tau/4
        d=Vector((sin(a),0,cos(a)))
        u=Y.cross(d)
        for y,w,h in [(1.38,.55,1.10),(4.62,.34,.62),(7.71,.27,.47)]:
            if i or y!=1.38:
                h*=.68
            c=d*(1.96-(y-.57)*.095)+Y*y
            outline = [(-w,-h),(w,-h),(w,0)]+[(w*cos(j*pi/10),h*.60*sin(j*pi/10)) for j in range(1,11)]
            k.prism(c,outline,.175,M["bronze"] if y==1.38 and i==0 else limestone,u,Y,.025)
            k.prism(c+d*.105,[(p*.78,q*.80) for p,q in outline],.045,M["navy"],u,Y,.015)
            if y>2:
                k.prism(c+d*.135,[(p*.58,q*.69) for p,q in outline],.025,M["amber"],u,Y,.012)
                k.bar(c+d*.152-Y*h*.66,c+d*.152+Y*h*.31,.032,M["bronze"])
    k.turn((0,0,0),[(1.105,9.136),(1.18,9.20),(1.25,9.32),(1.58,9.45),
                    (1.77,9.48),(1.91,9.57),(1.89,9.73),(1.11,9.82)],M["iron"],count=56)
    for i in range(24):
        a=i*tau/24
        d=Vector((cos(a),0,sin(a)))
        k.rod(d*1.78+Y*9.697,d*1.78+Y*10.54,.032,M["bronze"])
        k.bar(d*1.14+Y*9.06,d*1.78+Y*9.58,.081,M["iron"])
    for h in [9.68,10.08,10.49,10.56]:
        k.ring((0,h,0),1.78,.035 if h!=10.08 else .023,M["brass"],count=60)
    k.disk((0,9.96,0),1.106,.278,scarlet,count=40)
    for i in range(12):
        a,b=i*tau/12,(i+1)*tau/12
        d,e=[Vector((cos(t),0,sin(t)))*1.036 for t in (a,b)]
        for h in [10.065,10.84,11.58]:
            k.rod(d+Y*h,e+Y*h,.035,M["bronze"])
        k.rod(d+Y*10.065,d+Y*11.67,.047,M["iron"])
        k.add([d+Y*10.095,e+Y*10.095,e+Y*11.58,d+Y*11.58],[(0,1,2,3)],M["glass"])
    k.turn((0,0,0),[(1.12,11.58),(1.27,11.658),(1.26,11.74),(1.20,11.84),
                    (.99,12.03),(.73,12.30),(.41,12.50),(.15,12.57)],copper,count=56)
    for i in range(16):
        a=i*tau/16
        d=Vector((cos(a),0,sin(a)))
        path=[d*r+Y*h for r,h in [(1.245,11.81),(1.0,12.05),(.74,12.32),(.41,12.52),(.17,12.59)]]
        k.tube(path,[.022,.02,.018,.017,.012],M["bronze"],6)
    k.ring((0,11.75,0),1.267,.035,M["gilt"])
    k.rod((0,12.53,0),(0,13.89,0),.047,M["brass"])
    k.oval((0,13.88,0),(.096,.115,.096),M["gilt"])
    for i in range(15):
        def pennant(t, top):
            return (2.10*t,13.79-.15*t-(0 if top else .53*(1-.78*t)),.15*sin(9*t))
        a,b=i/15,(i+1)/15
        k.add([pennant(a,True),pennant(a,False),pennant(b,False),pennant(b,True)],[(0,1,2,3)],RED,True)
    return k



def lighthouse_optic():
    k = Model()
    crystal = finish("Fresnel glass", "FFDFA0", .06, .16, .52, .79)
    lumen = finish("Beacon lamp core", "FFF5BC", .02, .17, 2.7)
    k.disk((0,0,0),.285,1.394,lumen,count=24)
    for i in range(10):
        h=(i-4.5)*.124
        r=.644-.39*h*h
        k.turn((0,0,0),[(r-.092,h-.06),(r-.019,h-.057),(r,h-.034),
                        (r-.038,h+.049),(r-.090,h+.063)],crystal,count=48,loop=True)
    for s in SIDES:
        end=Y*s*.689
        k.disk(end,.520,.078,M["bronze"],count=42)
        k.ring(end+Y*s*.050,.475,.033,M["gilt"],count=42)
        k.disk(Z*s*.646,.416,.121,M["brass"],Z,count=34)
        k.oval(Z*s*.718,(.372,.372,.119),lumen,28,12)
        for r in (.16,.23,.30,.365):
            k.ring(Z*s*(.806-.26*r*r),r,.015,crystal,Z,count=30)
        for z in SIDES:
            k.rod((s*.438,-.68,z*.328),(s*.438,.68,z*.328),.025,M["brass"],count=8)
    return k


def liner():
    k=Model()
    hull=finish("Blue-black riveted hull", "172F4D",.36,.29)
    deck=finish("Oiled promenade teak", "AC7850",.08,.59)
    glass=finish("Blue bridge glazing", "335F7C",.3,.22,.14)
    sheer=finish("Golden sheer strake", "E4B561",.60,.31)
    ends=[(-18.05,.028),(-17.75,.62),(-17.1,1.31),(-16.10,2.16),(-14.63,3.07),
          (-12.74,3.79),(-10.42,4.36),(-8.3,4.61)]
    stations=ends+[(x*1.02,4.69-.04*cos(x*.16)) for x in range(-7,14)]
    stations += [(14.22,4.30),(15.42,3.91),(16.57,3.23),(17.53,2.14),(17.94,1.02),(18.02,.025)]
    levels=[(-.87,.67),(-.38,.76),(.67,.85),(1.07,.885),(3.19,.941),
            (4.42,.963),(5.95,.987),(6.28,.995),(6.44,.999),
            (7.17,1.007),(7.41,1.012),(7.63,1.015)]
    finishes=[RED,RED,RED,hull,hull,hull,hull,sheer,hull,M["ivory"],M["ivory"]]

    def skin(station, level, side):
        x,w=station
        y,ratio=level
        rise=max(0,(-x-8)/10)**2
        lift=max(0,y/7.63)
        return Vector((x+rise*(1-lift)*2.05,y+rise*lift*1.16,w*ratio*side))

    for s in SIDES:
        for i,(a,b) in enumerate(zip(stations,stations[1:])):
            for j,(y,upper) in enumerate(zip(levels,levels[1:])):
                corners=[skin(a,y,s),skin(b,y,s),skin(b,upper,s),skin(a,upper,s)]
                if j==4 and 7<i<28:
                    p,q,r,t=corners
                    mid=(p+q+r+t)/4
                    border=[p,p.lerp(q,.5),q,q.lerp(r,.5),r,r.lerp(t,.5),t,t.lerp(p,.5)]
                    inside=[mid+(v-mid).normalized()*.231 for v in border]
                    socket=[v-Z*s*.17 for v in inside]
                    for n in range(8):
                        m=(n+1)%8
                        k.add([border[n],border[m],inside[m],inside[n]],[(0,1,2,3)],hull)
                        k.add([inside[n],inside[m],socket[m],socket[n]],[(0,1,2,3)],M["iron"])
                    k.disk(mid-Z*s*.134,.204,.035,M["amber"],Z,count=18)
                    k.ring(mid+Z*s*.020,.232,.038,sheer,Z,count=20)
                    k.ring(mid-Z*s*.064,.206,.014,M["iron"],Z,count=16)
                else:
                    k.add(corners,[(0,1,2,3)],finishes[j])
            p,q=skin(a,levels[-1],s),skin(b,levels[-1],s)
            k.rod(p+Y*.49,q+Y*.49,.044,sheer)
            k.rod(p+Y*.24,q+Y*.24,.021,M["ivory"])
            for u in (0,.5):
                p0=p.lerp(q,u)
                k.rod(p0,p0+Y*.504,.029,M["ivory"],count=6)
    for a,b in zip(stations,stations[1:]):
        k.add([skin(a,levels[-1],1),skin(b,levels[-1],1),skin(b,levels[-1],-1),skin(a,levels[-1],-1)],
              [(0,1,2,3)],deck)
    for i in range(3):
        y=7.65+i*1.48
        length,width=(26.4-i*4.4,7.64-i*1.34)
        x=-i*.38
        k.box((x,y+.69,0),(length,1.42,width),M["ivory"],.76)
        k.box((x,y+1.43,0),(length+.31,.16,width+.27),M["ivory"],.79)
        k.box((x,y+1.34,0),(length+.25,.073,width+.22),sheer,.76)
        for s in SIDES:
            z=s*(width/2-.035)
            k.box((x,y+.79,z),(length-1.55,.60,.123),glass,.096)
            for j in range(round(length/.88)-1):
                off=(j/(round(length/.88)-2)-.5)*(length-1.52)
                k.box((x+off,y+.794,z+s*.079),(.106,.61,.044),M["ivory"],.013)
                if j%4==i:
                    k.box((x+off+.31,y+.79,z+s*.067),(.32,.52,.024),M["amber"],.014)
            k.rod((x-length*.45,y+1.68,z),(x+length*.45,y+1.68,z),.027,sheer)
    for x in [-3.34,4.12]:
        bottom=Vector((x,12.13,0))
        upper=bottom+Vector((.52,3.91,0))
        dim=upper-bottom
        k.disk(bottom,1.46,.36,M["iron"],count=44)
        k.rod(bottom,upper,1.23,RED,1.11,44)
        k.rod(bottom+dim*.76,upper+dim*.048,1.165,M["rubber"],1.135,44)
        k.rod(bottom+dim*.53,bottom+dim*.566,1.19,M["ivory"],1.183,44)
        k.ring(upper+dim*.038,1.126,.061,sheer,count=44)
        k.disk(upper+dim*.049,1.06,.028,M["iron"],count=40)
    for s in SIDES:
        for x in [-7.30,-2.51,2.36,7.27]:
            boat=Vector((x,8.35,s*4.16))
            k.oval(boat,(1.70,.31,.463),ORANGE,20,8)
            k.oval(boat+Y*.25,(1.59,.104,.429),M["ivory"],20,8)
            for a in SIDES:
                davit=boat+X*a*1.08-Z*s*.62
                path=[davit-Y*.77,davit+Y*.43,davit+Y*.69+Z*s*.28,davit+Y*.59+Z*s*.61]
                k.tube(path,[.079,.067,.062,.059],M["ivory"],10)
                k.rod(path[-1],boat+X*a*1.08+Y*.245,.017,M["iron"],count=6)
    anchor=Vector((-13.16,3.23,3.76))
    k.ring(anchor+Y*.67,.19,.048,sheer,Z,count=20)
    k.bar(anchor-Y*.46,anchor+Y*.56,.148,sheer)
    k.bar(anchor-X*.48+Y*.24,anchor+X*.48+Y*.24,.113,sheer)
    arc(k,anchor+Y*.03,X*.70,Y*.52,.105,sheer,pi,tau,20)
    for s in SIDES:
        k.prism(anchor+X*.63*s,[(0,0),(.18*s,.24),(.28*s,-.082)],.15,sheer,bevel=.024)
    # Covered forward boarding gallery. Its outer glazing stays inside the
    # vessel's clearance plane while the gangway descends along the hull.
    start,end=-15.7,-5.1
    def gangway(x):
        t=(x-start)/(end-start)
        return Vector((x,2.26+1.70*t,3.07+1.04*t))
    for i in range(14):
        a=gangway(start+(end-start)*i/14)
        b=gangway(start+(end-start)*(i+1)/14)
        k.bar(a,b,.105,M["iron"],1.75)
        for s in SIDES:
            p,q=a+Z*s*.84,b+Z*s*.84
            k.bar(p,q,.106,M["navy"])
            k.bar(p-Y*.36,q-Y*.36,.081,M["iron"])
            k.bar(p-Y*.36,q,.081,M["iron"])
            k.bar(p+Y*.02,p+Y*1.46,.079,sheer)
            k.bar(p+Y*1.44,q+Y*1.44,.064,sheer)
            if i>0 and i<13:
                k.add([p+Y*.28,q+Y*.28,q+Y*1.40,p+Y*1.40],[(0,1,2,3)],M["glass"])
        profile=lambda c: [c+Y*(1.46+.41*sin(j*pi/10))+Z*.88*cos(j*pi/10) for j in range(11)]
        aa,bb=profile(a),profile(b)
        k.tube(aa,[.043]*len(aa),sheer,7)
        for j in range(10):
            k.add([aa[j],aa[j+1],bb[j+1],bb[j]],[(0,1,2,3)],M["ivory"],True)
        if i in (1,6,11):
            k.rod(a+Y*1.48,a+Y*1.66,.115,M["amber"],count=12)
    for x in (-12.70,13.08):
        height=7.77 if x<0 else 7.63
        k.rod((x,height,0),(x,height+7.26,0),.116,sheer,.061,13)
        k.bar((x,height+5.45,-1.55),(x,height+5.45,1.55),.107,M["ivory"])
        for s in SIDES:
            k.rod((x,height,s*3.30),(x,height+7.10,0),.025,M["iron"],count=6)
    return k


def ocean_console(index):
    k=Model()
    enamel=[M["teal"],ORANGE,RED][index]
    z=-.396
    k.box((0,.092,z),(1.75,.184,.713),M["navy"],.088)
    k.box((0,.157,z),(1.72,.077,.706),M["bronze"],.077)
    k.box((0,.567,z),(1.56,.845,.63),enamel,.125)
    k.box((0,.59,-.084),(1.273,.63,.062),M["brass"],.104)
    k.box((0,.60,-.053),(1.204,.548,.032),M["navy"],.083)
    for s in SIDES:
        for i in range(4):
            y=.26+i*.114
            k.box((s*(.706+.011*sin(i)),y,-.094),(.044,.078,.056),M["gilt"],.020)
        for j in range(4):
            c=Vector((s*.782,.242+j*.142,-.418))
            k.box(c,(.041,.057,.365),M["bronze"],.02)
            k.box(c+X*s*.023,(.021,.024,.300),M["brass"],.008)
        for y in [.39,.81]:
            k.disk((s*.536,y,-.034),.023,.014,M["gilt"],Z,10)
    # Keep the upper deck below the locators and the sign frame behind
    # their original text planes.
    tilt=Vector((0,-sin(.22),cos(.22)))
    k.box((0,1.016,-.39),(1.77,.178,.707),M["brass"],.116,X,tilt)
    k.box((0,1.101,-.37),(1.67,.065,.645),M["iron"],.094,X,tilt)
    k.box((0,1.53,-.676),(1.764,.429,.114),M["bronze"],.08)
    k.box((0,1.53,-.622),(1.725,.381,.047),M["gilt"],.069)
    k.box((0,1.53,-.594),(1.654,.320,.025),M["navy"],.055)
    for s in SIDES:
        k.rod((s*.729,1.089,-.666),(s*.729,1.38,-.666),.043,M["brass"])
        for j in range(3):
            k.box((s*(.56+j*.05),1.544+(j-1)*.08,-.577),(.112-.018*j,.017,.012),M["brass"],.005)
    return k


def activity_ocean_console():
    k=Model()
    k.box((0,.079,0),(2.48,.158,1.78),M["navy"],.145)
    k.box((0,.153,0),(2.48,.078,1.77),M["brass"],.141)
    k.box((0,.565,0),(2.37,.85,1.70),M["teal"],.201)
    k.box((0,1.068,0),(2.54,.137,1.87),M["brass"],.185)
    k.box((0,1.158,0),(2.40,.067,1.72),M["navy"],.150)
    for s in SIDES:
        k.box((0,.577,s*.854),(1.87,.594,.059),M["bronze"],.122)
        k.box((0,.577,s*.886),(1.77,.51,.041),M["navy"],.093)
        if s>0:
            for i in range(5):
                k.box(((i-2)*.265,.58,.914),(.090,.32-.055*abs(i-2),.025),M["brass"],.009)
        for y in [.34,.49,.64,.79]:
            k.box((s*1.18,y,0),(.057,.035,1.13),M["brass"],.012)
    return k


# Neon Arena

PLUM = finish("Blackberry arcade lacquer", "352450", .36, .27)
MAGENTA = finish("Candy raspberry lacquer", "C92370", .32, .23)
PETROL = finish("Petrol arcade lacquer", "174E65", .38, .26)
MIDNIGHT = finish("Midnight powder coat", "20243F", .4, .32)


def skyline(index):
    k=Model()
    rng=Random(index+512)
    masonry=finish("Skyline masonry " + str(index),("373757","334863","41456B","423556",
                   "293952","3B4E65","433B62")[index],.28,.51)
    inset=finish("Skyline recesses", "172339",.27,.44)
    cornice=finish("Skyline silvered trim", "71829C",.59,.37)
    chrome=[M["cyan"],M["violet"],M["amber"],M["pink"],M["mint"],M["cyan"],M["violet"]][index]
    h=[20,23,17,22,21,25,19][index]
    w=[3.8,4.25,4.50,3.91,3.50,4.1,3.77][index]
    d=[3.4,3.67,3.15,3.6,3.66,3.27,3.81][index]
    counts=[5,4,4,3,5,5,4]
    y=0
    for tier in range(counts[index]):
        q=[1,.92,.70,.53,.32][tier]
        dw,dd=w*q,d*q
        height=h*([.55,.20,.13,.08,.04][tier] if counts[index]==5 else
                  ([.62,.22,.10,.06][tier] if counts[index]==4 else [.72,.20,.08][tier]))
        k.box((0,y+height/2,0),(dw,height,dd),masonry,min(.34,dw*.14))
        k.box((0,y+height-.077,0),(dw+.16,.23,dd+.16),cornice,.26)
        k.box((0,y+height+.054,0),(dw+.105,.087,dd+.105),chrome if tier>0 else inset,.21)
        for s in SIDES:
            for side_axis in range(2):
                outward=Z*s if side_axis==0 else X*s
                u=Y.cross(outward)
                width,depth=(dw,dd) if side_axis==0 else (dd,dw)
                for bay in range(3 if tier<2 else 2):
                    n=3 if tier<2 else 2
                    x=(bay-(n-1)*.5)*width*.235
                    floor=max(y+.53,8.1 if tier==0 else y+.53)
                    ceil=y+height-.45
                    if ceil-floor<.21:
                        continue
                    center=u*x+outward*depth*.493
                    k.box(center+Y*(floor+ceil)/2,(width*.115,ceil-floor,.095),inset,0,u,outward)
                    for j in range(round((ceil-floor)/.73)+1):
                        a=floor+j*.70
                        if a>ceil or rng.random()<.33:
                            continue
                        p=center+outward*.068+Y*a
                        k.box(p,(width*.058,.28,.052),rng.choice([M["amber"],M["amber"],chrome]),0,u,outward)
                for sign in SIDES:
                    p=outward*depth*.499+u*width*.365*sign
                    k.bar(p+Y*(max(y+.23,7.9)),p+Y*(y+height-.16),.075,chrome if (tier+index)%3==0 else cornice)
        y+=height
    for s in SIDES:
        for j in range(2 if index%3==0 else 1):
            x=s*(.25+j*.28)
            k.bar((x,y-.35,0),(x,y+1.32-j*.44,0),.13,cornice)
    if index in [0,3,4,5]:
        k.turn((0,y,0),[(.44,0),(.44,.24),(.34,.37),(.21,.92),(.115,1.45),(.055,2.1)],chrome,count=12)
    else:
        k.box((0,y+.53,0),(.723,1.06,.72),masonry,.11)
        k.box((0,y+1.07,0),(.76,.103,.76),chrome,.089)
    tip=y+2.89+index*.113
    k.rod((0,y+.71,0),(0,tip,0),.052,cornice,.023,8)
    k.oval((0,tip,0),(.085,.096,.085),M["pink"],8,5)
    return k


def drums():
    k=Model()
    wood=finish("Candy apple birch shells", "C62E58",.34,.224)
    inner=finish("Drumhead warm vellum", "F5DFC9",.07,.48)
    gold=finish("Hammered cymbal brass", "DC983D",.69,.27)

    def drum(center,r,depth,axis):
        c=Vector(center)
        k.turn(c,[(r*.95,-depth*.50),(r,-depth*.45),(r*1.015,-depth*.31),
                  (r*1.015,depth*.31),(r,depth*.45),(r*.95,depth*.50)],wood,axis,32)
        u=axis.cross(Z).normalized() if abs(axis.dot(Z))<.95 else X
        v=axis.cross(u)
        for s in SIDES:
            end=c+axis*s*depth*.503
            k.disk(end,r*.944,.024,inner,axis,32)
            k.ring(end,r*.969,.024,M["silver"],axis,34)
            k.ring(end-axis*s*.024,r,.014,M["gilt"],axis,32)
            for i in range(8):
                a=i*tau/8+.08
                d=u*cos(a)+v*sin(a)
                p=end+d*(r+.017)
                k.rod(p,p-axis*s*depth*.23,.013,M["silver"],count=7)
                k.box(p-axis*s*depth*.28,(.054,.063,.047),M["bronze"],.014)

    kick=Vector((0,.548,.21))
    drum(kick,.526,.675,Z)
    k.disk(kick+Z*.355,.384,.024,PLUM,Z,36)
    k.ring(kick+Z*.374,.386,.017,M["pink"],Z)
    star(k,kick+Z*.382,.257,M["gilt"],depth=.022)
    for s in SIDES:
        k.rod((s*.38,.353,.44),(s*.64,.045,.65),.027,M["silver"])
        k.disk((s*.64,.036,.65),.048,.049,M["rubber"],count=12)
        drum((s*.302,1.177,.114),.259,.319,Vector((0,.978,.208)))
        drum((s*.845,.685,-.011),.315,.459,Y)
        k.rod((s*.30,.92,.055),(s*.30,1.18,.055),.029,M["silver"])
        for a in range(3):
            angle=a*tau/3+.37
            p=Vector((s*.845,.621,-.011))+Vector((cos(angle),0,sin(angle)))*.315
            k.rod(p,p+Vector((.021*cos(angle),-.58,.03*sin(angle))),.017,M["silver"],count=7)
    drum((.67,.87,.578),.274,.168,Y)
    k.rod((.67,.08,.578),(.67,.808,.578),.022,M["silver"])
    for x,z,h,r in [(-1.26,.16,1.79,.43),(1.22,-.41,1.83,.453),(-.67,-.76,1.66,.328),
                    (1.095,.65,1.237,.26)]:
        c=Vector((x,h,z))
        k.rod((x,.09,z),c+Y*.064,.022,M["silver"])
        for i in range(3):
            a=i*tau/3
            foot=Vector((x+cos(a)*.284,.039,z+sin(a)*.284))
            k.rod((x,.39,z),foot,.022,M["silver"])
            k.disk(foot,.036,.051,M["rubber"],count=8)
        k.turn(c,[(r,-.035),(r,-.018),(r*.78,.025),(r*.46,.047),
                  (r*.255,.067),(r*.14,.112),(.049,.108)],gold,count=44)
        for factor,y in [(.33,.059),(.48,.046),(.61,.034),(.81,.017),(.89,.006)]:
            k.ring(c+Y*y,r*factor,.0037,M["gilt"],count=36)
        k.disk(c+Y*.122,.047,.035,M["silver"],count=12)
        k.rod(c+Y*.139+X*.037,c+Y*.139-X*.037,.012,M["silver"],count=8)
        if r<.30:
            k.disk(c-Y*.034,r*.93,.044,gold,count=28)
    k.box((0,.065,-.265),(.173,.085,.366),M["iron"],.038)
    k.bar((0,.109,-.41),(0,.198,-.125),.105,M["silver"],.056)
    k.rod((0,.16,-.14),(0,.475,-.105),.018,M["silver"])
    k.oval((0,.479,-.105),(.055,.064,.046),M["rubber"])
    k.rod((0,.035,-.835),(0,.61,-.835),.029,M["silver"])
    k.disk((0,.617,-.835),.245,.112,M["rubber"])
    return k


def guitar_row():
    k=Model()
    paint=[PETROL,MAGENTA,finish("Ivory guitar lacquer", "EADBAB",.24,.23)]
    fret=finish("Rosewood fingerboard", "533437",.04,.51)
    maple=finish("Maple necks", "E3AC68",.07,.52)
    outlines=[
        [(-.134,-.34),(.108,-.36),(.27,-.294),(.33,-.14),(.297,-.027),(.215,.065),
         (.222,.135),(.283,.259),(.239,.317),(.163,.275),(.104,.163),(-.075,.165),
         (-.135,.281),(-.196,.387),(-.252,.369),(-.251,.225),(-.208,.089),(-.293,.009),(-.332,-.15),(-.302,-.28)],
        [(-.178,-.34),(.149,-.34),(.275,-.269),(.322,-.115),(.208,.032),(.202,.146),
         (.277,.28),(.22,.325),(.087,.178),(-.077,.169),(-.208,.334),(-.266,.298),
         (-.206,.141),(-.2,.032),(-.302,-.084),(-.318,-.217),(-.258,-.304)],
        [(-.155,-.34),(.164,-.343),(.288,-.24),(.307,-.093),(.27,-.004),(.204,.073),
         (.208,.171),(.276,.253),(.217,.306),(.115,.261),(.072,.16),(-.103,.186),
         (-.157,.24),(-.25,.207),(-.276,.07),(-.222,.015),(-.294,-.069),(-.294,-.219)]]
    for i in range(3):
        c=Vector(((i-1)*1.12,.52,(-.03,.04,-.12)[i]))
        angle=(.18,.064,-.14)[i]
        u=Vector((cos(angle),-sin(angle),0))
        v=Vector((sin(angle),cos(angle),-.125)).normalized()
        n=u.cross(v).normalized()
        outline=outlines[i]
        contour=[]
        for j,p in enumerate(outline):
            q=outline[(j+1)%len(outline)]
            contour.extend([(p[0]*.78+q[0]*.22,p[1]*.78+q[1]*.22),
                            (p[0]*.22+q[0]*.78,p[1]*.22+q[1]*.78)])
        k.prism(c,contour,.154,paint[i],u,v,.043,True)
        trace=[c+u*x*.947+v*y*.948+n*.066 for x,y in contour]
        k.tube(trace,[.009]*len(trace),M["brass"] if i==1 else M["ivory"],6,True)
        shield=[(-.132,.149),(.083,.155),(.231,.025),(.211,-.184),(.128,-.21),(-.086,-.081)]
        k.prism(c+n*.081,shield,.023,M["ivory"] if i!=2 else PLUM,u,v,.014)
        k.prism(c+v*.549+n*.030,[(-.077,-.42),(.077,-.42),(.057,.445),(-.056,.445)],
                .095,maple,u,v,.021)
        k.prism(c+v*.548+n*.093,[(-.07,-.41),(.07,-.41),(.055,.441),(-.054,.441)],
                .033,fret,u,v,.008)
        head=c+v*1.127+n*.071
        k.prism(head,[(-.063,-.153),(.057,-.153),(.130,.068),(.071,.167),(-.071,.130),(-.101,.007)],
                .095,maple,u,v,.023)
        for j in range(20):
            y=.164+.82*(1-(j/20)**1.32)
            p=c+v*y+n*.115
            half=.052+.017*(1-y)
            k.rod(p-u*half,p+u*half,.0062,M["silver"],count=6)
            if j in (3,5,7,9,12,15,17):
                k.disk(p-v*.023,.013,.012,M["ivory"],n,10)
        for j in range(6):
            the_string=(j-2.5)*.016
            tuner=head+u*(.097 if j%2 else -.097)+v*(j//2*.067-.028)+n*.047
            k.rod(tuner-u*.032,tuner+u*.027,.009,M["silver"])
            k.oval(tuner+u*(.046 if j%2 else -.046),(.019,.019,.009),M["silver"],8,5)
            k.rod(c+u*the_string-v*.228+n*.127,c+u*the_string*.66+v*.98+n*.127,.0038,M["silver"],count=5)
            k.rod(c+u*the_string*.66+v*.98+n*.127,tuner,.0035,M["silver"],count=5)
        for y in [-.013,-.096]:
            p=c+v*y+n*.111
            k.box(p,(.206,.033,.056),M["rubber"],.014,u,v)
            for j in range(6):
                k.disk(p+n*.023+u*(j-2.5)*.027,.0075,.012,M["silver"],n,8)
        k.box(c-v*.218+n*.113,(.22,.040,.06),M["silver"],.018,u,v)
        for dx,dy in [(.183,-.137),(.187,-.205),(.153,-.259)]:
            k.disk(c+u*dx+v*dy+n*.113,.027,.044,M["brass"],n,12)
        mount=Vector((c.x,.032,c.z-.17))
        k.rod(mount,mount+Y*.94,.024,M["iron"])
        for s in SIDES:
            leg=mount+X*s*.244+Z*.24
            k.rod(mount+Y*.25,leg,.029,M["iron"])
            k.disk(leg,.045,.064,M["rubber"],count=10)
            k.rod(mount+Y*.32+X*s*.15,mount+Y*.30+X*s*.18+Z*.29,.031,M["rubber"])
        k.rod(mount+Y*.25,mount-Z*.27,.029,M["iron"])
    return k



def race_gantry():
    k=Model()
    for s in SIDES:
        x=s*3.49
        k.box((x,.12,0),(.46,.24,.55),M["bronze"],.065)
        k.box((x,1.63,0),(.259,3.19,.393),MIDNIGHT,.071)
        k.box((x,1.54,.205),(.056,2.53,.059),M["cyan"],.021)
        k.bar((x,1.98,.037),(s*2.61,3.02,.052),.177,M["brass"])
        k.bar((x,2.21,-.073),(s*2.88,2.97,-.073),.099,M["bronze"])
        for h in (.34,2.64,3.47):
            k.disk((x,h,.221),.058,.046,M["gilt"],Z,count=12)
    k.box((0,3.243,.0),(6.91,.878,.506),M["brass"],.174)
    k.box((0,3.24,.239),(6.73,.731,.082),MIDNIGHT,.111)
    k.box((0,2.855,.166),(6.38,.059,.118),M["cyan"],.028)
    k.box((0,3.247,.295),(3.72,.804,.191),M["rubber"],.148)
    for i in range(4):
        p=Vector(((i-1.5)*.842,3.25,.407))
        k.disk(p,.344,.178,M["iron"],Z,28)
        k.ring(p+Z*.097,.287,.043,M["brass"],Z,28)
        k.disk(p+Z*.116,.246,.058,M["mint"],Z,28)
        for j in range(12):
            a=j*tau/12
            k.disk(p+Vector((cos(a)*.147,sin(a)*.147,.151)),.026,.011,M["ivory"],Z,8)
    for s in SIDES:
        x=s*2.653
        k.box((x,3.244,.317),(1.27,.63,.086),M["gilt"],.084)
        for i in range(6):
            for j in range(3):
                k.box((x+(i-2.5)*.174,3.245+(j-1)*.162,.369),(.175,.162,.025),
                      M["ivory"] if (i+j)%2 else M["rubber"],.003)
        p=Vector((s*3.12,3.66,0))
        k.rod(p,p+Y*1.13,.035,M["gilt"])
        for i in range(5):
            for j in range(3):
                def flag(u,v):
                    return p+Vector((s*u,1.042-v-.14*u,.13*sin(u*8)*(1-v)))
                a,b=i*.17,(i+1)*.17
                c,d=j*.126,(j+1)*.126
                k.add([flag(a,c),flag(b,c),flag(b,d),flag(a,d)],[(0,1,2,3)],
                      M["ivory"] if (i+j)%2 else MAGENTA)
    return k


def stanchion():
    k=Model()
    k.turn((0,0,0),[(.075,.012),(.082,.047),(.066,.083),(.053,.109),(.044,.174),
                    (.038,.325),(.055,.387),(.061,.427),(.049,.464)],M["brass"],count=16)
    k.disk((0,.118,0),.056,.044,M["iron"],count=14)
    k.ring((0,.214,0),.044,.007,M["cyan"],count=14)
    k.ring((0,.355,0),.046,.009,M["pink"],count=14)
    k.oval((0,.49,0),(.062,.056,.062),M["amber"],12,6)
    return k


def pinball():
    k=Model()
    for s in SIDES:
        for j in SIDES:
            foot=Vector((s*.488,.066,j*.827))
            k.bar(foot,(s*.396,.79,j*.686),.078,M["silver"])
            k.disk(foot,.083,.106,M["rubber"],count=14)
            k.ring(foot+Y*.052,.068,.011,M["cyan"],count=14)
    k.box((0,.752,0),(1.184,.34,2.01),PLUM,.107)
    k.box((0,.653,0),(1.13,.073,1.949),M["brass"],.092)
    for s in SIDES:
        k.box((s*.584,.76,0),(.039,.21,1.82),MAGENTA if s<0 else PETROL,.079)
        k.box((s*.610,.68,0),(.036,.032,1.80),M["pink"] if s<0 else M["cyan"],.013)
        for i in range(4):
            p=(s*.614,.765,.50-.237*i)
            star(k,p,.088,M["gilt"],Z,Y*s,.022)
    k.box((0,.756,1.019),(.547,.247,.061),M["iron"],.043)
    for s in SIDES:
        k.box((s*.125,.774,1.061),(.111,.131,.031),M["silver"],.012)
        k.disk((s*.432,.8,1.028),.088,.070,M["brass"],Z,16)
        k.disk((s*.432,.81,1.074),.069,.039,M["pink"] if s<0 else M["cyan"],Z,16)
    y0=1.028
    slope=.284
    tilt=Vector((0,-sin(slope),cos(slope)))
    up=tilt.cross(X)
    def field(x,y,z):
        return X*x+up*y+tilt*z+Y*y0

    k.box(field(0,-.092,0),(1.153,.193,2.025),MIDNIGHT,.085,X,tilt)
    k.box(field(0,.012,0),(1.07,.026,1.957),PETROL,.062,X,tilt)
    for s in SIDES:
        x=s*.561
        k.box(field(x,.047,0),(.076,.118,2.06),M["brass"],.039,X,tilt)
        k.box(field(x,.118,0),(.031,.054,2.03),M["pink"] if s<0 else M["cyan"],.013,X,tilt)
        for z in [-.87,-.48,-.015,.438,.916]:
            p=field(x,.106,z)
            k.rod(p,p+up*.171,.024,M["gilt"])
        k.rod(field(x,.258,-.90),field(x,.258,.93),.023,M["silver"])
        paths=[field(s*(.462+.045*sin(i*tau/26)),.10+.23*(i/26)**2,.65-1.49*i/26)
               for i in range(27)]
        k.tube(paths,[.023]*27,M["silver"])
        k.tube([p-X*s*.077+up*.021 for p in paths],[.014]*27,
               M["pink"] if s<0 else M["cyan"])
        root=field(s*.381,.044,.561)
        axis=Vector((-s*.27,.02,-.14)).normalized()
        outline=[(l+.079*cos(a*pi/8),.065*sin(a*pi/8))
                 for l,first in [(0,4),(.296,-4)] for a in range(first,first+9)]
        k.prism(root+up*.054,outline,.093,MAGENTA,axis,up.cross(axis),.032)
        k.prism(root+up*.106,[(x*.91+.007,z*.73) for x,z in outline],
                .025,M["ivory"],axis,up.cross(axis),.011)
        k.disk(root+up*.120,.035,.025,M["brass"],up,16)
    for x,z,light in [(-.275,-.53,M["cyan"]),(.275,-.53,M["pink"]),(0,-.101,M["amber"])]:
        p=field(x,.035,z)
        k.turn(p,[(.138,.00),(.163,.029),(.156,.049),(.112,.074),(.110,.154),(.173,.164),
                  (.185,.204),(.168,.24),(.118,.266)],M["bronze"],up,24)
        k.ring(p+up*.108,.118,.024,light,up,24)
        k.ring(p+up*.213,.175,.018,M["gilt"],up,24)
        k.disk(p+up*.241,.152,.041,light,up,24)
        star(k,p+up*.266,.090,M["ivory"],X,tilt,.023)
    for j in range(3):
        p=field(0,.035,.123+j*.135)
        k.prism(p,[(0,-.07),(.087,.035),(.050,.046),(0,.002),(-.05,.046),(-.087,.035)],
                .018,M["cyan"],X,tilt)
    k.oval(field(.067,.147,.437),(.129,.126,.129),M["silver"],18,11)
    k.box(field(0,.087,.995),(1.215,.166,.122),M["silver"],.049,X,tilt)
    crest=[(-.655,-.62),(.655,-.62),(.655,.423),(.552,.586),(.333,.704),
           (0,.754),(-.333,.704),(-.552,.586),(-.655,.423)]
    for z,mul,mat,depth in [(-.919,1,MIDNIGHT,.254),(-.778,.985,M["brass"],.081),
                             (-.716,.913,M["cyan"],.053),(-.684,.849,PLUM,.054),
                             (-.646,.792,M["pink"],.041),(-.616,.737,MIDNIGHT,.046)]:
        k.prism((0,1.827,z),[(x*mul,y*mul) for x,y in crest],depth,mat,bevel=.022)
    back=Vector((0,1.929,-.575))
    for i in range(19):
        a=(i+1)*tau/21
        d=Vector((cos(a),sin(a),0))
        k.rod(back+d*.218,back+d*(.337+.073*sin(a)**2),.010,M["cyan"] if i%2 else M["pink"])
    for dep,r,mat in [(0,.314,M["brass"]),(.027,.271,M["amber"]),(.048,.192,MAGENTA)]:
        star(k,back+Z*dep,r,mat,depth=.037)
    k.text("STAR PINBALL",(0,1.484,-.574),.154,M["ivory"],.918)
    for s in SIDES:
        for i in range(7):
            k.disk((s*.653,1.45+i*.136,-.79),.035,.051,M["amber"],X,10)
    return k


def neon_console(index):
    k=Model()
    coat=[MAGENTA,PETROL,PLUM][index]
    light=[M["pink"],M["mint"],M["cyan"]][index]
    k.box((0,.075,0),(1.62,.15,.824),M["bronze"],.098)
    k.box((0,.147,0),(1.59,.039,.81),M["gilt"],.092)
    k.box((0,.517,-.017),(1.525,.888,.735),coat,.123)
    k.box((0,.668,.369),(1.434,.319,.055),M["brass"],.093)
    k.box((0,.668,.399),(1.387,.274,.033),MIDNIGHT,.082)
    k.box((0,.362,.362),(1.301,.321,.053),MIDNIGHT,.076)
    for s in SIDES:
        for j in range(3):
            k.box((s*(.55-j*.036),.27+j*.05,.397),(.291-j*.043,.026,.017),
                  light if j!=1 else M["brass"],.012)
        k.box((s*.747,.522,-.014),(.087,.733,.626),MIDNIGHT,.113)
        k.box((s*.784,.511,-.003),(.026,.613,.462),coat,.073)
        for j in range(3):
            k.box((s*.802,.31+j*.089,.035),(.018,.026,.335-.058*j),light,.011)
    c=Vector((0,.208,.402))
    arc(k,c,X*.264,Y*.263,.018,M["brass"],steps=18)
    for i in range(1,8):
        a=i*pi/8
        k.rod(c,c+Vector((cos(a),sin(a),0))*.246,.010,M["gilt"],count=6)
    tilt=Vector((0,-sin(.19),cos(.19)))
    k.box((0,1.015,0),(1.622,.120,.854),M["brass"],.109,X,tilt)
    k.box((0,1.072,.012),(1.523,.052,.783),MIDNIGHT,.095,X,tilt)
    k.box((0,1.153,-.361),(1.512,.163,.105),PLUM,.067)
    k.box((0,1.156,-.309),(1.443,.105,.039),M["iron"],.041)
    for i in range(9):
        k.disk(((i-4)*.162,1.158,-.276),.034,.036,M["amber"],Z,12)
    return k


def sequence_shell():
    k=Model()
    k.box((0,.12,0),(6.59,.24,.51),MIDNIGHT,.099)
    k.box((0,.218,0),(6.56,.07,.47),M["brass"],.086)
    k.box((0,.203,.261),(6.41,.047,.044),M["pink"],.021)
    for i in range(8):
        x=(i-3.5)*.80
        k.box((x,.249,0),(.65,.102,.27),PLUM,.046)
        k.box((x,.275,-.014),(.58,.046,.23),M["iron"],.029)
    return k


def pinball_shell():
    k=Model()
    for s in SIDES:
        x=s*3.96
        k.box((x,.16,0),(.44,1.05,12.8),PLUM,.115)
        k.box((x+s*.214,.20,0),(.061,.338,12.36),MIDNIGHT,.129)
        k.box((x+s*.252,.22,0),(.045,.067,12.27),M["pink"] if s>0 else M["cyan"],.022)
        k.box((x,.695,0),(.076,.071,12.50),M["pink"] if s>0 else M["cyan"],.029)
        for i in range(9):
            z=(i-4)*1.34
            k.box((x+s*.246,-.17,z),(.093,.23,.31),M["bronze"],.035)
    k.box((0,.12,6.12),(8.36,.72,.56),PLUM,.148)
    k.box((0,.51,5.896),(8.26,.084,.109),M["cyan"],.044)
    k.box((0,.095,6.412),(7.94,.329,.076),MIDNIGHT,.131)
    for s in SIDES:
        for i in range(5):
            k.box((s*(1.20+i*.424),.095,6.461),(.258,.046,.022),M["pink"],.020)
    return k


def main():
    if bpy.app.version[:2] != (5,3):
        raise RuntimeError(f"Expected Blender 5.3, got {bpy.app.version_string}")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    export("winter_pine_kit",{f"{prefix}{i}":pine(i,distant) for i in range(3)
                              for prefix,distant in (("Pine",False),("DistantPine",True))})
    export("winter_chalet_kit",{f"Chalet{i}":chalet(i) for i in range(3)})
    export("winter_fountain_basin",{"Basin":fountain()})
    export("winter_planter",{"Planter":planter()})
    export("ocean_container",{
        "Red":cargo_container("Red","A83D3D","70262A"),
        "Blue":cargo_container("Blue","225E83","193C59"),
        "Navy":cargo_container("Navy","263F5D","14293C"),
        "Teal":cargo_container("Teal","187E7B","155757"),
        "Ochre":cargo_container("Ochre","D39926","A0681C"),
        "Passage":open_container()})
    export("ocean_gantry_crane",{"Gantry":gantry(),"TravellingGear":travelling_gear()})
    export("ocean_trolley_scale",{"PortersScale":trolley_scale()})
    export("ocean_lighthouse",{"Lighthouse":lighthouse(),"Optic":lighthouse_optic()})
    export("ocean_liner",{"Liner":liner()})
    export("ocean_console_shell",{
        "Sorter":ocean_console(0), "Freight":ocean_console(1), "Helm":ocean_console(2),
        "ActivityDesk":activity_ocean_console()})
    export("neon_skyline_kit",{f"Tower{i}":skyline(i) for i in range(7)})
    export("neon_drums",{"Drums":drums()})
    export("neon_guitars",{"Guitars":guitar_row()})
    export("neon_track_gantry",{"StartingGate":race_gantry(),"Stanchion":stanchion()})
    export("neon_pinball",{"Showcase":pinball()})
    export("neon_console_shell",{
        "DrumDesk":neon_console(0), "KartDesk":neon_console(1), "PinballDesk":neon_console(2),
        "SequenceRail":sequence_shell(),"PinballCabinet":pinball_shell()})


if __name__ == "__main__":
    main()

