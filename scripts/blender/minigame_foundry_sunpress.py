"""Blender 5.3 --background --factory-startup --python minigame_foundry_sunpress.py [-- --proof]

Dimensions in stage metres, relative to the turntable centre (0, 0, -4).
The proof option also renders the game camera and bottom dead centre to TEMP.
"""
import sys
import tempfile
from math import cos, sin, pi, tau
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from prop_mesh import material, point
from hero_foundry_orbital_aurora import (
    O, X, Y, Z, v, add, commit, disk, ring, turn, bar, strut, rod, tube,
    radial, sweep, curve, gold, edge, steel, copper, jade, cream, fire, light,
)

OUT = HERE.parents[1] / "assets/props/minigames/foundry_sunpress.glb"
iron = material("Blackened cast iron", "303039", .55, .42, .09)
soot = material("Recess", "171522", .33, .49, .06)
bronze = material("Florentine bronze", "ad592b", .64, .32, .16)
red = material("Vermilion", "bb3022", .27, .24, .32)
heat = material("Red heat", "f63b0d", .14, .32, 1.15)
mint = material("Ready", "31ffc0", .08, .29, 1.1)
honey = material("Sun glass", "ffa325", .15, .22, .53)
seam = material("Strike seam", "ffb244", .15, .33, 1.5)
rim = material("Frame alloy", "913e21", .48, .32, .25)
marker = material("Index", "ffcf6e", .25, .32, .65)
lamp = material("Register", "562817", .28, .29, .12)
LANE, BED, REST, CONTACT, PITCH = 1.5, .69, 1.55, .73, 1.02


def collar(c, outer, inner, depth, paint, axis=Y, n=40):
    # An actual open bore, including the inner wall.
    d = depth / 2
    b = min(.015, depth * .22, (outer-inner) * .23)
    turn(c, axis, [(-d, outer-b), (b-d, outer), (d-b, outer), (d, outer-b),
                   (d, inner+b), (d-b, inner), (b-d, inner), (-d, inner+b)], paint, n, True)


def sun(c, radius, normal, height, bright=edge, shade=gold, count=16):
    """Split facets with a raised ridge. All relief fits in [0, height]."""
    for i in range(count):
        ray = radial(i*tau/count, X, normal.cross(X))
        side = normal.cross(ray)
        p = c + ray*radius*.30
        q = c + ray*radius*(1 if i % 2 == 0 else .74)
        tip = c + ray*radius*.46 + normal*height*.9
        span = side*radius*.115
        add([p, p-span+ray*radius*.13, q, tip], [(0, 1, 3), (1, 2, 3)], shade)
        add([p, tip, q, p+span+ray*radius*.13], [(0, 1, 3), (1, 2, 3)], bright)
    disk(c+normal*height*.5, radius*.29, height, bright, normal, 24)


def bolt(c, axis=Z, r=.045):
    rod(c-axis*.004, c+axis*r*.25, r, soot, 10)
    rod(c+axis*r*.24, c+axis*r*.62, r*.74, edge, 6)


def frame():
    bar(v(0, -.385, .36), (5.9, .43, 1.27), iron)
    for s in (-1, 1):
        foot = v(s*2.53, 0, .46)
        # Recessed flutes share a continuous turned surface with the lands.
        bar(foot-Y*.145, (.99, .9, 1.04), iron)
        bar(foot+Y*.28, (.97, .095, 1.01), gold)
        turn(foot, Y, [(.325,.44),(.43,.44),(.51,.38),(.61,.355),(.68,.306),
                       (2.31,.306),(2.49,.40),(2.58,.40)], bronze, 40)
        for k in range(16):
            ray = radial(k*tau/16, X, Z)
            rod(foot+ray*.302+Y*.66, foot+ray*.302+Y*2.35, .036, gold, 8)
        for h, r, d, m in [(.44,.46,.06,edge),(.62,.38,.12,jade),(.69,.369,.039,gold),
                           (.77,.34,.042,edge),(2.25,.34,.05,edge),(2.34,.38,.108,jade),
                           (2.45,.401,.072,gold),(2.54,.461,.066,edge)]:
            disk(foot+Y*h,r,d,m,Y,32)
        # Return pipe, ferrules and stepped side cheek.
        pipe = foot + X*s*.57
        rod(pipe-Y*.35, pipe+Y*2.34, .101, copper, 16)
        tube([pipe+Y*2.34]+[pipe+Y*(2.34+.34*sin(i*pi/20))-X*s*.34*(1-cos(i*pi/20))
                              for i in range(1,11)],.101,copper,14)
        for h in (.18,.36,1.42,2.23):
            disk(pipe+Y*h,.132,.081,gold,Y,16)
        for i in range(3):
            bar(v(s*(2.55+i*.17),2.84,.51), (.22,.89-i*.15,.83), jade)
        for i in range(4):
            bolt(v(s*(.81+i*.47), 2.82, 1.012), Z, .058)
        for i in range(3):
            bar(v(s*(1.01+i*.425),2.69,.94),(.365,.072,.08),fire)
        # Thin copper oil lines traced along the top of the bridge.
        path = curve(v(s*2.52,3.07,.46),v(s*2.52,3.51,.46),
                     v(s*.61,3.50,.65),v(s*.38,3.07,1.35),16)
        tube(path,.067,copper,10)
    bar(v(0,2.862,.51), (5.48,.585,.84), iron)
    for h in (2.57,3.13):
        bar(v(0,h,.51),(5.7,.086,.93),bronze)
        bar(v(0,h,.987),(5.61,.031,.045),edge)
    bar(v(0,2.825,.95),(4.84,.155,.108),jade)
    commit("FoundryFrame")


def ram():
    # Each rod enters a through-bore. At impact the rod still overlaps
    # the sleeve by 0.17 m. No solid crossbeam crosses either rod's travel.
    for s in (-1,1):
        c = v(s*.365,0,LANE)
        for h,r,d,m in [(2.26,.165,.096,gold),(2.49,.152,.376,iron),
                        (2.72,.183,.105,copper),(2.927,.178,.32,jade),
                        (3.099,.197,.07,gold),(3.155,.153,.043,edge)]:
            collar(c+Y*h,r,.092,d,m,Y,24)
        bar(v(s*.365,2.91,1.053),(.377,.39,.59),bronze)
        collar(c+Y*3.197,.149,.092,.052,bronze,Y,24)
        disk(c+Y*3.248,.163,.05,gold,Y,24)
        for h in (2.4,2.51,2.62,2.84,3.01):
            collar(c+Y*h,.18,.147,.03,gold,Y,24)
    bar(v(0,2.882,1.44),(.45,.38,.31),iron)
    for s in (-1,1):
        for j in range(3):
            strut(v(0,2.74+j*.085,1.61),v(s*.17,2.84+j*.085,1.61),.04,.028,
                  light if j==0 else gold)
    commit("HydraulicGuides")
    home = v(0,REST,LANE)
    for s in (-1,1):
        a = home+X*s*.365
        rod(a+Y*.45,a+Y*1.65,.082,steel,24)
        disk(a+Y*.518,.126,.065,gold)
    bar(home+Y*.287,(1.01,.39,.745),iron)
    bar(home+Y*.458,(1.075,.081,.798),gold)
    bar(home+Y*.155,(1.042,.046,.776),copper)
    for s in (-1,1):
        for j in range(3):
            bar(home+v(s*(.26+j*.071),.304,.376),(.036,.208-j*.038,.026),bronze)
        bolt(home+v(s*.448,.208,.373),Z,.033)
    front = home+v(0,.281,.392)
    disk(front,.228,.054,jade,Z,32)
    ring(front+Z*.029,.213,.015,gold)
    sun(front+Z*.029,.185,Z,.029,light,gold)
    # Negative sun inlay framed by a lapped rim. No relief projects below y=0.
    disk(home+Y*.082,.335,.069,bronze,Y,40)
    disk(home+Y*.033,.273,.037,steel,Y,40)
    collar(home+Y*.011,.271,.233,.022,gold)
    sun(home+Y*.0145,.221,-Y,.0145,soot,iron)
    commit("DieRam",home)


def instruments():
    for s in (-1,1):
        c = v(1.74*s,2.072,.84)
        bar(c+v(0,.26,-.23),(.52,.82,.39),iron)
        disk(c,.471,.28,bronze,Z,40)
        disk(c+Z*.14,.43,.073,jade,Z,40)
        disk(c+Z*.21,.13,.129,steel,Z)
    commit("InstrumentBearings")
    c = v(-1.74,2.072,1.22)
    collar(c,.657,.495,.172,iron,Z,64)
    for r,d,m in [(.638,.023,gold),(.535,.019,copper),(.493,.015,edge)]:
        ring(c+Z*.086,r,d,m,Z,64)
    for k in range(8):
        d = radial(k*tau/8)
        w = Z.cross(d)
        path = curve(c+d*.118,c+d*.32-w*.035,c+d*.385+w*.17,c+d*.544+w*.125,10)
        tube(path,.056,gold,10)
        tube([p+Z*.051 for p in path],.012,edge,6)
    for j in range(24):
        d = radial(j*tau/24)
        rod(c+d*.584+Z*.085,c+d*.584+Z*.101,.023,light if j%6==0 else bronze,8)
    collar(c,.194,.137,.245,copper,Z,32)
    disk(c+Z*.117,.158,.054,gold,Z,8)
    disk(c+Z*.156,.102,.042,iron,Z,8)
    disk(c+Z*.183,.059,.033,light,Z,16)
    commit("Flywheel",c)
    c = v(1.74,2.072,1.193)
    disk(c,.608,.261,bronze,Z,56)
    disk(c+Z*.127,.574,.081,gold,Z,56)
    disk(c+Z*.16,.514,.043,cream,Z,56)
    ring(c+Z*.185,.513,.023,soot,Z,56)
    ring(c+Z*.169,.557,.022,edge,Z,56)
    # Manometer sweep from +120 to -120 degrees. The final 48 degrees are green.
    p = c+Z*.184
    for i in range(40):
        a = pi/2 + (20-i)*pi/30
        u,w = radial(a),radial(a-pi/30)
        add([p+u*.361,p+w*.361,p+w*.452,p+u*.452],[(0,1,2,3)],
            mint if i>=32 else (red if i<8 else gold))
    for i in range(41):
        d = radial(pi/2 + (20-i)*pi/30)
        strut(p+d*(.287 if i%4==0 else .378)+Z*.006,p+d*.456+Z*.006,
              .021 if i%4==0 else .01,.006,soot)
    sun(p-Y*.265,.148,Z,.012,bronze,copper,12)
    for s in (-1,1):
        bolt(p+X*.295*s-Y*.316,Z,.029)
    commit("PressureGauge")
    hub = p+Z*.033
    sweep([[hub+X*x+Y*y+Z*z for x,y in [(-.036,-.114),(.036,-.114),(.012,.355),(0,.433),(-.012,.355)]]
           for z in (-.01,.01)],soot)
    disk(hub,.083,.045,bronze,Z)
    disk(hub+Z*.024,.052,.025,red,Z)
    commit("GaugeNeedle",hub)


def anvil():
    turn(O,Y,[(-.6,2.14),(-.51,2.23),(-.36,2.23),(-.32,2.12),(-.12,2.12),
              (-.072,2.19),(.068,2.19),(.086,2.085)],iron,72)
    for h,r,m in [(-.35,2.2,bronze),(-.128,2.115,fire),(.041,2.184,gold)]:
        ring(Y*h,r,.034,m,Y,72)
    for j in range(36):
        d = radial(j*tau/36,X,Z)
        bolt(d*2.112-Y*.235,d,.071)
    commit("AnvilBed")
    # A flush rotating steel platen. The hot radial bars pass beneath the
    # workpieces, extending beyond both sides of the die for visibility.
    disk(Y*.345,2,.49,iron,Y,80)
    disk(Y*.622,1.988,.105,soot,Y,80)
    for h,r,m in [(.16,2,bronze),(.48,2,gold),(.533,2,heat),(.63,1.986,gold)]:
        ring(Y*h,r,.021,m,Y,80)
    for i in range(48):
        d = radial(i*tau/48,X,Z)
        rod(d*1.991+Y*.215,d*1.991+Y*.421,.026,bronze if i%2 else gold,8)
    for j in range(24):
        a = .35+(j+.5)*tau/24
        d = radial(a,X,Z)
        bar(d*1.854+Y*.678,(.184,.012,.037),edge if j%3==0 else bronze,d,Y)
    for r in (1.272,1.722):
        ring(Y*.679,r,.008,gold,Y,80)
    disk(Y*.668,1.146,.022,jade,Y,64)
    for r in (.971,1.034,1.123):
        ring(Y*.68,r,.008,gold,Y,64)
    sun(Y*.682,.905,Y,.007,edge,copper,24)
    for i in range(24):
        d = radial(tau*i/24,X,Z)
        rod(d*1.08+Y*.679,d*1.08+Y*.688,.021,edge,8)
    commit("Turntable")
    collar(Y*.679,1.698,1.302,.009,rim,Y,80)
    commit("FrameAlloy")
    disk(Y*.679,.951,.006,honey,Y,64)
    commit("SunGlass")
    for i in range(4):
        d = radial(.35+i*pi/2,X,Z)
        c = d*LANE
        bar(c+Y*.68,(.46,.02,.17),seam,d,Y)
        for s in (-1,1):
            u = d*s
            w = Y.cross(u)
            tip = c+Y*.689
            outline = [(.216,-.045),(.346,-.045),(.346,-.12),(.465,0),
                       (.346,.12),(.346,.045),(.216,.045)]
            sweep([[tip+u*x+w*z+Y*h for x,z in outline] for h in (-.004,0)],seam)
        commit("Seam%d"%i)
    # Fixed index, proud of the table and free of the moving rim.
    bar(v(0,.296,2.156),(.66,.55,.244),iron)
    bar(v(0,.613,2.184),(.771,.114,.303),gold)
    bar(v(0,.684,2.175),(.713,.048,.26),jade)
    commit("IndexPlinth")
    for s in (-1,1):
        strut(v(0,.727,2.035),v(s*.271,.727,2.275),.086,.035,marker,Y)
    commit("StrikeIndex")


def conveyor():
    # Curved filler plates end just outside the turntable; rollers take over
    # beyond x=1.81. The entire transport surface lies at or below BED.
    for s in (-1,1):
        for j in range(16):
            z = LANE-.335+j*.67/16
            w = z+.67/16
            p = [(s*(2.029**2-z*z)**.5,z),(s*1.81,z),
                 (s*1.81,w),(s*(2.029**2-w*w)**.5,w)]
            if s > 0:
                p.reverse()
            add([v(x,BED,a) for x,a in p],[(0,1,2,3)],iron)
        for side in (-1,1):
            z = LANE+side*.397
            bar(v(s*3.34,.479,z),(3.2,.341,.119),iron)
            bar(v(s*3.34,.676,z),(3.21,.09,.133),bronze)
            bar(v(s*3.34,.732,z),(3.205,.036,.129),gold)
            for j in range(9):
                bolt(v(s*(1.9+j*.351),.526,z+side*.061),Z*side,.051)
        for i in range(18):
            c = v(s*(1.9+i*.17),BED-.079,LANE)
            rod(c-Z*.343,c+Z*.343,.078,steel if i%2 else bronze,16)
            for k in (-1,1):
                rod(c+Z*k*.208,c+Z*k*.26,.079,iron,16)
        for x in (2.32,3.86):
            bar(v(s*x,-.115,LANE),(.49,.957,.74),jade)
            bar(v(s*x,-.49,LANE),(.608,.155,.824),iron)
            bar(v(s*x,.19,LANE),(.588,.078,.801),gold)
        # Return hoods cover the point where the next billet/coin is recycled.
        for k in (-1,1):
            bar(v(s*4.078,.868,LANE+k*.414),(1.65,.34,.11),iron)
        bar(v(s*4.078,1.05,LANE),(1.65,.144,.952),jade)
        for x in (3.32,4.74):
            bar(v(s*x,1.128,LANE),(.076,.05,.97),gold)
        for i in range(3):
            for k in (-1,1):
                a = v(s*(3.78+.256*i),1.127,LANE)
                strut(a+X*.079,a-X*.079+Z*.194*k,.051,.023,light,Y)
    # Four insulated bezels in order, matching the original progress bank.
    bar(v(-2.1,.444,2.047),(1.67,.355,.277),jade)
    bar(v(-2.1,.619,2.047),(1.687,.062,.301),bronze)
    for i in range(4):
        c = v(-2.7+i*.4,.65,2.047)
        disk(c,.127,.054,gold,Y,20)
        disk(c+Y*.03,.103,.017,soot,Y,20)
    commit("FeedRollers")
    for i in range(4):
        c = v(-2.7+i*.4,.696,2.047)
        disk(c,.085,.026,lamp,Y,16)
        commit("Register%d"%i,c)


def tokens():
    c = v(0,BED,LANE)
    disk(c+Y*.016,.272,.032,heat,Y,40)
    disk(c+Y*.036,.233,.008,fire,Y,40)
    ring(c+Y*.034,.248,.006,light,Y,40)
    commit("HotBlank",c)
    c += X*PITCH
    disk(c+Y*.013,.282,.026,gold,Y,48)
    disk(c+Y*.026,.24,.004,bronze,Y,40)
    collar(c+Y*.032,.272,.246,.012,edge,Y,48)
    for i in range(36):
        d = radial(tau*i/36,X,Z)
        rod(c+d*.279+Y*.006,c+d*.279+Y*.022,.005,edge,6)
    sun(c+Y*.028,.226,Y,.012,edge,gold)
    commit("SunMedallion",c)


def proof():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 6
    scene.cycles.use_denoising = True
    scene.render.resolution_x,scene.render.resolution_y = 1280,720
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.world.color = (.042,.023,.035)
    bpy.ops.object.camera_add(location=point(v(0,3.55,6.3)))
    cam = scene.camera = bpy.context.object
    cam.data.sensor_fit = 'VERTICAL'
    cam.data.angle = pi/4
    cam.rotation_euler = (point(v(0,.4,0))-cam.location).to_track_quat('-Z','Y').to_euler()
    for pos, color, power, size in [(v(3,5,4),(1,.78,.54),560,4),
                                     (v(-4,4,-3),(.44,.93,1),810,4),
                                     (v(-1,2,5),(1,.58,.34),190,3)]:
        bpy.ops.object.light_add(type='AREA',location=point(pos))
        obj = bpy.context.object
        obj.rotation_euler = (point(Y)-obj.location).to_track_quat('-Z','Y').to_euler()
        obj.data.energy, obj.data.size, obj.data.color = power, size, color
    objects = bpy.data.objects
    for name, indices in [('HotBlank',range(-4,0)),('SunMedallion',range(2,5))]:
        for i in indices:
            dupe = objects[name].copy()
            scene.collection.objects.link(dupe)
            dupe.location.x = i*PITCH
    objects["GaugeNeedle"].rotation_euler.y = -.96
    for label in ('ready','contact'):
        if label == 'contact':
            objects["DieRam"].location.z = CONTACT
            objects["HotBlank"].data = objects["SunMedallion"].data
            objects["GaugeNeedle"].rotation_euler.y = 1.86
            for key in ['Turntable','SunGlass','FrameAlloy']+['Seam%d'%i for i in range(4)]:
                objects[key].rotation_euler.z = .35-pi/2
        scene.render.filepath = str(Path(tempfile.gettempdir())/('sunpress_'+label+'.png'))
        bpy.ops.render.render(write_still=True)


if __name__ == '__main__':
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
    for build in (frame, ram, instruments, anvil, conveyor, tokens):
        build()
    OUT.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', export_yup=True,
                              export_texcoords=False, export_animations=False)
    if '--proof' in sys.argv:
        proof()

