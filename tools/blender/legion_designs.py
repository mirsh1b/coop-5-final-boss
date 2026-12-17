"""Original fantasy citadel costumes. Proportions and art are independent of AI."""
from __future__ import annotations

from math import cos, sin, pi

from mathutils import Vector

from forge_geometry import mat, mix, weight
from forge_rig import Humanoid

# Exact model size, locomotion and cue timings copied from the gameplay catalogue.
PROFILES = {
    'swordsman': (1.78, 4.40, .64),
    'shieldbearer': (1.90, 3.46, .78),
    'archer': (1.72, 4.00, .91),
    'captain': (2.46, 4.19, 1.10),
    'king': (3.68, 4.15, 1.42),
}

SCHEMES = {
    # Dark fabric, cloth facets, metal, crest, shadow on crest, trim, ornament.
    'swordsman': ('322937', '655368', 'aaa6ad', 'b04039', '652c35', 'ceac76', 'f2ab69'),
    'shieldbearer': ('1c2b40', '344a60', '90abc4', '365986', '273d69', 'c1c2ae', '70cfff'),
    'archer': ('23342a', '436d4e', '816947', '577c46', '345146', 'd4b276', 'bade72'),
    'captain': ('37212b', '77404b', 'a78d8d', 'b84049', '572d40', 'd6a559', 'ffcf7a'),
    'king': ('352b40', '62586b', 'd4d8d2', '793261', '4b274b', 'ddae50', 'ffcf7a'),
}


class Legionnaire(Humanoid):
    """A light-weight 23-joint deform rig with separately posed hands and toes."""
    def __init__(self, key: str):
        self.key, self.b, self.rig = key, {}, None
        self.size = PROFILES[key][0] / 1.78
        self.wide = 1.18 if key == 'shieldbearer' else .89 if key == 'archer' else (
            1.10 if key in ('captain', 'king') else 1.)
        self.add('Root', self.v((0, 0, 0)), self.v((0, 0, .18)))
        self.add('Pelvis', self.v((0, 0, .82)), self.v((0, 0, 1.02)), 'Root')
        self.add('Chest', self.v((0, 0, 1.02)), self.v((0, 0, 1.43)), 'Pelvis')
        self.add('Neck', self.v((0, 0, 1.43)), self.v((0, -.01, 1.55)), 'Chest')
        self.add('Head', self.v((0, -.015, 1.52)), self.v((0, -.04, 1.76)), 'Neck')
        for side, sign in [('L', 1), ('R', -1)]:
            def j(stem): return stem + '.' + side
            def v(x, y, z): return self.v((sign * x, y, z))
            self.add(j('UpperArm'), v(.296, .005, 1.36), v(.555, -.014, 1.286), 'Chest')
            self.add(j('Forearm'), v(.555, -.014, 1.286), v(.789, -.054, 1.228), j('UpperArm'))
            self.add(j('Hand'), v(.789, -.054, 1.228), v(.884, -.066, 1.204), j('Forearm'))
            self.add(j('Thigh'), v(.156, .016, .82), v(.171, -.044, .484), 'Pelvis')
            self.add(j('Shin'), v(.171, -.044, .484), v(.190, .026, .119), j('Thigh'))
            self.add(j('Foot'), v(.190, .026, .119), v(.190, -.187, .072), j('Shin'))
            self.add(j('Toe'), v(.190, -.187, .072), v(.190, -.226, .064), j('Foot'))
            self.add(j('Flap'), v(.171, -.105, .884), v(.188, -.175, .556), 'Pelvis')
            self.add(j('Cape'), v(.20, .178, 1.38), v(.253, .275, .78), 'Chest')

    def v(self, xyz):
        x, y, z = xyz
        return Vector((x * self.wide * self.size, y * self.size, z * self.size))

    def m(self, scalar):
        return scalar * self.size


def palette(key):
    cloth, cloth2, metal, crest, crest2, trim, gold = SCHEMES[key]
    return [mat('cloth', cloth, .06, .92), mat('cloth_high', cloth2, .02, .83),
            mat('dark_metal', '3c4457', .49, .48), mat('metal', metal, .51, .43),
            mat('edge', 'd9dfe1', .53, .44), mat('crest', crest, .12, .70),
            mat('crest_dark', crest2, .14, .76), mat('trim', trim, .47, .47),
            mat('glyph', gold, .22, .44, .44), mat('void', '1c2030', .10, .68),
            mat('face', 'c59f78', .0, .75), mat('wood', '57443b', .12, .71)]


def curve(f, h, points, radii, material, bone, n=6):
    if not isinstance(radii,(list,tuple)):
        radii=[radii for _ in points]
    f.streak([h.v(p) for p in points], [h.m(r) for r in radii], material, bone, n)


def shell(f, h, rows, n, tones, bone, angle=pi/8):
    rr=[(z*h.size, x*h.size*h.wide, y*h.size, rx*h.size*h.wide, ry*h.size, *j)
        for z,x,y,rx,ry,*j in rows]
    f.torso(rr,n,tones,bone,angle,tri=False)


def plate(f, h, outline, y, depth, tones, bone, trim=None, outward=-1):
    shape=[]
    for x,z,*shift in outline:
        shape.append((x*h.size*h.wide,z*h.size,*(d*h.size for d in shift)))
    f.plate(shape,y*h.size,depth*h.size,tones,bone,.125,.022*h.size,trim,outward)


def jewel(f, h, x, y, z, sx, sz, bone, material='glyph'):
    plate(f,h,[(x-sx,z),(x,z+sz),(x+sx,z),(x,z-sz)],y,.022,material,bone,'trim')


def upper(f, h, key):
    shield = key == 'shieldbearer'
    archer = key == 'archer'
    royal = key in ('captain','king')
    shell(f,h,[(.728,0,.014,.225,.130),(.819,0,.014,.254,.150),(.920,0,.014,.217,.146)],
          7,('cloth_high','cloth','cloth','crest_dark'),'Pelvis')
    shell(f,h,[(.861,0,.014,.221,.153),(.939,0,.013,.234,.183),(.990,0,.010,.223,.177)],
          8,('trim','dark_metal','cloth','crest_dark'),'Pelvis')
    jewel(f,h,0,-.177,.917,.067,.055,'Pelvis')
    shell(f,h,[(.947,0,0,.223,.146), (1.011,0,.012,.244,.191),(1.167,0,.022,.295,.200),
               (1.330,0,.023,.336,.184),(1.422,0,.023,.224,.135)],
          8,('cloth','cloth_high','crest_dark') if archer else ('dark_metal','metal','cloth_high','metal'),'Chest')
    plate(f,h,[(-.285,1.298),(-.22,1.388),(0,1.324),(.22,1.388),(.285,1.298),(.193,1.124),(0,1.063),(-.193,1.124)],
          -.139,.054,('crest','crest_dark','crest','metal'),'Chest','trim')
    plate(f,h,[(-.285,1.228),(0,1.266),(.285,1.228),(.221,1.101),(0,1.026),(-.221,1.101)],
          .177,.032,('crest','crest_dark','crest_dark'),'Chest','dark_metal',outward=1)
    jewel(f,h,0,-.221,1.237,.073,.069,'Chest')
    # Crew sigil is embossed in front and in the player's approach/readback angle.
    for s in (-1,1):
        land=s*.09
        curve(f,h,[(0,.219,1.212),(land,.223,1.275),(land+s*.054,.212,1.313)],[.015,.014,.006],
              'trim','Chest',5)
        curve(f,h,[(0,-.227,1.194),(land,-.227,1.248),(land+s*.038,-.202,1.268)],
              [.014,.010,.004],'trim','Chest',5)
    for side,sgn in [('L',1),('R',-1)]:
        label=lambda j:j+'.'+side
        b=h.head(label('UpperArm'));e=h.head(label('Forearm'));w=h.head(label('Hand'))
        F=h.tail(label('Hand'))
        f.limb(b,e,h.m(.091),h.m(.080),'cloth_high',label('UpperArm'),6,.94)
        f.limb(e,w,h.m(.087),h.m(.070),('cloth','metal','dark_metal'),label('Forearm'),6,.84)
        f.orb(mix(w,F,.45),tuple(h.m(u) for u in (.067,.055,.066)),6,
              ('dark_metal','metal','trim'),label('Hand'),pi/8,segments=3)
        f.tube([(mix(e,w,.32),h.m(.099),h.m(.093)),(mix(e,w,.83),h.m(.086),h.m(.079))],6,
               ('trim','dark_metal','metal') if archer else ('metal','trim','metal'),label('Forearm'))
        max_x=.425 if shield or royal else .371 if not archer else .338
        z=1.455 if sgn==1 or not royal else 1.49
        plate(f,h,[(sgn*.245,z-.11),(sgn*.251,z),(sgn*(max_x-.045),z+.025),
                   (sgn*max_x,z-.055),(sgn*(max_x-.011),z-.15),(sgn*.283,z-.18)],
              -.082,.115,('crest_dark','metal','crest','metal'),label('UpperArm'),'trim')
        flap=[(sgn*.131,.912),(sgn*.249,.88),(sgn*.286,.699),
              (sgn*.235,.593 if not archer else .67),(sgn*.106,.665),(sgn*.104,.817)]
        plate(f,h,flap,-.131,.037,('crest','crest_dark','cloth_high'),label('Flap'),'dark_metal')
        f.orb(h.v((sgn*.17,-.006,1.447)),tuple(h.m(x) for x in (.097,.10,.048)),
              6,('trim','crest_dark','metal'),'Neck',segments=2)
    if royal or archer or key=='swordsman':
        # Cape upper edges are rigid; the lower hem uses split independent joints.
        long = .344 if key=='king' else .49 if key=='captain' else .661 if archer else .728
        top=.273 if royal else .204
        for side,sgn in [('L',1),('R',-1)]:
            j='Cape.'+side
            aa=h.v((0,.190,1.351));bb=h.v((sgn*top,.146,1.374))
            cc=h.v((sgn*(top+.075),.265,long+.068));dd=h.v((sgn*.038,.301,long))
            ee=mix(aa,dd,.52);ff=mix(bb,cc,.49);mm=mix(ee,ff,.5);mm.y+=h.m(.036)
            j0=weight('Chest',j,.45)
            f.poly([aa,bb,ff,mm],'crest',['Chest','Chest',j0,j0])
            f.poly([aa,mm,ee],'crest_dark',['Chest',j0,j0])
            f.poly([ee,mm,ff,cc,dd],'crest' if sgn==1 else 'crest_dark',[j0,j0,j0,j,j])
            f.streak([bb,ff,cc],[h.m(.014),h.m(.014),h.m(.008)],'trim' if royal else 'cloth_high',j,n=5)
            f.streak([cc,dd],h.m(.012),'trim' if royal else 'crest',j,n=5)


def boots(f,h):
    for side,sgn in [('L',1),('R',-1)]:
        label=lambda j:j+'.'+side
        A=h.head(label('Thigh'));B=h.head(label('Shin'));C=h.head(label('Foot'))
        f.limb(A,B,h.m(.102),h.m(.079),('cloth','cloth_high'),label('Thigh'),7,.89)
        f.limb(B,C,h.m(.084),h.m(.063),('dark_metal','metal','dark_metal'),label('Shin'),7,.84)
        f.orb(B+Vector((0,-h.m(.064),0)),tuple(h.m(v) for v in (.093,.065,.10)),7,
              ('metal','dark_metal','trim'),label('Shin'),segments=3)
        x=sgn*.19
        shell(f,h,[(.004,x,-.065,.09,.155),(.054,x,-.073,.092,.167),(.097,x,-.055,.086,.151),
                   (.145,x,-.022,.071,.087),(.182,x,.015,.068,.062)],
              7,('dark_metal','metal','dark_metal','edge'),label('Foot'))


def head(f,h,key):
    archer=key=='archer';royal=key in ('captain','king')
    if archer:
        shell(f,h,[(1.43,0,.012,.106,.116),(1.57,0,-.007,.153,.139),(1.704,0,.032,.121,.139),
                   (1.789,0,.101,.045,.077),(1.783,0,.158,.020,.023)],
              8,('crest','crest_dark','cloth_high'),'Head')
        plate(f,h,[(-.116,1.629),(0,1.708),(.116,1.629),(.109,1.516),(.0,1.486),(-.109,1.516)],
              -.111,.040,('void','wood','void'),'Head','cloth_high')
        plate(f,h,[(-.091,1.606),(.091,1.606),(.070,1.571),(-.070,1.571)],-.156,.012,'face','Head')
        for s in (-1,1):
            plate(f,h,[(s*.025,1.598),(s*.080,1.597),(s*.077,1.581),(s*.025,1.581)],-.168,.009,'void','Head')
        for s in (-1,1):
            curve(f,h,[(s*.100,-.120,1.527),(s*.137,-.102,1.615),(s*.056,-.117,1.683),
                       (0,-.133,1.711)],[.013,.014,.015,.011],'trim','Head')
        return
    shell(f,h,[(1.445,0,-.013,.116,.130),(1.526,0,-.013,.149,.150),
               (1.678,0,.004,.164,.147),(1.747,0,.013,.111,.111),(1.776,0,.010,.050,.061)],
          8,('dark_metal','metal','metal','edge'),'Head')
    plate(f,h,[(-.141,1.669),(0,1.707),(.141,1.669),(.121,1.540),(0,1.489),(-.121,1.540)],
          -.117,.049,('dark_metal','metal','dark_metal'),'Head','trim')
    plate(f,h,[(-.132,1.628),(0,1.604),(.132,1.628),(.120,1.591),(0,1.567),(-.120,1.591)],
          -.165,.017,'void','Head')
    for s in (-1,1):
        plate(f,h,[(s*.03,1.605),(s*.110,1.622),(s*.106,1.603),(s*.032,1.585)],
              -.184,.010,'glyph','Head')
        if royal:
            curve(f,h,[(s*.138,.017,1.676),(s*.175,.037,1.785),(s*.217,.094,1.873)],
                  [.035,.039,.009],'trim','Head')
    if key == 'shieldbearer':
        plate(f,h,[(-.135,1.712),(-.109,1.792),(0,1.815),(.109,1.792),(.135,1.712)],
              -.055,.085,('crest','metal','crest_dark'),'Head','edge')
        jewel(f,h,0,-.152,1.722,.039,.044,'Head')
    elif key=='king':
        shell(f,h,[(1.713,0,0,.158,.158),(1.758,0,0,.177,.175),(1.796,0,0,.172,.170)],
              9,('trim','glyph','trim'),'Head')
        for i in range(7):
            angle=i*2*pi/7-pi/2
            dx,dy=cos(angle),sin(angle)
            curve(f,h,[(dx*.164,dy*.164,1.742),(dx*.198,dy*.198,1.826),
                       (dx*.208,dy*.208,1.930+(i==0)*.023)],[.036,.035,.006],'trim','Head',5)
        jewel(f,h,0,-.173,1.812,.043,.052,'Head')
    else:
        long=1.914 if key=='captain' else 1.847
        curve(f,h,[(0,.03,1.733),(0,.023,long),(.0,.122,long),(.0,.241,long-.093),(.0,.281,long-.182)],
              [.044,.064,.070,.048,.013],('crest','crest_dark','crest'),'Head',6)


def equipment(f,h,key):
    if key=='archer':
        b='Hand.L';base=h.head(b)/h.size;base.x/=h.wide;x,y,z=base
        # An intentionally fanciful leaf-shaped crescent with a luminous bowstring.
        a=[(x,y-.15,z-.448),(x,y-.197,z-.294),(x,y-.225,z-.157),
           (x,y-.246,z),(x,y-.226,z+.172),(x,y-.189,z+.341),(x,y-.130,z+.463)]
        curve(f,h,a,[.010,.031,.038,.039,.038,.031,.009],('wood','trim','crest','trim'),b,7)
        curve(f,h,[a[0],(x,y-.078,z),a[-1]],[.007,.006,.007],'glyph',b,5)
        for dz in (-.302,.331):
            jewel(f,h,x,y-.211,z+dz,.028,.051,b)
        rb='Chest'
        curve(f,h,[(.205,.215,.985),(.309,.227,1.185),(.374,.238,1.350)],
              [.048,.066,.069],('wood','trim','crest_dark'),rb)
        for i in range(3):
            q=.311+i*.042
            curve(f,h,[(q,.229,1.283),(q+.112,.285,1.546)],[.009,.008],'wood',rb,4)
            plate(f,h,[(q+.081,1.491),(q+.122,1.553),(q+.146,1.530),(q+.116,1.473)],
                  .279+i*.009,.013,('crest','trim'),'Chest')
        return
    b='Hand.R';base=h.head(b)/h.size;base.x/=h.wide;x,y,z=base
    if key=='king':
        curve(f,h,[(x,y-.120,z-.698),(x,y-.118,z-.401),(x,y-.119,z+.233),
                   (x,y-.136,z+.510)],[.035,.031,.035,.043],('trim','wood','void','trim'),b,8)
        for s in (-1,1):
            curve(f,h,[(x+s*.026,y-.137,z+.471),(x+s*.151,y-.153,z+.574),
                       (x+s*.153,y-.169,z+.702),(x+s*.099,y-.171,z+.773)],
                  [.034,.034,.032,.011],'trim',b)
        jewel(f,h,x,y-.182,z+.654,.091,.166,b)
        return
    # Oversized silver fantasy silhouette, no functional firearm or aiming geometry.
    bl=.652 if key=='captain' else .494 if key=='swordsman' else .411
    curve(f,h,[(x,y-.109,z-.125),(x,y-.106,z+.124)],[.036,.034],'void',b,7)
    curve(f,h,[(x-.107,y-.102,z+.105),(x,y-.121,z+.122),(x+.107,y-.102,z+.105)],
          [.029,.042,.029],'trim',b,6)
    e=.091 if key=='captain' else .070
    plate(f,h,[(x-e,z+.128),(x-e*1.21,z+.211),(x-e*.83,z+bl*.83),(x,z+bl+.11),
               (x+e*.83,z+bl*.83),(x+e*1.21,z+.211),(x+e,z+.128)],
          y-.127,.045,('metal','edge','metal','dark_metal'),b,'edge')
    curve(f,h,[(x,y-.178,z+.162),(x,y-.184,z+.322),(x,y-.161,z+bl*.91)],
          [.015,.012,.004],'glyph' if key=='captain' else 'trim',b,5)
    if key=='shieldbearer':
        b='Hand.L';base=h.head(b)/h.size;base.x/=h.wide;x,y,z=base
        q=[(-.254,.273),(.0,.333),(.254,.273),(.255,-.090),(.152,-.234),
           (0,-.357),(-.152,-.234),(-.255,-.090)]
        plate(f,h,[(x+a,z+c) for a,c in q],y-.128,.069,('metal','crest','metal','crest_dark'),b,'trim')
        for s in (-1,1):
            curve(f,h,[(x+s*.205,y-.176,z+.201),(x+s*.073,y-.210,z+.101),(x,y-.230,z+.054),
                       (x+s*.104,y-.198,z-.045)],[.020,.020,.021,.010],'trim',b)
        jewel(f,h,x,y-.238,z+.026,.083,.111,b)


def forge_actor(f,h,key):
    boots(f,h)
    upper(f,h,key)
    head(f,h,key)
    equipment(f,h,key)
