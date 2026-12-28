"""What the tides bring along: a gilded shell with a pearl and a bottle from the
liner. The player vacuums them up, see game/scale/deliveries/tidal_errand.gd.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -noaudio \
    --python-exit-code 1 -P scripts/blender/tidal_flotsam.py

Godot metres, +Y up. The shell stands on its origin and opens towards +Z. The
bottle lies along X round its origin, which is its waterline.
"""
from math import cos, sin, pi, tau
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_tidal_reef import Kit, V, UP, X, Z, finish, reset, export
from polish_tidal import face_out


def shell():
    k = Kit()
    gilt = k.mat(finish("FlotsamGilt", "ffcf6b", 0.85, 0.24, 0.35, double=True))
    rose = k.mat(finish("FlotsamRose", "f27289", 0.15, 0.32, 0.25, double=True))
    pearl = k.mat(finish("FlotsamPearl", "fff3fb", 0.25, 0.12, 0.46))
    lining = k.mat(finish("FlotsamLining", "ffd29e", 0.19, 0.21, 0.23, double=True))
    hinge = V((0, 0.07, -0.13))
    # Two fluted halves, each a gilded back with a rosy lining.
    for out, normal in ((V((0, 0.10, 1)), UP), (V((0, 1, 0.34)), V((0, -0.34, 1)))):
        first = len(k.m)
        tips = k.scallop(hinge, out, normal, 0.44, 1.12, 9, rose, rows=5, depth=0.022, cup=0.30)
        for i in range(first, len(k.m)):
            row, col = divmod(i-first, 18)
            if row == 0 or (row <= 3 and col % 4 in (1,2)):
                k.m[i] = lining
        rim = k.scallop(hinge - normal.normalized() * 0.016, out, normal, 0.45, 1.13, 9, gilt, rows=5, depth=0.022, cup=0.30)
        k.tube(rim, 0.012, gilt, 6)
        for tip in tips[1::4]:
            k.ellipsoid(tip+normal.normalized()*.006, (.012,)*3, pearl, 6, 4)
    k.tube([hinge + X * x for x in (-0.13, -0.05, 0.05, 0.13)], [0.020, 0.032, 0.032, 0.020], gilt, 8)
    k.torus(V((0, .077, .07)), .071, .009, gilt, UP, 16, 5)
    k.ellipsoid(V((0, 0.125, 0.07)), (0.085, 0.085, 0.085), pearl, 20, 12)
    return k.build("FlotsamShell")


def bottle():
    k = Kit()
    glass = k.mat(finish("FlotsamGlass", "0c897a", 0.18, 0.12, 0.18))
    gilt = k.mat(finish("FlotsamBrass", "ffcf6b", 0.9, 0.24, 0.2))
    label = k.mat(finish("FlotsamLabel", "f7ecd2", 0.0, 0.7, 0.12))
    cork = k.mat(finish("FlotsamCork", "b98554", 0.0, 0.9))
    ink = k.mat(finish("FlotsamInk", "14375c", 0.1, 0.5))
    a = V((-0.30, 0, 0))
    # A champagne shape: punt, body, long shoulder, neck.
    k.lathe(a, [(0, 0.05), (0.07, 0.015), (0.105, 0.0), (0.125, 0.03), (0.127, 0.27), (0.112, 0.34), (0.070, 0.42),
                (0.045, 0.48), (0.042, 0.585), (0, 0.585)], glass, 24, axis=X)
    k.lathe(a, [(0.128, 0.09), (0.131, 0.09), (0.131, 0.24), (0.128, 0.24)], label, 24, axis=X, loop=True)
    for x in (0.105, 0.225):
        k.torus(a + X * x, 0.131, 0.005, ink, X, 24, 6)
    k.torus(a + X * 0.055, 0.127, 0.008, gilt, X, 24, 6)
    # Gilded foil, rolled cork and a wax shoulder seal. Repeat the liner's
    # compass rose around the paper band so the mark survives a roll.
    k.lathe(a, [(0.046, 0.475), (0.050, 0.475), (0.050, 0.575), (0.046, 0.575)], gilt, 18, axis=X, loop=True)
    k.torus(a + X * 0.578, 0.047, 0.010, gilt, X, 18, 8)
    k.lathe(a, [(0.036, 0.57), (0.038, 0.625), (0.030, 0.64), (0, 0.64)], cork, 14, axis=X)
    k.torus(a+X*.603, .038, .004, ink, X, 14, 5)
    seal = k.mat(finish("LinerWax", "b72d4c", 0.13, 0.35, 0.11))
    for direction in (UP, Z, -UP, -Z):
        p = a + X*.165 + direction*.13
        k.cyl(p, .049, .009, ink, direction, 14)
        star = [(r*cos(tau*i/16),r*sin(tau*i/16)) for i,r in enumerate([.045,.013,.031,.013]*4)]
        k.slab(star, p+direction*.006, X, direction.cross(X), .006, gilt)
        if direction in (UP,-UP):
            q = a+X*.321+direction*.117
            k.cyl(q, .032, .015, seal, direction, 12)
            k.torus(q+direction*.009,.02,.004,gilt,direction,12,5)
    return k.build("FlotsamBottle")


if __name__ == "__main__":
    reset()
    export([shell(), bottle()], "tidal_flotsam.glb", (-0.46, -0.16, -0.5), (0.46, 0.56, 0.5), 5200)
