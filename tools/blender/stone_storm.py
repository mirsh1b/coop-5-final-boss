"""Original living stone and lightning cousins for the same action contract."""
from math import pi,cos,sin
from mathutils import Vector
from forge_geometry import mix,weight
from hero_designs import contour,boot,cloth_panel,mirror_poly,finger_armor


STONE=('stone','stone_dark','stone_lit','stone','clay','stone_dark')
BLUES=('storm','lit_storm','obsidian','dark','lit_storm','storm')


def fissure(f,points,bone,w=.04,glow='amber'):
    f.streak(points,[w*.56]+[w]*(len(points)-2)+[w*.66],glow,bone,5)


def rock(f,c,rx,ry,rz,bone,shaft=.0,n=7):
    x,y,z=c
    return f.torso([(z-rz,x-rx*.20,y,.49*rx,.55*ry),
     (z-rz*.57,x-rx*.08,y-.07*ry,rx*.91,ry*.78),
     (z+rz*.15,x,y,rx,ry),
     (z+rz*.64,x+rx*.13+shaft,y+.06*ry,rx*.72,ry*.71),
     (z+rz,x+rx*.08+shaft,y+.12*ry,rx*.31,ry*.33)],n,STONE,bone,pi/n,tri=True)


def crystal(f,c,extent,slot,bone,sign=1.0):
    x,y,z=c;a,b,h=extent
    f.tube([((x,y,z),a,b),((x+sign*a*.36,y,z+.42*h),a*.96,b*.81),
       ((x+sign*a*.66,y+.055,z+.71*h),a*.56,b*.49),((x+sign*a*.92,y+.08,z+h),.024,.020)],
      5,slot,bone,pi/10,tri=True)


def gromm_arm(f,h,side,evolved):
    sign=1 if side=='L' else -1
    j='UpperArm.'+side;n='Forearm.'+side;a=h.head(j);b=h.tail(j);c=h.tail(n)
    f.limb(a,b,.515,.390,STONE,j,8,.85,True)
    f.limb(b,c,.40,.42,STONE,n,8,.91,True)
    p=mix(a,b,.45)+Vector((sign*.28,.045,.215));rock(f,p,.48,.54,.512,j,sign*.1)
    r=mix(b,c,.58);rock(f,r,.485,.43,.47,n,sign*.09)
    y=r.y-.34;x=r.x
    fissure(f,[(x-sign*.31,y,3.135),(x-sign*.21,y-.11,3.19),(x+sign*.045,y-.117,3.095),
               (x+sign*.16,y-.089,3.21),(x+sign*.34,y-.005,3.18)],n,.049 if evolved else .031)
    hand='Hand.'+side;w=h.head(hand)
    rock(f,w+Vector((sign*.215,-.012,-.137)),.48,.415,.393,hand,sign*.105,8)
    for i,dy in enumerate((-.25,-.08,.07,.23)):
        kn=w+Vector((sign*(.385-.017*i),dy,.02-i*.013));rock(f,kn,.154,.13,.18,hand,n=5)
    temple=w+Vector((sign*.29,-.295,-.13));f.wedgegem(temple,(.18,.21),.067,('amber','sand','clay'),'stone_dark',hand)


def gromm_leg(f,h,side):
    t='Thigh.'+side;n='Shin.'+side;j='Foot.'+side
    a=h.head(t);b=h.tail(t);c=h.tail(n);x=b.x
    f.limb(a,b,.49,.44,STONE,t,8,.79,True)
    f.limb(b,c,.455,.308,STONE,n,7,.85,True)
    rock(f,(x,-.24,b.z-.055),.47,.352,.41,n,n=7)
    f.plate([(x-.27,1.22),(x-.123,1.47),(x+.245,1.32),(x+.334,1.08),(x+.188,.89),(x-.242,1.01)],
            -.44,.149,('stone','stone_lit','clay'),'Shin.'+side,.13,.078,'stone_dark')
    fissure(f,[(x-.18,-.59,1.03),(x-.108,-.622,1.17),(x+.034,-.609,1.22),(x+.14,-.58,1.36)],n,.032)
    boot(f,h,side,STONE,'stone_dark','clay',1.38)
    wx=h.head(j).x
    for i in [-1,0,1]:
        f.torso([(0.006,wx+.235*i,-.802,.134,.185),(.12,wx+.235*i,-.811,.145,.20),
                  (.25,wx+.235*i,-.77,.116,.174)],6,STONE,j,pi/6,'stone_dark',True)


def build_gromm(f,h,evolved=False,apex=False):
    f.torso([(1.99,0,.051,.68,.49),(2.29,0,.074,.88,.588),(2.62,0,.087,.788,.59),(2.83,0,.092,.70,.526)],
             8,STONE,'Pelvis',pi/8,tri=True)
    f.torso([(2.52,0,.084,.691,.521,'Pelvis'),(2.82,0,.05,.94,.59,'Spine'),(3.16,0,.16,1.07,.68,'Spine'),
             (3.51,0,.18,1.29,.74,'Chest'),(3.78,0,.19,1.17,.73,'Chest'),(4.01,0,.094,.88,.56,'Chest')],
            9,STONE,'Spine',pi/9,tri=True)
    for side,sign in [('L',1),('R',-1)]:
        gromm_leg(f,h,side);gromm_arm(f,h,side,evolved)
        b='Clavicle.'+side
        rock(f,(sign*1.31,.15,3.87),.72,.65,.598,b,sign*.13,8)
        rock(f,(sign*1.609,.26,4.02),.55,.543,.514,b,sign*.15,7)
        rock(f,(sign*1.190,.78,3.68),.49,.448,.427,b,sign*.085,7)
        f.plate(mirror_poly([(.174,3.34),(.42,3.81),(.93,3.94),(1.19,3.67),(1.14,3.34),(.665,3.03)],sign),
                 -.532,.235,('stone','stone_dark','stone_lit','clay'),'Chest',.13,.111,'stone_dark')
        f.plate(mirror_poly([(.211,2.93),(.56,3.16),(.84,2.97),(.868,2.62),(.594,2.39),(.25,2.56)],sign),
                 -.496,.141,('clay','stone','stone_dark'),'Spine',.16,.074,'stone_dark')
        f.plate(mirror_poly([(.272,2.34),(.635,2.45),(.874,2.25),(.781,1.98),(.449,1.79),(.29,1.94)],sign),
                 -.39,.144,('stone_dark','clay','stone','stone_dark'),'Flap.'+side,.185,.084,'gold')
        fissure(f,[(sign*.24,-.771,3.42),(sign*.44,-.790,3.57),(sign*.63,-.761,3.51),
                 (sign*.822,-.741,3.68),(sign*1.008,-.643,3.62)],'Chest',.089 if evolved else .057)
        contour(f,[(sign*1.09,.576,3.94),(sign*.74,.768,3.84),(sign*.41,.807,3.69),(sign*.48,.712,3.49)],
                'amber' if evolved else 'sand','Chest',.059 if evolved else .036)
        crystal(f,(sign*1.421,.54,4.22),(.222,.182,.424 if evolved else .183),('jade','teal','mint_dark','stone_lit'),b,sign)
        if evolved and not apex:
            wb='Wing.'+side;wt='WingTip.'+side
            f.streak([(sign*.75,.681,3.49),(sign*1.38,.97,4.23),(sign*2.18,1.034,4.6)],
                     [.067,.079,.042],'amber',wb,6)
            rock(f,(sign*2.181,1.018,4.57),.36,.378,.43,wt,sign*.08,6)
            rock(f,(sign*1.528,1.21,4.52),.32,.344,.36,wb,sign*.092,6)
            crystal(f,(sign*2.105,1.047,4.76),(.19,.168,.51),('mint','jade','stone_lit','teal'),wt,sign)
            crystal(f,(sign*1.568,1.178,4.66),(.13,.12,.57),('sand','amber','clay','stone_lit'),wb,sign)
    f.wedgegem((0,-.792,3.452),(.258,.313),.135,('amber','sand','fire'),'stone_dark','Chest')
    f.plate([(-.447,3.54),(0,3.884),(.447,3.54),(0,3.196)],.77,.088,('sand','amber','clay'),'Chest',.16,.064,'stone_dark',outward=1)
    f.torso([(3.838,0,.074,.51,.379),(4.126,0,-.066,.45,.339),(4.257,0,-.106,.42,.329)],8,STONE,'Neck',pi/8,tri=True)
    rock(f,(0,-.113,4.371),.633,.510,.491,'Head',n=8)
    f.plate([(-.49,4.489),(-.36,4.686),(.0,4.756),(.36,4.689),(.493,4.48),(.424,4.213),
             (.048,4.086),(-.342,4.172)],-.487,.167,('clay','stone','stone_dark','stone_lit'),'Head',.15,.079,'stone_dark')
    f.plate([(-.45,4.507),(-.229,4.605),(.021,4.512),(.237,4.598),(.441,4.503),(.207,4.428),
             (0,4.482),(-.213,4.427)],-.646,.067,'stone_dark','Head',.1,.025,'stone')
    for sign in (-1,1):
        f.plate(mirror_poly([(.124,4.49),(.304,4.528),(.322,4.46),(.198,4.412),(.09,4.440)],sign),
                 -.688,.026,('amber','sand','fire'),'Head',.139,.019,'stone_dark')
        for k in range(2):
            rock(f,(sign*(.43+k*.11),.165+k*.074,4.56+.083*k),.247,.289,.28,'Head',sign*.051,6)
    f.wedgegem((0,-.537,4.721),(.143,.203),.077,('amber','gold','stone_lit'),'clay','Head')
    if evolved and not apex:
        crystal(f,(0,.09,4.69),(.23,.199,.66),('jade','mint_dark','cyan','stone_lit'),'Crown')
        for sign in (-1,1):
            crystal(f,(sign*.26,.26,4.65),(.14,.13,.419),('amber','sand','stone_lit'),'Crown',sign)


def segmented_ring(f,center,rx,rz,n,slot,bone,part=.73,tube=.044):
    x,y,z=center
    for i in range(n):
        a=2*pi*i/n;b=2*pi*(i+part)/n
        points=[(x+rx*cos(a+(b-a)*t),y+.036*sin(a+(b-a)*t),z+rz*sin(a+(b-a)*t)) for t in (0,.45,1)]
        f.streak(points,[tube*.65,tube,tube*.65],slot,bone,6)


def zevron_focus(f,h,evolved):
    b='Hand.L';w=h.head(b);c=(w.x+.184,w.y-.229,w.z+.276)
    f.orb(c,(.227,.225,.331),8,('storm','lit_storm','cyan','arc'),b,pi/8,5)
    segmented_ring(f,c,.377,.454,6,('electrum','cyan','gold'),b,.75,.048)
    if evolved:segmented_ring(f,(c[0],c[1]+.085,c[2]),.558,.551,8,('cyan','arc','lit_storm'),b,.48,.044)


def zevron_arm(f,h,side):
    s=1 if side=='L' else -1;a='UpperArm.'+side;j='Forearm.'+side
    A=h.head(a);B=h.tail(a);C=h.tail(j)
    f.limb(A,B,.316,.203,BLUES,a,8,.81,True)
    f.limb(B,C,.24,.171,('lit_storm','storm','gold','teal'),j,8,.84,True)
    for t in (.28,.64,.90):
        u=mix(B,C,t);v=mix(B,C,min(.995,t+.105));r=.25+(1-t)*.11
        f.tube([(u,r,r*.74),(v,r*.88,r*.70)],7,'electrum' if t>.4 else 'storm',j,pi/7)
    r=mix(B,C,.67);f.wedgegem((r.x,r.y-.27,r.z),(.128,.17),.051,('arc','cyan','storm'),'gold',j)
    finger_armor(f,h,side,('storm','obsidian','lit_storm'),'electrum')


def build_zevron(f,h,evolved=False,apex=False):
    f.torso([(2.073,0,.02,.50,.357),(2.35,0,.038,.58,.402),(2.76,0,-.012,.505,.376)],
            10,BLUES,'Pelvis',pi/10,tri=True)
    f.torso([(2.55,0,.037,.47,.381,'Pelvis'),(2.92,0,-.035,.553,.408,'Spine'),
             (3.21,0,.008,.643,.473,'Spine'),(3.56,0,.073,.768,.493,'Chest'),
             (3.78,0,.099,.68,.417,'Chest'),(3.92,0,.037,.423,.324,'Chest')],10,BLUES,'Chest',pi/10,tri=True)
    for side,s in [('L',1),('R',-1)]:
        zevron_arm(f,h,side)
        t='Thigh.'+side;j='Shin.'+side
        A=h.head(t);B=h.tail(t);C=h.tail(j);x=B.x
        f.limb(A,B,.281,.232,BLUES,t,8,.81,True)
        f.limb(B,C,.232,.159,('obsidian','storm','lit_storm','gold'),j,8,.76,True)
        f.orb((x,-.18,B.z+.04),(.26,.198,.209),7,('lit_storm','storm','electrum'),j,pi/7)
        f.plate([(x-.163,1.23),(x+.123,1.31),(x+.201,1.059),(x+.149,.53),(x-.119,.445),(x-.18,.70)],
                -.224,.11,('storm','lit_storm','obsidian'),'Shin.'+side,.151,.067,'electrum')
        fissure(f,[(x-.061,-.397,1.066),(x+.058,-.401,.954),(x-.026,-.394,.845),
                   (x+.095,-.356,.742)],j,.033,'arc' if evolved else 'cyan')
        boot(f,h,side,('storm','obsidian','lit_storm'),'shadow','electrum',.88)
        outline=[(.39,3.533),(.483,3.846),(.787,4.109),(.968,4.013),(1.22,3.762),(1.092,3.53),(.666,3.43)]
        f.plate(mirror_poly(outline,s),-.361,.163,('storm','obsidian','lit_storm','teal'),
                'Clavicle.'+side,.12,.07,'electrum')
        p=[(s*.761,.172,3.65),(s*1.028,.196,3.862),(s*1.28,.24,4.222),(s*1.211,.269,4.433)]
        f.streak(p,[.191,.169,.114,.026],('electrum','cyan','storm','lit_storm'),'Clavicle.'+side,6)
        f.plate(mirror_poly([(.073,3.369),(.325,3.744),(.596,3.737),(.713,3.478),(.53,3.269),(.286,3.097)],s),
                -.432,.166,('storm','lit_storm','obsidian','dark'),'Chest',.145,.089,'electrum')
        contour(f,[(s*.13,-.628,3.387),(s*.282,-.624,3.515),(s*.339,-.597,3.401),(s*.544,-.580,3.56)],
                'arc' if evolved else 'cyan','Chest',.040)
        f.plate(mirror_poly([(.28,2.273),(.551,2.53),(.72,2.405),(.687,2.177),(.564,1.922),(.34,1.892)],s),
                -.354,.124,('storm','obsidian','teal','lit_storm'),'Flap.'+side,.137,.07,'electrum')
        rows=[[(s*.033,.424,3.72),(s*.31,.433,3.784),(s*.59,.399,3.68)],
              [(s*.055,.624,3.223),(s*.41,.634,3.209),(s*.75,.561,3.16)],
              [(s*.094,.777,2.57),(s*.522,.761,2.478),(s*.869,.655,2.52)],
              [(s*.181,1.028,1.715),(s*.646,.963,1.53),(s*.878,.823,1.60)],
              [(s*.254,1.164,1.227),(s*.584,1.10,1.014),(s*.834,.956,1.291)]]
        cloth_panel(f,rows,'Cloth.'+side,'ClothTip.'+side,('storm','obsidian','lit_storm','dark'),'electrum',.048,'storm')
        outline=[(s*.401,.577,3.419),(s*.605,.716,3.586),(s*.769,.639,3.472),(s*.997,.68,3.61)]
        f.streak(outline,[.032,.044,.035,.020],('cyan','arc','lit_storm'),'Chest',6)
        if evolved and not apex:
            A=(s*.51,.38,3.58);B=(s*1.15,.741,4.17);C=(s*1.62,.744,4.32);D=(s*1.81,.96,4.88);E=(s*2.406,1.0,5.34)
            wing='Wing.'+side;tip='WingTip.'+side
            f.tube([(A,.166,.134,wing),(B,.211,.159,wing),(C,.193,.127,weight(wing,tip,.52)),
                    (D,.158,.096,tip),(E,.025,.029,tip)],7,('gold','electrum','storm','teal'),wing,tri=True)
            F=(s*2.14,1.21,4.18);K=(s*1.2,1.006,3.93)
            f.poly([B,C,D,F,K],('cyan' if s>0 else 'arc'),[wing,weight(wing,tip,.51),tip,tip,wing])
            f.tube([(B,.05,.045,wing),(K,.052,.049,wing),(F,.042,.035,tip)],6,('arc','cyan','lit_storm'),wing)
    f.wedgegem((0,-.603,3.435),(.145,.227),.089,('arc','cyan','electrum'),'electrum','Chest')
    f.wedgegem((0,-.425,2.554),(.153,.148),.062,('gold','electrum','cyan'),'storm','Pelvis')
    f.torso([(3.822,0,.04,.294,.257),(4.157,0,-.027,.264,.243)],8,('obsidian','storm'),'Neck',pi/8)
    f.torso([(4.025,0,-.10,.267,.321),(4.188,0,-.13,.398,.373),(4.449,0,-.069,.438,.400),
             (4.695,0,.018,.341,.334),(4.835,0,.16,.208,.216),(4.982,0,.243,.09,.113)],8,
            ('storm','lit_storm','obsidian','cyan'),'Head',pi/8,tri=True)
    f.plate([(-.362,4.489),(-.226,4.659),(0,4.781),(.226,4.659),(.364,4.489),(.268,4.225),
             (0,4.079),(-.269,4.225)],-.322,.115,('gold','electrum','ivory','storm'),'Head',.153,.104,'storm')
    for s in (-1,1):
        f.plate(mirror_poly([(.042,4.503),(.272,4.565),(.309,4.50),(.232,4.421),(.078,4.426)],s),
                -.479,.023,'obsidian','Head',.09,.016,'gold')
        f.plate(mirror_poly([(.076,4.489),(.26,4.539),(.223,4.444),(.117,4.448)],s),
                -.514,.021,('arc','cyan','arc'),'Head',.10,.008,'storm')
        f.streak([(s*.318,.102,4.50),(s*.484,.208,4.63),(s*.475,.241,4.86),(s*.601,.351,5.071)],
                [.155,.100,.056,.028],('electrum','gold','cyan'),'Head',6)
    f.wedgegem((0,-.475,4.634),(.09,.143),.061,('arc','cyan','storm'),'electrum','Head')
    if evolved and not apex:
        segmented_ring(f,(0,.23,5.20),.651,.388,7,('arc','cyan','electrum'),'Crown',.62,.043)
        f.wedgegem((0,.129,5.218),(.226,.402),.061,('arc','cyan','ivory'),'cyan','Crown')
    zevron_focus(f,h,evolved)


EXTRA={'gromm':build_gromm,'zevron':build_zevron}
