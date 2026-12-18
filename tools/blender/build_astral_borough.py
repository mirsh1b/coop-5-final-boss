#!/usr/bin/env blender
"""Original clockmakers' quarter. Blender Z-up, street facades face local -Y.
No external meshes, textures, fonts or character assets. Geometry and palette are
kept here so a release can reproduce every model, including its floor pivot.
"""
from pathlib import Path
from math import cos, sin, tau, pi
import argparse, sys
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from forge_props import PropForge
from build_bosses import allowed

COLORS = {'ink':'363e52','deep':'40485d','brick':'796f7c','plum':'836a7c','plaster':'a79b9b',
          'ash':'6a687b','cut':'9592a1','lime':'c3b4a1','tile':'405a63','verdigris':'5a8581',
          'copper':'987d70','brass':'b79661','rim':'dfbb73','oak':'705d60','leather':'845851',
          'page':'c5b39a','jade':'52978f','wick':'f4bd6f','glass':'88c2ba','wax':'de9b70'}
P = {name:(value,name in ('wick','glass')) for name,value in COLORS.items()}


def box(f,x,y,z,w,d,h,key,cap=None):
    p=[(x-w/2,y-d/2),(x+w/2,y-d/2),(x+w/2,y+d/2),(x-w/2,y+d/2)]
    f.prism(p,z,z+h,key,cap,bevel=.045)


def body(f,x,y,sections,n=8,keys=('deep','ash','brick'),ang=0):
    f.torso([(z,x+dx,y+dy,w,d) for z,w,d,dx,dy in sections],n,keys,'Stone',ang,cap='cut')


def facade_panel(f,x,y,z,w,h,lit='wick'):
    # A stone hood over a pointed lancet, with an inset sill and central lead.
    f.relief([(x-w*.55,z),(x-w*.55,z+h*.67),(x,z+h*1.07),(x+w*.55,z+h*.67),(x+w*.55,z)],y,.09,'deep','cut')
    f.relief([(x-w*.35,z+.11),(x-w*.35,z+h*.63),(x,z+h*.88),(x+w*.35,z+h*.63),(x+w*.35,z+.11)],y-.075,.045,lit,'brass')
    box(f,x,y-.12,z+h*.24,w*.72,.09,.07,'oak')


def pitched_roof(f,cx,cy,z,w,d,rise,slope):
    # The ridge is deliberately off centre; gables remain distinct at play distance.
    a=(cx-w/2,cy-d/2,z); b=(cx+w/2,cy-d/2,z); c=(cx+w/2,cy+d/2,z); e=(cx-w/2,cy+d/2,z)
    t=(cx+w*slope,cy-d/2,z+rise); u=(cx+w*slope,cy+d/2,z+rise)
    for pts,key in [([a,t,b],'plum'),([e,c,u],'brick'),([a,e,u,t],'verdigris'),([b,t,u,c],'tile'),([a,b,c,e],'deep')]:f.poly(pts,key,'Stone')
    f.curve([a,t,b],[.075,.095,.075],('copper','brass'),4)
    f.curve([t,u],.085,'copper',4)


def house(f,x,w,h,cy,coat,tilt,lit,sign=False):
    d=3.10;front=cy-d*.5
    box(f,x,cy,0,w+.12,d+.14,.37,('ink','cut'),'ash')
    box(f,x,cy,.33,w,d,h,coat,'plaster')
    box(f,x,cy,h*.49,w+.17,d+.19,.20,'cut','lime')
    box(f,x-.04,cy,h-.12,w+.31,d+.29,.25,'ink','copper')
    for off in [-.27,.27]:facade_panel(f,x+w*off,front-.05,h*.61,w*.26,h*.25,lit)
    # Wider shops have individual doorways, tiny lamps, and a hanging sign.
    facade_panel(f,x-w*.21,front-.055,.15,w*.31,h*.40,'ink')
    facade_panel(f,x+w*.22,front-.055,.78,w*.30,h*.23,lit)
    for u in (-1,1):box(f,x+u*(w*.493),front,h*.48,.12,.19,h*.40,'oak')
    pitched_roof(f,x,cy,h+.08,w+.56,d+.56,1.35+w*.32,tilt)
    box(f,x+.30*w,cy+.52,h+.82,.52,.56,1.56,('brick','ash'),'cut')
    box(f,x+.30*w,cy+.52,h+2.32,.68,.71,.22,'cut','lime')
    if sign:
        f.curve([(x-.39*w,front-.09,2.50),(x-.39*w,front-.72,2.65),(x-.39*w,front-.99,2.46)],[.08,.065,.045],'copper',4)
        f.gem((x-.39*w,front-.90,2.13),(.23,.18,.39),('brass','glass','jade'),6)


def book_row(f):
    # Bindery with a high sail gable and a lower, slightly recessed apothecary.
    house(f,-2.16,4.14,6.11,.03,('brick','plum'),-.08,'wick',True)
    house(f,1.63,3.38,4.83,.41,('ash','plaster'),.12,'glass')
    # French-window attic on the tall gable.
    f.wedgegem((-2.53,-1.82,6.81),(.35,.47),.055,'wick','brass','Stone')


def clocktower(f):
    # Clock, stepped belfry and open armillary ring, not an ordinary tower cone.
    for y,z,w,d,h,key in [(0,0,4.69,4.22,.44,'ash'),(0,.39,4.31,4.00,.38,'cut'),(0,.74,3.74,3.54,8.52,'brick'),
                           (0,5.08,4.06,3.82,.33,'cut'),(0,8.82,4.42,4.12,.49,'copper'),(0,9.26,3.59,3.25,2.31,'deep')]:
        box(f,0,y,z,w,d,h,key)
    for side in (-1,1):
        box(f,side*1.73,-1.54,.78,.28,.44,7.99,('cut','ash'))
        facade_panel(f,side*.85,-1.79,1.77,.72,2.52,'glass')
        facade_panel(f,side*.85,-1.68,9.44,.68,1.70,'wick')
    # A twelve-tick dial reads on the inward-facing tower (not a texture).
    cx,cz=0,7.20
    def disc(y,r,mat):
        pts=[(cx+r*sin(tau*i/16),cz+r*cos(tau*i/16)) for i in range(16)]
        f.relief(pts,y,.12,mat,'brass')
    disc(-1.83,1.50,'rim');disc(-1.97,1.28,'deep')
    for i in range(12):
        a=i*tau/12
        f.curve([(sin(a)*1.02,-2.09,cz+cos(a)*1.02),(sin(a)*1.17,-2.09,cz+cos(a)*1.17)],.060 if i%3==0 else .035,'rim',4)
    f.curve([(-.52,-2.14,cz+.38),(0,-2.14,cz),(.69,-2.14,cz+.68)],[.074,.095,.034],'lime',5)
    f.gem((0,-2.20,cz),(.15,.06,.15),('wick','brass','rim'))
    body(f,0,0,[(11.51,2.96,2.65,0,0),(11.77,3.08,2.73,0,0),(12.47,2.13,1.97,0,0),
                (13.58,1.19,1.08,-.08,.02),(14.81,.68,.62,.06,.05),(15.43,.30,.28,.03,0)],8,('tile','verdigris','deep'),pi/8)
    f.curve([(0,0,15.3),(0,0,17.90)],[.13,.052],('brass','copper'),6)
    for twist in (-.68,.74):
        pts=[(.99*cos(tau*i/20),sin(tau*i/20)*sin(twist)*.99,16.67+sin(tau*i/20)*cos(twist)*.99) for i in range(21)]
        f.curve(pts,.065,('copper','brass','rim'),5)
    f.gem((0,0,16.67),(.31,.31,.41),('glass','jade','brass'),6)


def relay(f):
    # A narrow cut-glass lantern above an intact, cover-height stone switch.
    body(f,0,0,[(0,.72,.68,0,0),(.20,.75,.70,0,0),(.32,.68,.60,0,0),(.41,.47,.44,0,0),
                (1.35,.49,.43,0,0),(1.54,.64,.59,0,0),(1.67,.67,.59,0,0)],8,('brick','cut','ash'),pi/8)
    body(f,0,0,[(1.55,.62,.59,0,0),(1.71,.69,.66,0,0),(1.79,.49,.47,0,0)],8,('brass','rim','copper'),pi/8)
    f.gem((0,0,2.13),(.47,.44,.49),('glass','jade','glass'),6,pi/6)
    for i in range(4):
        a=i*pi/2+pi/4;x=cos(a);y=sin(a)
        f.curve([(x*.54,y*.54,1.66),(x*.59,y*.59,2.17),(x*.30,y*.30,2.57)], [.065,.066,.049],('brass','copper'),4)
    body(f,0,0,[(2.54,.39,.39,0,0),(2.62,.45,.45,0,0),(2.88,.07,.07,0,0)],8,('tile','brass','copper'))
    f.wedgegem((0,-.45,.94),(.22,.31),.085,'wick','brass','Stone')


def book_counter(f):
    # A cloth-wrapped cart flanked by low wheels; keep the passage sight line open.
    box(f,0,0,0,1.18,.88,.18,'ink')
    box(f,0,.03,.17,1.30,1.00,.64,('oak','leather'),'cut')
    box(f,0,0,.76,1.46,1.11,.13,('brass','oak'),'page')
    for x,y,z,w,d,h,col in [(-.36,-.09,.89,.54,.67,.17,'leather'),(-.34,-.03,1.06,.47,.61,.12,'jade'),
                               (.24,.09,.89,.51,.51,.13,'plum'),(.34,.04,1.02,.52,.51,.15,'deep')]:
        box(f,x,y,z,w,d,h,col);box(f,x,y-.007,z+.029,w-.035,d+.011,max(.038,h-.08),'page');
    for dx in (-.47,.47):
        f.curve([(dx,-.50,.27),(dx,-.53,.70),(dx,-.55,.84)],.054,'brass',4)
    f.gem((.049,-.53,.53),(.17,.032,.14),('copper','brass','jade'),5)


def fragments(f):
    for i in range(5):
        a=tau*i/5; x=.32*cos(a);y=.30*sin(a)
        body(f,x,y,[(0,.14,.12,0,0),(.11,.21,.17,0,0),(.23+(i%2)*.05,.08,.07,.02,.04)],5,('ash','brick','cut'),a)
    for i in range(3):
        x,y=(-.28+.28*i,.10+.13*(i%2));f.gem((x,y,.17),(.11,.12,.16),('jade','glass','brass'),5,i*.28)


def carriage(f):
    # Suspended tram: clean arch-top windows, swept runners and a roof hanger.
    body(f,0,0,[(0,.45,.57,0,0),(.19,.82,.97,0,0),(.51,.89,1.16,0,0),(.69,.85,1.22,0,0)],8,('ink','copper','brass'),pi/8)
    box(f,0,0,.52,1.42,1.98,.86,'tile')
    for x in (-.70,.70):
        for y in (-.49,.31):box(f,x,y,.74,.075,.53,.42,('wick','wax'))
    for y in (-.99,.99):box(f,0,y,.76,.84,.075,.48,('wick','wax'))
    body(f,0,0,[(1.31,1.03,1.35,0,0),(1.44,1.04,1.34,0,0),(1.70,.64,.97,0,0),(1.81,.50,.65,0,0)],8,('verdigris','tile','copper'),pi/8)
    for y in [-.58,.58]:
        f.curve([(0,y,1.75),(0,y,2.04),(0,0,2.33)],[.069,.079,.075],'brass',5)
    f.gem((0,0,2.35),(.11,.15,.13),('rim','brass','wax'),5)


ASSETS={'bindery_row':book_row,'clocktower':clocktower,'ward_lamp':relay,'book_counter':book_counter,'ink_rubble':fragments,'sky_tram':carriage}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--output',type=Path,default=HERE.parent.parent/'assets/models/arena/astral_borough')
    opt=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    opt.output.mkdir(parents=True,exist_ok=True)
    for key,build in ASSETS.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        f=PropForge(P);build(f);o=f.asset_mesh(key,('painted masonry','window light'),'e4b979')
        o['role']='Original clockmakers-quarter scenery; collision supplied by the arena.'
        op=bpy.ops.export_scene.gltf
        assert 'FINISHED' in op(**allowed(op,dict(filepath=str(opt.output/(key+'.glb')),export_format='GLB',export_yup=True,export_animations=False,export_skins=False,export_materials='EXPORT',export_vertex_color='ACTIVE',export_normals=True,export_attributes=False,export_texcoords=False,export_extras=True,export_cameras=False,export_lights=False)))
        o.data.calc_loop_triangles();print(f'BOROUGH {key}: {len(o.data.loop_triangles)} triangles',flush=True)

if __name__=='__main__':main()
