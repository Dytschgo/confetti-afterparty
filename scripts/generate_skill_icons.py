from __future__ import annotations

"""Render four 4x supersampled Art-Deco skill medallions."""
from pathlib import Path
import math
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/art/skills"
SCALE = 4
SIZE = 256 * SCALE
INK = (12, 19, 27, 255)
GOLD = (255, 241, 199, 255)
MID = (217, 159, 67, 255)
DEEP = (103, 69, 34, 255)

def pt(x, y): return round(x*SCALE), round(y*SCALE)
def w(v): return max(1, round(v*SCALE))
def line(im, points, color, width=2): ImageDraw.Draw(im).line([pt(*p) for p in points], fill=color, width=w(width), joint="curve")
def poly(im, points, fill, outline=INK, width=2): ImageDraw.Draw(im).polygon([pt(*p) for p in points], fill=fill, outline=outline, width=w(width))
def ellipse(im, box, fill, outline=None, width=1): ImageDraw.Draw(im).ellipse(tuple(round(v*SCALE) for v in box), fill=fill, outline=outline, width=w(width))
def arc(im,cx,cy,r,a,b,color,width=1):
    pts=[(cx+math.cos(math.radians(a+(b-a)*i/80))*r,cy+math.sin(math.radians(a+(b-a)*i/80))*r) for i in range(81)]
    line(im,pts,color,width)
def star(cx,cy,outer,inner,n=8,rotation=-90):
    return [(cx+math.cos(math.radians(rotation+i*180/n))*(outer if i%2==0 else inner),cy+math.sin(math.radians(rotation+i*180/n))*(outer if i%2==0 else inner)) for i in range(n*2)]
def glow(im, box, color, radius=12, alpha=130):
    layer=Image.new('RGBA',im.size,(0,0,0,0)); ellipse(layer,box,(*color[:3],alpha)); im.alpha_composite(layer.filter(ImageFilter.GaussianBlur(w(radius))))
def medal(accent):
    im=Image.new('RGBA',(SIZE,SIZE),(0,0,0,0)); glow(im,(37,37,219,219),accent,20,60)
    d=ImageDraw.Draw(im)
    octo=[(128+math.cos(math.radians(-90+i*45))*106,128+math.sin(math.radians(-90+i*45))*106) for i in range(8)]
    poly(im,octo,DEEP,INK,3)
    poly(im,[(128+math.cos(math.radians(-90+i*45))*99,128+math.sin(math.radians(-90+i*45))*99) for i in range(8)],GOLD,DEEP,2)
    poly(im,[(128+math.cos(math.radians(-90+i*45))*91,128+math.sin(math.radians(-90+i*45))*91) for i in range(8)],(14,38,53,255),(7,20,29,255),2)
    d=ImageDraw.Draw(im); d.ellipse((w(48),w(48),w(208),w(208)),outline=(79,132,143,190),width=w(1)); d.ellipse((w(53),w(53),w(203),w(203)),outline=(MID[0],MID[1],MID[2],220),width=w(1))
    for a in (-135,-45,45,135):
        x,y=128+math.cos(math.radians(a))*95,128+math.sin(math.radians(a))*95; ellipse(im,(x-3,y-3,x+3,y+3),INK,GOLD,1)
    line(im,[(91,32),(128,22),(165,32)],(255,255,238,230),1.4)
    # engraved rune ticks around inner perimeter
    for a in range(0,360,15):
        rad=math.radians(a-90); r1,r2=(76,83) if a%45==0 else (78,81)
        line(im,[(128+math.cos(rad)*r1,128+math.sin(rad)*r1),(128+math.cos(rad)*r2,128+math.sin(rad)*r2)],GOLD if a%45==0 else (114,192,197,220),1.1 if a%45==0 else .7)
    return im
def annihilator(im):
    cyan=(59,245,255); mag=(255,86,207); gold=(255,201,89)
    glow(im,(74,74,182,182),cyan,13,160); glow(im,(83,83,173,173),mag,10,115)
    for r,color,th in [(67,gold,2.2),(61,cyan,1.4),(55,mag,1.2)]: ellipse(im,(128-r,128-r,128+r,128+r),None,color,th)
    # Nested gold and cyan octagrams, sharply outlined for HUD scale.
    for rot,color in [(-90,gold),(-67.5,cyan)]:
        p=star(128,128,62,24,8,rot); line(im,p+[p[0]],INK,5); line(im,p+[p[0]],color,2.5)
    poly(im,star(128,128,43,15,8,-90),(255,244,218,255),INK,2.2)
    poly(im,star(128,128,27,8,8,-67.5),(255,255,243,255),(255,207,112,255),1.6)
    # incandescent core
    glow(im,(111,111,145,145),(255,246,208),8,255); ellipse(im,(116,116,140,140),(255,255,247,255),(255,214,116,255),1.5)
    for a in range(0,360,30):
        rad=math.radians(a); x,y=128+math.cos(rad)*73,128+math.sin(rad)*73
        ellipse(im,(x-1.7,y-1.7,x+1.7,y+1.7),cyan,None)
    for x,y,dx,dy in [(72,88,-4,-5),(181,94,4,-5),(83,179,-4,4),(176,171,5,4),(128,59,0,-6)]:
        line(im,[(x-dx,y-dy),(x,y),(x+dx,y+dy)],(161,255,255,255),1.5); ellipse(im,(x-1.4,y-1.4,x+1.4,y+1.4),GOLD)
def shock(im):
    teal=(53,237,216); glow(im,(83,83,173,173),teal,14,155)
    for r,c,th in [(67,GOLD,3.2),(58,teal,4.2),(46,GOLD,2.4),(37,teal,2.3)]:
        ellipse(im,(128-r,128-r,128+r,128+r),None,c,th)
    for a in range(0,360,30):
        rad=math.radians(a); p1=(128+math.cos(rad)*69,128+math.sin(rad)*69); p2=(128+math.cos(rad)*80,128+math.sin(rad)*80); line(im,[p1,p2],GOLD,1.5)
    glow(im,(105,105,151,151),GOLD,7,175); ellipse(im,(109,109,147,147),(224,245,234,255),INK,2.2); ellipse(im,(118,118,138,138),(255,219,142,255),GOLD,1.3)
    for a in (45,135,225,315):
        rad=math.radians(a); x,y=128+math.cos(rad)*27,128+math.sin(rad)*27; ellipse(im,(x-2,y-2,x+2,y+2),teal,GOLD,.7)
def overdrive(im):
    amber=(255,173,53); glow(im,(61,79,191,177),amber,13,170)
    for y in (105,151):
        p=[(49,y-14),(106,y-14),(94,y-32),(190,y),(106,y+32),(116,y+14),(49,y+14)]
        poly(im,p,(255,193,74,255),INK,3); line(im,[(60,y-9),(103,y-9),(169,y)],(255,249,205,255),2)
    # spinning turbine hub and radial vanes
    for a in range(0,360,45):
        rad=math.radians(a); p=[(128+math.cos(rad)*18,128+math.sin(rad)*18),(128+math.cos(rad-.19)*55,128+math.sin(rad-.19)*55),(128+math.cos(rad+.16)*48,128+math.sin(rad+.16)*48)]
        poly(im,p,(255,213,117,255),INK,1.7)
    ellipse(im,(111,111,145,145),(20,44,55,255),GOLD,2.2); ellipse(im,(119,119,137,137),(255,238,188,255),INK,1)
def magnet(im):
    cyan=(67,220,255); blue=(63,127,255); glow(im,(65,65,191,191),blue,14,155)
    # U-shaped horseshoe built as broad outlined luminous bands
    for r,col,th in [(59,GOLD,8),(50,blue,7),(40,cyan,3)]:
        arc(im,128,129,r,145,395,col,th)
    line(im,[(79,95),(79,137)],INK,17); line(im,[(79,95),(79,137)],blue,11); line(im,[(177,95),(177,137)],INK,17); line(im,[(177,95),(177,137)],blue,11)
    # Brass pole shoes
    poly(im,[(67,82),(91,82),(91,102),(67,102)],GOLD,INK,2); poly(im,[(165,82),(189,82),(189,102),(165,102)],GOLD,INK,2)
    line(im,[(73,88),(85,88)],(255,255,231,255),1.5); line(im,[(171,88),(183,88)],(255,255,231,255),1.5)
    for side in (-1,1):
        for r in (72,83): arc(im,128,123,r,222 if side<0 else 318,318 if side<0 else 402,cyan if r==72 else GOLD,1.8)
    for x,y in [(102,61),(154,60),(100,190),(156,190)]:
        ellipse(im,(x-2,y-2,x+2,y+2),(208,250,255,255),blue,1)

GENERATORS={'skill_annihilator':(annihilator,(255,83,216)),'skill_shock':(shock,(53,237,216)),'skill_overdrive':(overdrive,(255,173,53)),'skill_magnet':(magnet,(63,127,255))}
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    for name,(paint,color) in GENERATORS.items():
        im=medal(color); paint(im); im.resize((256,256),Image.Resampling.LANCZOS).save(OUT/f'{name}.png',optimize=True)
if __name__=='__main__': main()
