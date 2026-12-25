"""Room 101 gallery frame. Coordinates in Godot metres, front toward +Z.
blender -b --factory-startup -noaudio --python-exit-code 1 -P room101_frame.py -- --out room101-frame.glb
python -B room101_frame.py --check    # numerical geometry guards only
"""
import argparse
from math import cos, sin, tau
from pathlib import Path
import sys

WALNUT, INK, GOLD, BRONZE, OPAL = range(5)
FINISHES = [
    ("Quartered walnut", "694536", 0.0, .50, 0),
    ("Ebony recess", "372322", 0.0, .63, 0),
    ("Champagne brass", "d5a05b", .53, .42, 0),
    ("Aged brass", "88623c", .37, .54, 0),
    ("Honey opal", "ffdab1", 0.0, .52, .68),
]
V, F, M = [], [], []
index = {}


def face(material, points):
    # Weld shared edges of the mitres and the facets of the spun components.
    ids = []
    for p in points:
        xyz = tuple(round(n, 7) for n in p)
        if xyz not in index:
            index[xyz] = len(V)
            V.append(xyz)
        ids.append(index[xyz])
    F.append(ids)
    M.append(material)


def plaque(mat, x, y, w, h, back, front, corner, bevel):
    # Clipped corners and a single bright bevel, avoiding tiny bevel modifier seams.
    def ring(inset,z):
        a, b, c = w*.5-inset, h*.5-inset, corner-inset*.59
        assert 0 < c < min(a,b)
        return [(x+u,y+v,z) for u,v in [(-a+c,-b),(a-c,-b),(a,-b+c),
                (a,b-c),(a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c)]]
    loops = [ring(0,back),ring(0,front-bevel),ring(bevel,front)]
    for lower, upper in zip(loops,loops[1:]):
        for i in range(8):
            face(mat,[lower[i-1],lower[i],upper[i],upper[i-1]])
    face(mat,loops[-1])
    face(mat,list(reversed(loops[0])))


def quarter(x,y,z,n):
    for _ in range(n):
        x,y = -y,x
    return (x,y,z)


def moulding():
    # Continuous half-width / depth profile from shadow rebate out to wall.
    # True 45-degree mitres share a common corner instead of overlapping bars.
    path = [
        (1.042,.034,INK), (1.042,.047,INK), (1.020,.047,BRONZE),
        (1.020,.054,GOLD), (1.027,.064,GOLD), (1.042,.064,GOLD),
        (1.050,.055,BRONZE), (1.057,.055,INK), (1.062,.061,WALNUT),
        (1.073,.065,WALNUT), (1.083,.065,BRONZE), (1.089,.060,INK),
        (1.092,.060,WALNUT), (1.105,.065,WALNUT), (1.120,.077,WALNUT),
        (1.132,.093,BRONZE), (1.138,.096,INK), (1.142,.096,GOLD),
        (1.147,.106,GOLD), (1.153,.106,WALNUT), (1.193,.106,GOLD),
        (1.198,.101,BRONZE), (1.198,.095,INK), (1.202,.095,GOLD),
        (1.208,.098,GOLD), (1.215,.095,WALNUT), (1.220,.087,WALNUT),
        (1.220,.041,INK), (1.205,.026,INK), (1.205,.005,INK),
    ]
    for side in range(4):
        for (r,d,mat),(s,e,_) in zip(path,path[1:]):
            face(mat,[quarter(u,v,w,side) for u,v,w in [(-r,r,d),(r,r,d),(s,s,e),(-s,s,e)]])
        # Four small tapered marquetry flecks along the broad walnut flat.
        for sign in [-1,1]:
            for x, length in [(.75,.18),(.998,.035)]:
                face(GOLD,[quarter(sign*x+u,1.173+v,.107,side)
                           for u,v in [(-length,0),(0,-.006),(length,0),(0,.006)]])
    # Recessed support is behind the separate 2.06 m painted quad at d=.042.
    plaque(INK,0,0,2.388,2.388,0,.034,.017,.003)
    # Deco corner escutcheons, stepped like the crown above reception.
    shape = [(1.04,1.159),(1.146,1.159),(1.159,1.146),(1.159,1.04),
             (1.187,1.068),(1.187,1.17),(1.17,1.187),(1.068,1.187)]
    for side in range(4):
        lo,hi = [[quarter(u,v,d,side) for u,v in shape] for d in (.105,.111)]
        for i in range(len(shape)):
            face(BRONZE,[lo[i-1],lo[i],hi[i],hi[i-1]])
        face(GOLD,hi)
        x,y,_ = quarter(1.167,1.167,0,side)
        screw(x,y,.111,.013,side*.5+.6)


def spin(mat,center,axis,profile,n=12):
    # (offset, radius) from negative to positive axis. U cross V = axis.
    x,y,z = center
    def pt(a,r,theta):
        u,v = r*cos(theta),r*sin(theta)
        if axis=="z":
            return (x+u,y+v,z+a)
        return (x+a,y+u,z+v)
    loops = [[pt(a,r,i*tau/n) for i in range(n)] for a,r in profile]
    for left,right in zip(loops,loops[1:]):
        for i in range(n):
            face(mat,[left[i-1],left[i],right[i],right[i-1]])
    face(mat,list(reversed(loops[0])))
    face(mat,loops[-1])


def screw(x,y,z,r,angle):
    spin(BRONZE,(x,y,z),"z",[(-.001,r),(.002,r),(.005,r*.84)],10)
    ca,sa = cos(angle),sin(angle)
    face(INK,[(x+r*(u*ca-v*sa),y+r*(u*sa+v*ca),z+.0056)
              for u,v in [(-.68,-.12),(.68,-.12),(.68,.12),(-.68,.12)]])


def hardware():
    # Independent, shallow beveled brass catalogue label just below the frame.
    plaque(INK,0,-1.39,.792,.160,0,.014,.026,.004)
    plaque(BRONZE,0,-1.39,.770,.144,.013,.024,.020,.005)
    plaque(GOLD,0,-1.39,.748,.126,.023,.030,.016,.004)
    for sign in (-1,1):
        screw(sign*.341,-1.39,.030,.010,sign*.46)
    # Pair of wall saddles and cantilever supports. No lights or moving nodes.
    for sign in (-1,1):
        x = .346*sign
        plaque(BRONZE,x,1.452,.119,.174,0,.027,.029,.008)
        plaque(GOLD,x,1.452,.090,.150,.026,.034,.019,.004)
        for d in (-.052,.052):
            screw(x,1.452+d,.034,.008,.53*sign)
        spin(BRONZE,(x,1.452,0),"z",[(.032,.034),(.048,.034),(.061,.017),(.209,.017),(.223,.023)])
        spin(GOLD,(x,1.452,0),"z",[(.053,.026),(.071,.026)])
    # Shallow barrel shade with rolled seams, two brass ferrules and faceted end bells.
    center = (0,1.452,.260)
    spin(BRONZE,center,"x",[(-.595,.054),(-.586,.060),(.586,.060),(.595,.054)],16)
    for sign in (-1,1):
        for at in (.346,.534):
            spin(GOLD,(sign*at,1.452,.260),"x",[(-.013,.061),(-.010,.065),(.010,.065),(.013,.061)],16)
        cap = sorted([(sign*a,r) for a,r in [(.585,.060),(.590,.066),(.607,.066),(.615,.051),(.622,.045)]])
        spin(GOLD,center,"x",cap,16)
        spin(INK,(sign*.623,1.452,.260),"x",[(-.002,.025),(.002,.025)],12)
    # Diffuser nests into the lower shade. A narrow front strip remains visible at eye level.
    spin(OPAL,(0,1.403,.266),"x",[(-.527,.031),(.527,.031)],12)

def guards():
    lo = tuple(min(p[i] for p in V) for i in range(3))
    hi = tuple(max(p[i] for p in V) for i in range(3))
    assert lo==(-1.22,-1.47,0) and hi==(1.22,1.539,.326), (lo,hi)
    triangles = sum(len(f)-2 for f in F)
    assert triangles<=3000 and len(set(M))==5
    assert len({tuple(sorted(f)) for f in F})==len(F)
    for f in F:
        assert len(set(f))==len(f)
        pts = [V[i] for i in f]
        # Newell's area vector for every planar face, including concave L brackets.
        pnext = pts[1:]+pts[:1]
        normal = [sum(a[i]*b[(i+1)%3]-b[i]*a[(i+1)%3] for a,b in zip(pts,pnext)) for i in range(3)]
        assert sum(n*n for n in normal)>1e-14
        if max(p[2] for p in pts)>.034 and min(p[2] for p in pts)<=.042:
            # The only wall-contacting objects within the projected frame are
            # the backing board and the support under the outer rebate.
            assert any(min(sign*p[i] for p in pts)>=1.04 for sign in (-1,1) for i in (0,1))
    print("ROOM101",len(V),"vertices before hard splits,",triangles,"triangles,",len(set(M)),"surfaces",lo,hi)
    return triangles


def export(path,expected):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    geom = bpy.data.meshes.new("Room101Joinery")
    geom.from_pydata([(x,-z,y) for x,y,z in V],[],F)
    assert not geom.validate(verbose=True)
    geom.update()
    geom.calc_loop_triangles()
    assert len(geom.loop_triangles)==expected
    def linear(v):
        return v/3294.6 if v<=10 else ((v/255+.055)/1.055)**2.4
    for name,rgb,metal,rough,energy in FINISHES:
        mat = bpy.data.materials.new(name)
        base = (*map(linear,bytes.fromhex(rgb)),1)
        mat.diffuse_color = base
        mat.use_nodes = True
        shader = mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = base
        shader.inputs["Metallic"].default_value = metal
        shader.inputs["Roughness"].default_value = rough
        if energy:
            shader.inputs["Emission Color"].default_value = base
            shader.inputs["Emission Strength"].default_value = energy
        geom.materials.append(mat)
    for polygon,slot in zip(geom.polygons,M,strict=True):
        polygon.material_index = slot
    obj = bpy.data.objects.new("Room101Joinery",geom)
    bpy.context.collection.objects.link(obj)
    path.parent.mkdir(parents=True,exist_ok=True)
    result = bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",
        export_yup=True,export_animations=False,export_cameras=False,export_lights=False,
        export_texcoords=False,export_normals=True,export_tangents=False)
    assert "FINISHED" in result, result


if __name__=="__main__":
    parser = argparse.ArgumentParser()
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--out",type=Path)
    mode.add_argument("--check",action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else sys.argv[1:])
    moulding()
    hardware()
    budget = guards()
    if args.out:
        if args.out.suffix.lower()!=".glb":
            parser.error("--out must name a .glb")
        export(args.out.resolve(),budget)
