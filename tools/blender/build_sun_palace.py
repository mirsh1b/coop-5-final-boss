#!/usr/bin/env blender
"""Original hand-faceted architecture and destructible silhouettes for the Court of Noon.

Blender uses Z up. Model fronts face -Y (+Z after Godot import). Each exported object
is one static vertex-colored mesh, with no textures, physics, lights or animation.
"""
from pathlib import Path
from math import cos, sin, pi
import argparse
import sys
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from forge_props import PropForge
from build_bosses import allowed

COLORS = {key: (value, False) for key, value in {
    'sand': 'c69568', 'chalk': 'edd2a1', 'ivory': 'f8e6bf', 'rose': 'b48369',
    'cut': '997157', 'shade': '694f52', 'plum': '4e4156', 'gold': 'e2af55',
    'brass': 'be8746', 'lemon': 'f5cf77', 'lapis': '284762', 'blue': '35718a',
    'tile': '4b9b9b', 'celadon': '82b9a1', 'trunk': '8b6751', 'rib': '608367',
    'leaf': '44775e', 'leaf_light': '77976b', 'earth': 'b77f63', 'terra': 'cf9772',
}.items()}


def box(f, x, y, z, w, d, h, color, side=None):
    left, right, near, far = x-w/2, x+w/2, y-d/2, y+d/2
    a, b, c, e = (left,near,z),(right,near,z),(right,far,z),(left,far,z)
    t, u, v, s = [(px,py,z+h) for px,py,_ in (a,b,c,e)]
    for i, face in enumerate(((a,e,c,b),(t,u,v,s),(a,b,u,t),(b,c,v,u),(c,e,s,v),(e,a,t,s))):
        f.poly(face, side if i in (0,3) and side else color, 'Stone')


def wedge(f, points, front, depth, face, edge='cut'):
    near = [(x,front,z) for x,z in points]
    back = [(x,front+depth,z) for x,z in points]
    f.poly(near, face, 'Stone'); f.poly(back[::-1], edge, 'Stone')
    for i in range(len(points)):
        j = (i+1) % len(points)
        f.poly((near[i],back[i],back[j],near[j]), edge, 'Stone')


def profile(f,x,y,layers,n,colors,turn=0):
    rings=[]
    for z,rx,ry in layers:
        rings.append([((x+cos(2*pi*i/n+turn)*rx,y+sin(2*pi*i/n+turn)*ry,z),'Stone') for i in range(n)])
    f.rings(rings,colors,cap='cut')


def arch(f, cx, front, spring, width, rise, band, depth, tile=False):
    """Split pointed arch: actual air under the visible keystone, not painted shadow."""
    xs=[-1,-.98,-.89,-.71,-.46,-.22,0,.22,.46,.71,.89,.98,1]
    zs=[0,.24,.46,.65,.80,.91,1,.91,.80,.65,.46,.24,0]
    for i in range(len(xs)-1):
        inner=[(cx+width*xs[k],spring+rise*zs[k]) for k in (i,i+1)]
        outer=[(cx+(width+band)*xs[k],spring+(rise+band)*zs[k]) for k in (i+1,i)]
        paint=('lapis','blue','tile','blue')[i%4] if tile else ('chalk','sand','chalk','ivory')[i%4]
        wedge(f,inner+outer,front,depth,paint,'blue' if tile else 'cut')


def medallion(f, x, front, z, r):
    # Eight-point solar dial; the same motif reappears in the inlaid central courtyard.
    for i in range(16):
        a=i*pi/8; b=(i+1)*pi/8
        ra=r*(.60 if i%2 else 1); rb=r*(1 if i%2 else .60)
        f.poly(((x,front,z),(x+cos(a)*ra,front,z+sin(a)*ra),(x+cos(b)*rb,front,z+sin(b)*rb)),
               'gold' if i%2 else 'lemon','Stone')


def dome(f, x, y, base, r, h, small=False):
    profile(f,x,y,[(base-.20,r*.96,r*.96),(base,r,r),(base+.11,r*.99,r*.99)],12,('gold','brass'))
    shape=[(0,.94),(.16,1),(.34,.95),(.55,.78),(.76,.49),(.92,.20),(1,.054)]
    profile(f,x,y,[(base+h*dy,r*w,r*w) for dy,w in shape],12 if small else 16,('lapis','blue','blue','tile','blue'))
    if not small:
        for i in range(4):
            a=pi*.25+i*pi/2
            points=[(x+cos(a)*(r*w+.015),y+sin(a)*(r*w+.015),base+h*dy+.008) for dy,w in shape[1:-1]]
            f.curve(points,.034,'brass',4)
    profile(f,x,y,[(base+h-.05,.12,.12),(base+h+.13,.16,.16),(base+h+.38,.042,.042),
                   (base+h+.55,.006,.006)],7,('brass','gold','lemon'))


def audience_hall(f):
    # The portal and drum sit at different depths: the camera sees the inner vault
    # instead of a solid facade. No distant mesh enters the traversable ring.
    box(f,0,1.3,0,15.2,5.6,.33,'sand','cut')
    box(f,0,1.5,.32,14.4,5.0,.38,'chalk')
    for side in (-1,1):
        x=side*5.45
        box(f,x,1.3,.68,3.8,4.7,5.35,'sand','rose')
        box(f,x,1.3,5.94,4.0,4.87,.35,'gold','brass')
        box(f,x,1.3,6.27,3.64,4.5,.28,'chalk')
        # Vertical ceramic panels and angled finial ornaments read from the ring.
        for dx in (-.90,0,.90):
            box(f,x+dx,-1.09,1.1,.60,.09,3.74,'blue','lapis')
            for i in range(4):
                z=1.42+i*.82
                wedge(f,[(x+dx-.23,z),(x+dx,z+.27),(x+dx+.23,z),(x+dx,z-.27)],-1.153,.014,
                      'tile' if i%2 else 'gold','blue')
        profile(f,x,1.4,[(6.51,1.55,1.51),(6.93,1.55,1.51),(7.04,1.63,1.58)],8,('chalk','ivory','sand'))
        dome(f,x,1.4,7.04,1.58,1.96,True)
    for side in (-1,1):
        x=side*3.09
        box(f,x,-.36,.63,.94,2.4,3.36,'chalk','sand')
        box(f,x,-.43,3.73,1.10,2.61,.3,'gold','brass')
    arch(f,0,-1.55,4.0,2.64,3.08,.91,2.47)
    arch(f,0,-1.608,3.99,2.67,3.08,.25,.06,True)
    box(f,0,3.45,.68,7.55,.70,7.92,'shade','plum')
    arch(f,0,2.96,3.0,1.82,2.5,.53,.42,True)
    box(f,0,1.50,7.78,8.48,5.10,.42,'chalk','cut')
    box(f,0,1.5,8.18,7.95,4.74,.35,'gold','brass')
    profile(f,0,1.5,[(8.42,3.19,2.48),(9.15,3.19,2.48),(9.31,3.38,2.68)],12,('chalk','sand','ivory'))
    dome(f,0,1.5,9.30,3.12,3.52)
    medallion(f,0,-1.632,7.51,.45)


def arcade(f):
    box(f,0,.6,0,13.2,2.5,.32,'cut')
    box(f,0,.6,.30,13.1,2.55,.23,'chalk')
    for x in (-6.0,-2.0,2.0,6.0):
        profile(f,x,0,[(.52,.46,.46),(.8,.46,.46),(.91,.34,.34),(2.63,.32,.32),
                         (2.79,.44,.44),(3.00,.47,.47)],8,('sand','chalk','rose'))
    for x in (-4,0,4):
        arch(f,x,-.45,2.94,1.63,1.43,.37,.9)
        box(f,x,1.62,.50,3.43,.27,2.38,'shade','plum')
        for dx in (-.93,0,.93):
            box(f,x+dx,1.45,.66,.42,.12,1.64,'blue')
    box(f,0,.60,4.58,13.25,2.67,.33,'sand','cut')
    box(f,0,.62,4.86,13.34,2.78,.14,'gold','brass')
    box(f,0,.67,4.97,13.01,2.48,.29,'chalk')
    for i in range(9):
        x=(i-4)*1.46
        wedge(f,[(x-.22,5.19),(x-.22,5.38),(x,5.56),(x+.22,5.38),(x+.22,5.19)],-.57,.63,'sand','cut')


def windcatcher(f):
    box(f,0,0,0,3.26,3.26,.36,'cut')
    box(f,0,0,.33,2.88,2.88,1.13,'rose','cut')
    box(f,0,0,1.39,2.64,2.64,5.62,'sand','rose')
    for z in (1.42,4.87,6.88):
        box(f,0,0,z,2.84,2.84,.18,'chalk','cut')
    for side in (-1,1):
        box(f,side*.73,-1.332,2.22,.47,.08,2.14,'tile','blue')
        box(f,side*1.04,-1.33,5.12,.12,.1,1.47,'gold')
    box(f,0,0,7.00,3.02,3.02,.37,'brass')
    for x in (-1.09,1.09):
        for y in (-1.09,1.09):
            box(f,x,y,7.32,.42,.42,2.05,'chalk')
    for z in (7.53,7.96,8.38,8.80):
        box(f,0,0,z,1.82,1.83,.13,'blue','lapis')
    box(f,0,0,9.28,3.11,3.11,.26,'gold','brass')
    profile(f,0,0,[(9.53,1.62,1.62),(9.86,1.37,1.37),(10.7,.32,.32),(10.97,.13,.13)],4,('lapis','blue','tile'),pi/4)
    profile(f,0,0,[(10.92,.14,.14),(11.09,.17,.17),(11.43,.008,.008)],6,'gold')


def obelisk(f):
    profile(f,0,0,[(0,.79,.79),(.20,.79,.79),(.3,.67,.67),(.46,.61,.61),(2.02,.48,.48),
                       (2.18,.53,.53),(2.30,.58,.58),(2.42,.51,.51),(2.97,.037,.037)],8,('sand','chalk','rose','chalk'),pi/8)
    profile(f,0,0,[(.36,.65,.65),(.44,.62,.62)],8,('lapis','blue'),pi/8)
    profile(f,0,0,[(2.13,.53,.53),(2.24,.57,.57)],8,('gold','brass'),pi/8)
    for side in (-1,1):
        for i in range(3):
            z=.77+i*.38
            y=side*(.56-.036*i)
            wedge(f,[(-.13,z),(0,z+.18),(.13,z),(0,z-.18)],y,.025*side,'blue' if i!=1 else 'gold','sand')


def screen(f):
    box(f,0,0,.0,2.52,.80,.20,'cut')
    box(f,0,0,.19,2.39,.66,.19,'sand')
    for x in (-1.02,1.02):
        box(f,x,0,.37,.35,.65,1.29,'chalk','sand')
        box(f,x,0,1.57,.45,.69,.19,'gold','brass')
    box(f,0,0,.34,1.79,.35,1.20,'blue','lapis')
    for side in (-1,1):
        for i in range(5):
            x=(i-2)*.325
            for j in range(2):
                z=.67+j*.51
                wedge(f,[(x-.145,z),(x,z+.21),(x+.145,z),(x,z-.21)],side*.188,.018*side,
                      'celadon' if (i+j)%2==0 else 'tile','lapis')
    box(f,0,0,1.55,2.02,.5,.13,'brass')


def jar(f):
    profile(f,0,0,[(0,.34,.34),(.11,.38,.38),(.23,.48,.48),(.60,.65,.65),
                       (.89,.59,.59),(1.06,.39,.39),(1.15,.32,.32),(1.22,.41,.41),
                       (1.29,.40,.40),(1.30,.28,.28)],12,('terra','earth','terra','sand'))
    profile(f,0,0,[(.57,.662,.662),(.68,.654,.654)],12,('blue','lapis'))
    profile(f,0,0,[(.72,.64,.64),(.765,.63,.63)],12,'gold')
    profile(f,0,0,[(1.295,.28,.28),(1.31,.27,.27)],12,'shade')
    for side in (-1,1):
        f.curve([(side*.41,0,1.04),(side*.66,0,1.03),(side*.76,0,.85),(side*.62,0,.70)],.077,'brass',5)


def pottery_shards(f):
    for i in range(7):
        a=2*pi*i/7+.13; r=.37+.10*(i%3); x,y=cos(a)*r,sin(a)*r
        f.gem((x,y,.11+(.045 if i%2 else 0)),(.18,.10,.15),('cut','rose','sand','chalk'),4,a)
    f.disc(0,0,0,.116,.43,.34,('blue','tile','cut'),7,rot=.47)


def palm(f):
    profile(f,0,0,[(0,.39,.35),(.46,.36,.33),(1.3,.28,.27),(2.7,.23,.22),(4.1,.25,.21)],8,('trunk','cut','brass'))
    for r in range(8):
        a=r*2*pi/8+.15
        end=1.61+(r%3)*.18
        for i in range(5):
            t=i/5; u=(i+1)/5
            def point(v,side):
                reach=end*v; spread=sin(pi*v)*.36
                return(cos(a)*reach-sin(a)*spread*side, sin(a)*reach+cos(a)*spread*side,
                       4.07+sin(pi*v)*.59-v*v*.63+(.075 if not side else 0))
            for side in [-1,1]:
                f.poly((point(t,0),point(u,0),point(u,side),point(t,side)),
                       'leaf_light' if (r+i+side)%3==0 else ('rib' if side==1 else 'leaf'),'Stone')


ASSETS={"audience_hall":audience_hall,"shade_arcade":arcade,"windcatcher":windcatcher,
        "sun_obelisk":obelisk,"tile_screen":screen,"cistern_jar":jar,"pottery_shards":pottery_shards,"date_palm":palm}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--output',type=Path,default=HERE.parent.parent/'assets/models/arena/sun_palace')
    p.add_argument('--only',choices=list(ASSETS)); p.add_argument('--source',type=Path)
    opts=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    opts.output.mkdir(parents=True,exist_ok=True)
    for key,build in ASSETS.items():
        if opts.only and key!=opts.only: continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        f=PropForge(COLORS); build(f)
        model=f.asset_mesh(key,('ochre masonry and glazed faience','brass'),emission='dfbc82')
        model['role']='Original Court of Noon environment art; game supplies collisions separately'
        bpy.context.scene.unit_settings.system='METRIC'
        out=opts.output/(key+'.glb')
        op=bpy.ops.export_scene.gltf
        assert 'FINISHED' in op(**allowed(op,dict(filepath=str(out),export_format='GLB',export_yup=True,
            export_animations=False,export_skins=False,export_materials='EXPORT',export_vertex_color='ACTIVE',
            export_normals=True,export_attributes=False,export_texcoords=False,export_extras=True,
            export_cameras=False,export_lights=False)))
        model.data.calc_loop_triangles()
        print(f'PALACE {key}: {len(model.data.loop_triangles)} triangles, {out.stat().st_size} bytes',flush=True)
        if opts.source:
            opts.source.mkdir(parents=True,exist_ok=True)
            bpy.ops.wm.save_as_mainfile(filepath=str(opts.source/(key+'.blend')),compress=True)

if __name__=='__main__':main()
