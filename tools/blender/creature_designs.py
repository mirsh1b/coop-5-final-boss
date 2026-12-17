"""The dragon and slime are different actor body plans, not re-skinned humans."""
from math import pi,cos,sin
import bpy
from mathutils import Vector,Matrix
from forge_geometry import mix,weight
from forge_rig import Humanoid
from hero_designs import contour,mirror_poly
from stone_storm import segmented_ring,crystal


class Creature(Humanoid):
    def marker_map(self):raise NotImplementedError
    def anchors(self):
        for name,bone,offset in self.marker_map():
            ob=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(ob)
            ob.empty_display_type='PLAIN_AXES';ob.empty_display_size=.23
            ob.parent=self.rig;ob.parent_type='BONE';ob.parent_bone=bone
            ob.matrix_world=Matrix.Translation(self.head(bone)+Vector(offset));ob['boss_attachment']=name


class Drake(Creature):
    def __init__(self):
        self.key='drakar';self.b={};self.rig=None
        self.add('Root',(0,0,0),(0,0,.52))
        self.add('Pelvis',(0,.82,1.93),(0,.23,2.14),'Root')
        self.add('Spine',(0,.34,2.13),(0,-.40,2.35),'Pelvis')
        self.add('Chest',(0,-.40,2.42),(0,-1.07,2.68),'Spine')
        self.add('Neck',(0,-1.04,2.63),(0,-1.51,2.99),'Chest')
        self.add('NeckTip',(0,-1.51,2.99),(0,-1.91,3.32),'Neck')
        self.add('Head',(0,-1.91,3.32),(0,-2.59,3.53),'NeckTip')
        self.add('Jaw',(0,-2.13,3.06),(0,-2.89,3.10),'Head')
        self.add('Crown',(0,-1.92,3.70),(0,-1.92,4.21),'Head')
        tail=[(0,1.19,2.01),(0,1.84,1.76),(0,2.52,1.53),(0,3.16,1.48),(0,3.73,1.64),(0,4.29,1.83)]
        for i in range(5):self.add('Tail_'+str(i),tail[i],tail[i+1],'Pelvis' if not i else 'Tail_'+str(i-1))
        for side,sign in [('L',1),('R',-1)]:
            def label(s):return s+'.'+side
            hip=(sign*.79,-.83,2.399);knee=(sign*1.02,-1.14,1.28);ankle=(sign*1.06,-1.01,.235)
            toe=(sign*1.06,-1.68,.155)
            self.add(label('Thigh'),hip,knee,'Chest')
            self.add(label('Shin'),knee,ankle,label('Thigh'))
            self.add(label('Foot'),ankle,toe,label('Shin'))
            self.add(label('Toe'),toe,(toe[0],-1.90,.126),label('Foot'))
            rearhip=(sign*.81,.78,1.999);rk=(sign*1.065,.325,1.071);ra=(sign*1.108,.879,.235);rt=(sign*1.108,.33,.156)
            self.add(label('RearThigh'),rearhip,rk,'Pelvis')
            self.add(label('RearShin'),rk,ra,label('RearThigh'))
            self.add(label('RearFoot'),ra,rt,label('RearShin'))
            self.add(label('RearToe'),rt,(rt[0],.129,.112),label('RearFoot'))
            self.add(label('Wing'),(sign*.49,-.485,2.84),(sign*1.84,-.08,4.18),'Chest')
            self.add(label('WingTip'),(sign*1.84,-.08,4.18),(sign*3.29,.57,4.46),label('Wing'))
            self.add(label('WingFan'),(sign*1.73,.00,4.08),(sign*2.32,1.33,3.08),label('Wing'))

    def marker_map(self):
        return [('Hand_R','Foot.R',(0,-.38,.02)),('Hand_L','Foot.L',(0,-.38,.02)),
                ('Cast','Jaw',(0,-.87,.14)),('Head','Head',(0,-.51,.24)),('FX_Chest','Chest',(0,-.51,.26))]


DRAGON_SCALE=('oxblood','slag','rust','oxblood','warm','ash')
DRAGON_BELLY=('horn','warm','brown','horn_light','copper')


def drake_paw(f,h,side,is_rear):
    sign=1 if side=='L' else -1
    b=('RearFoot' if is_rear else 'Foot')+'.'+side
    toe=('RearToe' if is_rear else 'Toe')+'.'+side
    x,y,z=h.head(b);xr=.345 if is_rear else .388
    f.torso([(0.008,x,y-.29,xr*.74,.339),(0.093,x,y-.32,xr,.429),(0.237,x,y-.28,xr,.434),
             (0.381,x,y-.17,xr*.77,.328),(0.492,x,y+.03,xr*.60,.259)],8,DRAGON_SCALE,b,pi/8,tri=True)
    for i,zx in enumerate((-.225,0,.218)):
        t=(x+zx,y-.585,.19);u=(x+zx*1.15,y-.804,.158);v=(x+zx*1.29,y-.908,.090)
        f.tube([(t,.109,.111),(u,.078,.078),(v,.023,.029)],6,('horn','ivory','copper'),toe,tri=True)
    for dz in (.24,.40):
        contour(f,[(x-xr*.7,y-.313,dz),(x,y-.45,dz-.012),(x+xr*.7,y-.313,dz)],'warm',b,.027)


def drake_wing(f,h,side,evolved):
    s=1 if side=='L' else -1
    W='Wing.'+side;T='WingTip.'+side;F='WingFan.'+side
    p=[(s*.49,-.45,2.87),(s*1.18,-.43,3.72),(s*1.84,-.08,4.18),
       (s*(3.8 if evolved else 3.28),.57,4.45 if evolved else 4.37),
       (s*(3.56 if evolved else 3.13),.89,3.83),
       (s*(3.60 if evolved else 3.05),1.51,3.18),
       (s*2.60,1.36,3.29),(s*2.34,2.10,2.86),(s*1.59,1.65,2.94),
       (s*1.23,1.98,2.43),(s*.57,.93,2.54),(s*.685,.04,2.65)]
    w=[W,W,weight(W,T,.48),T,T,T,weight(T,F,.42),F,weight(W,F,.72),F,W,W]
    faces=[((0,1,11),'slag'),((1,2,8),'oxblood'),((1,8,11),'rust'),((2,3,4),'warm'),
           ((2,4,6),'cape'),((2,6,8),'oxblood'),((4,5,6),'rust'),((6,7,8),'cape'),
           ((8,9,10),'rust'),((8,10,11),'slag')]
    for tri,shade in faces:
        f.poly([p[i] for i in tri],shade,[w[i] for i in tri])
    for ids in ((0,1,2,3),(2,4,5),(2,6,7),(1,8,9),(0,11,10)):
        f.tube([(p[i],.135 if k==0 else .083 if k<len(ids)-1 else .023,
                 .108 if k==0 else .061 if k<len(ids)-1 else .025,w[i]) for k,i in enumerate(ids)],
               7,('ash','rust','copper','warm') if not evolved else ('ash','ember','gold','rust'),W,tri=True)
    if evolved:
        t=(s*3.343,1.71,3.69)
        f.poly([p[4],p[5],t],'ember',[w[4],w[5],T])
        f.tube([(p[4],.068,.061,w[4]),(t,.021,.020,T)],6,'mint_dark',T)


def build_drakar(f,h,evolved=False,apex=False):
    for side,s in [('L',1),('R',-1)]:
        for rear in (False,True):
            b=('RearThigh' if rear else 'Thigh')+'.'+side
            c=('RearShin' if rear else 'Shin')+'.'+side
            A=h.head(b);B=h.tail(b);C=h.tail(c)
            f.limb(A,B,.52 if rear else .454,.31 if rear else .34,DRAGON_SCALE,b,8,.91,True)
            f.limb(B,C,.34,.243,('ash','slag','oxblood','rust'),c,7,.83,True)
            f.orb(B+Vector((s*.12,-.05,.05)),(.338,.34,.398),7,('warm','slag','rust'),c,pi/7)
            f.tube([(mix(B,C,.36),.313,.275),(mix(B,C,.62),.276,.254)],8,('warm','copper','ash'),c)
            drake_paw(f,h,side,rear)
            f.orb(A+Vector((s*.12,.044,.19)),(.592,.637,.537 if rear else .682),8,DRAGON_SCALE,b,pi/8)
        if not apex:drake_wing(f,h,side,evolved)
    f.tube([((0,1.30,1.94),.41,.40,'Pelvis'),((0,.84,2.02),.81,.76,'Pelvis'),
            ((0,.295,2.11),.844,.842,'Spine'),((0,-.376,2.27),.951,.848,'Chest'),
            ((0,-.91,2.48),.95,.731,'Chest'),((0,-1.28,2.51),.593,.492,'Chest')],
           11,DRAGON_SCALE,'Spine',pi/11,tri=True)
    f.tube([((0,-1.0,2.49),.518,.481,'Chest'),((0,-1.302,2.642),.582,.427,'Neck'),
            ((0,-1.514,2.911),.442,.387,'Neck'),((0,-1.785,3.169),.362,.382,'NeckTip'),
            ((0,-2.02,3.369),.361,.394,'Head')],9,DRAGON_SCALE,'Neck',pi/9,tri=True)
    f.tube([((0,-.143,1.509),.541,.255,'Spine'),((0,-.568,1.661),.682,.338,'Chest'),
            ((0,-1.054,2.051),.695,.349,'Chest'),((0,-1.468,2.487),.39,.266,'Neck'),
            ((0,-1.814,2.96),.278,.216,'NeckTip')],9,DRAGON_BELLY,'Spine',pi/9,tri=True)
    for k,z0 in enumerate((2.18,2.36,2.56,2.71,2.87)):
        x=.407-k*.034;y=-1.25-k*.135
        contour(f,[(-x,y+.13,z0),(0,y-.134,z0-.068),(x,y+.127,z0)],'horn','Chest' if k<2 else 'Neck',.038)
    tail_points=[h.head('Tail_'+str(i)) for i in range(5)]+[h.tail('Tail_4')]
    for i in range(5):
        b='Tail_'+str(i);a=tail_points[i];c=tail_points[i+1];r=.44-i*.067
        f.limb(a,c,r,r*.83,DRAGON_SCALE,b,8,.78,True)
        tip=mix(a,c,.65)
        f.tube([(tip+Vector((0,0,r*.66)),r*.49,r*.57),
                (tip+Vector((0,.12,r*1.6)),r*.28,r*.30),
                (tip+Vector((.02,.32,r*1.84)),.025,.023)],6,
                ('horn','warm','gold','ivory'),'Tail_'+str(i),tri=True)
    f.poly([(-.073,4.02,1.719),(-.49,4.359,1.886),(0,4.708,1.966),(.48,4.365,1.881)],
           'copper' if evolved else 'rust','Tail_4')
    for i,(y,z) in enumerate([(1.10,2.55),(.71,2.746),(.25,2.92),(-.24,3.06),(-.64,3.14),(-1.08,3.18),(-1.51,3.45)]):
        b='Pelvis' if i<2 else 'Spine' if i<4 else 'Chest' if i<6 else 'NeckTip'
        r=.36 if evolved else .25
        f.tube([((0,y,z),r,.181),((0,y+.105,z+.30),r*.64,.151),((0,y+.305,z+(.72 if evolved else .50)),.025,.019)],
               5,('warm','ivory','horn','ember' if evolved else 'copper'),b,tri=True)
    # Broad angular muzzle and short jaw, keyed to open independently.
    f.tube([((0,-1.785,3.412),.516,.455),((0,-2.129,3.405),.712,.478),
            ((0,-2.42,3.335),.635,.457),((0,-2.819,3.303),.502,.363),((0,-3.08,3.331),.386,.29)],
           9,DRAGON_SCALE,'Head',pi/9,tri=True)
    f.tube([((0,-1.993,3.249),.442,.282),((0,-2.423,2.997),.568,.267),
            ((0,-2.764,2.953),.473,.246),((0,-3.069,3.012),.330,.173)],
           8,DRAGON_BELLY,'Jaw',pi/8,tri=True)
    f.plate([(-.346,3.38),(-.211,3.495),(.211,3.495),(.346,3.38),(.307,3.238),(-.3,3.238)],
            -3.077,.114,('iron','rust','warm'),'Head',.15,.057,'warm')
    for side,s in [('L',1),('R',-1)]:
        f.orb((s*.159,-3.171,3.389),(.089,.054,.051),6,'shadow','Head')
        f.orb((s*.501,-2.510,3.518),(.237,.188,.167),7,('shadow','ash','warm'),'Head')
        f.orb((s*.579,-2.585,3.541),(.169,.146,.109),7,('ember','fire','lava'),'Head')
        f.orb((s*.657,-2.649,3.547),(.073,.064,.077),6,'shadow','Head')
        contour(f,[(s*.365,-2.627,3.62),(s*.544,-2.441,3.726),(s*.684,-2.175,3.680)],'warm','Head',.094)
        f.tube([((s*.463,-1.89,3.68),.254,.227),((s*.626,-1.62,3.879),.220,.211),
                ((s*.75,-1.443,4.145),.152,.159),((s*.825,-1.33,4.472 if evolved else 4.306),.065,.066),
                ((s*.775,-1.212,4.574 if evolved else 4.372),.014,.018)],7,('horn','copper','ivory','horn_light'),'Head',tri=True)
        # Blunt decorative cartoon teeth on the animated lower jaw.
        for k in (0,1):
            a=(s*(.407-k*.095),-2.54-k*.233,3.127)
            f.streak([a,(a[0]*.988,a[1]-.03,a[2]+.13)],[.071,.020],'ivory','Jaw',5)
        fiss= [(s*.59,-2.089,3.579),(s*.634,-1.806,3.445),(s*.522,-1.524,3.155)]
        contour(f,fiss,'mint_dark' if evolved else 'copper','NeckTip',.046)
    f.wedgegem((0,-2.706,3.713),(.163,.194),.083,('ember','fire','lava'),'copper','Head')
    if evolved and not apex:
        crystal(f,(0,-1.682,3.737),(.183,.138,.705),('ember','lava','fire','teal'),'Crown')
        crystal(f,(-.273,-1.70,3.671),(.13,.112,.484),('horn','ember','gold'),'Crown',-1)
        crystal(f,(.273,-1.70,3.671),(.13,.112,.484),('horn','ember','gold'),'Crown',1)


class Slime(Creature):
    def __init__(self):
        self.key='glups';self.b={};self.rig=None
        self.add('Root',(0,0,0),(0,0,.52))
        self.add('Body',(0,0,.78),(0,0,1.60),'Root')
        self.add('Puddle',(0,.10,.27),(0,.1,.61),'Body')
        self.add('Core',(0,-.01,1.99),(0,-.018,2.69),'Body')
        self.add('Neck',(0,-.04,2.49),(0,-.1,2.99),'Core')
        self.add('Head',(0,-.221,2.84),(0,-.27,3.39),'Neck')
        self.add('Jaw',(0,-.751,2.205),(0,-.86,2.498),'Core')
        self.add('Crown',(0,-.017,3.47),(0,-.017,4.02),'Head')
        self.add('Trail',(0,1.17,.48),(0,1.48,.81),'Body')
        for side,s in [('L',1),('R',-1)]:
            self.add('Lobe.'+side,(s*.81,-.102,1.604),(s*1.47,-.12,1.78),'Core')
            self.add('Hand.'+side,(s*1.465,-.125,1.767),(s*1.81,-.27,1.71),'Lobe.'+side)
            self.add('Eye.'+side,(s*.48,-.941,2.73),(s*.48,-1.07,2.85),'Head')
            self.add('Fin.'+side,(s*.86,.44,2.43),(s*1.27,.78,3.07),'Core')
            self.add('Bubble.'+side,(s*.64,.45,3.384),(s*.94,.53,3.72),'Fin.'+side)

    def marker_map(self):
        return [('Hand_R','Hand.R',(0,-.15,.035)),('Hand_L','Hand.L',(0,-.15,.035)),
                ('Cast','Jaw',(0,-.61,.16)),('Head','Head',(0,-.49,.25)),('FX_Chest','Core',(0,-1.03,.23))]


GEL=('sap','deep_sap','jade','sap','lime','mint_dark','sap','mint_dark')


def gel_core(f,evolved,tone=GEL):
    extra=1.15 if evolved else 1.0
    r=[(0.006,.98,.89,.09,'Puddle'),(.174,1.29,1.10,.12,'Puddle'),(.421,1.55,1.29,.116,weight('Puddle','Body',.61)),
       (.875,1.705,1.39,.087,'Body'),(1.341,1.721,1.397,.093,'Body'),
       (1.841,1.635,1.323,.103,weight('Body','Core',.64)),(2.303,1.508,1.284,.071,'Core'),
       (2.710,1.258,1.147,.042,weight('Core','Head',.68)),(3.067,1.026,.945,.063,'Head'),
       (3.363,.734,.697,.087,'Head'),(3.556,.383,.344,.081,'Head'),(3.601,.149,.161,.067,'Head')]
    sections=[]
    for k,(z,rx,ry,y,bone) in enumerate(r):
        ring=[]
        for i in range(12):
            angle=2*pi*i/12+(k%2)*pi/12
            wave=1+.073*cos(3*angle+.73*z)+.027*sin(5*angle+.41*k)
            ring.append(((cos(angle)*rx*wave*extra,y+sin(angle)*ry*wave*extra,z*(1.02 if evolved else 1)),bone))
        sections.append(ring)
    f.rings(sections,tone,tone[1],True)


def slime_crown(f,evolved):
    hero='Crown';r=.67 if evolved else .53;z=3.77 if evolved else 3.58
    f.torso([(z-.15,0,.04,r*.93,.89*r,hero),(z-.069,0,.039,r*1.08,r*.92,hero),
             (z+.115,0,.038,r,r*.88,hero),(z+.168,0,.039,r*1.02,r*.91,hero)],9,
            ('gold','electrum','old_gold','sand'),hero,pi/9,tri=True)
    for i in range(8):
        theta=2*pi*i/8;A=(r*cos(theta),.039+r*.90*sin(theta),z+.09);B=(r*cos(theta+.58),.039+r*.90*sin(theta+.58),z+.09)
        C=(r*1.1*cos(theta+.28),.039+r*sin(theta+.28),z+.48+.12*(i%2)+(.09 if evolved else 0))
        f.poly([A,B,C],'electrum' if i%2 else 'gold',hero)
        f.streak([mix(A,B,.51),C],[.043,.031],('gold','sand'),hero,5)
        f.orb(C,(.081,.081,.083),6,('amber','lime','mint') if evolved else ('gold','electrum','lime'),hero,pi/6)
    f.wedgegem((0,-r*.88-.055,z+.036),(.159,.183),.09,('lime','mint_dark','soul'),'gold',hero)
    if evolved:segmented_ring(f,(0,.098,z+.485),.78,.241,7,('lime','gold','soul'),hero,.41,.032)


def build_glups(f,h,evolved=False,apex=False):
    k=1.14 if evolved else 1.0
    tone=('storm','teal','jade','mint_dark','arc','cyan','teal','sap') if apex else GEL
    gel_core(f,evolved,tone)

    for s,side in [(-1,'R'),(1,'L')]:
        b='Lobe.'+side;j='Hand.'+side;eye='Eye.'+side
        # Side blobs function as squishy nonhuman appendages. Weight changes
        # across each sweep connect the outer curl back to the body.
        f.tube([((s*1.04*k,-.10,1.55),.44,.46,weight('Core',b,.53)),
                ((s*1.49*k,-.146,1.62),.42,.417,b),
                ((s*1.81*k,-.35,1.67),.316,.338,weight(b,j,.72)),
                ((s*1.97*k,-.47,1.82),.214,.229,j),((s*2.013*k,-.43,1.931),.052,.078,j)],
               8,tone,b,pi/8,tri=True)
        ex=s*.509*k;ey=-1.00*k;ez=2.71 if s>0 else 2.77
        f.orb((ex,ey+.08,ez),(.434,.221,.379),9,('jade','deep_sap','mint_dark'),eye,pi/9,5)
        f.orb((ex,ey-.085,ez),(.334,.195,.280 if s>0 else .311),9,('ivory','soul','ivory_low'),eye,pi/9,5)
        px=ex-.041
        f.orb((px,ey-.249,ez-.045),(.139,.061,.196),8,('shadow','soft_black','obsidian'),eye,pi/8,5)
        f.orb((px+.058,ey-.301,ez+.023),(.060,.031,.064),6,'soul',eye,pi/6)
        contour(f,[(ex-s*.278,ey+.046,ez+.286),(ex-s*.069,ey-.069,ez+.348),(ex+s*.255,ey,ez+.317)],
                'deep_sap','Head',.078)
        f.wedgegem((s*1.065*k,-1.022*k,2.243),(.178,.137),.035,('mint_dark','lime','sap'),'jade','Core')
        for ix in (0,1,2):
            xx=s*(.961+ix*.174)*k
            zz=.64+ix*.19 if s>0 else 1.08+ix*.19
            f.orb((xx,-.82*k+ix*.074,zz),(.189-ix*.03,.127,.18-ix*.025),6,('sap','mint_dark','mint'),b,pi/6)
        if evolved and not apex:
            v='Fin.'+side;m='Bubble.'+side
            f.tube([((s*.79,.58,2.58),.406,.286,v),((s*1.209,.85,2.94),.374,.279,v),
                    ((s*1.54,.999,3.359),.251,.206,weight(v,m,.647)),
                    ((s*1.66,1.156,3.57),.077,.074,m)],8,('jade','mint_dark','sap','lime'),v,tri=True)
            f.orb((s*1.28,.60,3.65),(.234,.197,.238),8,('soul','mint','lime'),m,pi/8)
    f.plate([(-.454,2.221),(-.26,2.136),(-.108,2.08),(.12,2.07),(.335,2.125),(.494,2.255),
             (.313,1.977),(.116,1.9),(-.12,1.91),(-.331,2.00)],-1.185*k,.042,
            ('deep_sap','shadow','soft_black'),'Jaw',.108,.048,'deep_sap')
    f.plate([(-.09,2.086),(.087,2.071),(.056,1.966),(-.046,1.969)],-1.259*k,.029,
            ('ivory','soul'),'Jaw',.146,.013,'ivory_low')
    f.tube([((0,1.02,.459),.418,.361),((.175,1.43,.418),.404,.272),
            ((.373,1.75,.415),.149,.129),((.494,1.864,.462),.037,.042)],8,tone,'Trail',tri=True)
    if not apex:slime_crown(f,evolved)


CREATURES={'drakar':(Drake,build_drakar),'glups':(Slime,build_glups)}
