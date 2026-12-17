"""Distinct second-form silhouettes for the four earned characters."""
from math import cos,pi,sin

from forge_geometry import mix,weight
from hero_designs import cloth_panel,contour,mirror_poly
from stone_storm import build_gromm,build_zevron,crystal,fissure,rock,segmented_ring
from creature_designs import build_drakar,build_glups


def gromm_apex(f,h):
    build_gromm(f,h,True,apex=True)
    for side,s in [('L',1),('R',-1)]:
        W='Wing.'+side;T='WingTip.'+side
        b='Clavicle.'+side
        p1=(s*.65,.646,3.382)
        p2=(s*1.52,.938,4.09)
        p3=(s*2.12,1.119,4.33)
        tip=(s*2.79,1.183,5.263)
        f.tube([(p1,.214,.187,W),(p2,.178,.141,W),(p3,.171,.129,weight(W,T,.58)),
                (tip,.022,.022,T)],7,('stone_dark','clay','stone','stone_lit'),W,tri=True)
        for i,(x,y,z) in enumerate([(1.148,1.05,4.21),(1.70,1.26,4.72),(2.288,1.21,4.849),
                                      (2.48,1.21,5.26),(2.77,1.22,5.462)]):
            j=W if i<2 else T
            rock(f,(s*x,y,z),.43-.047*i,.33-.029*i,.503-.050*i,j,s*.062,7)
            crystal(f,(s*x,y-.255,z+.101),(.194-.015*i,.134-.011*i,.513+.02*(i%2)),
                    ('gold','amber','sand','stone_lit'),'WingTip.'+side if i>=2 else W,s)
            if i%2==1:
                f.wedgegem((s*x,y+.326,z),(.144,.226),.054,('amber','fire','sand'),'stone_dark',j)
        # Giant split geode wrists are rigid plates keyed with the animated fist.
        hand='Hand.'+side
        w=h.head(hand);cx=w.x+s*.272;cy=w.y
        for i in range(3):
            zz=w.z+.274-.293*i
            rock(f,(cx+s*.176,cy+.056,zz),.265-.018*i,.336,.194,hand,s*.025,6)
            f.wedgegem((cx+s*.136,cy-.413,zz),(.175,.113),.077,
                       ('amber','sand','fire','gold'),'stone_dark',hand)
        shoulder=[(.94,3.69),(1.21,4.22),(1.68,4.51),(2.09,4.36),(2.27,4.02),
                  (2.101,3.65),(1.501,3.471)]
        f.plate(mirror_poly(shoulder,s),-.342,.257,('stone','stone_dark','clay','stone_lit'),
                b,.165,.098,'stone_dark')
        fissure(f,[(s*.995,-.441,3.841),(s*1.30,-.522,3.87),(s*1.51,-.572,4.131),
                   (s*1.785,-.529,4.10),(s*2.07,-.455,4.31)],b,.084,'amber')
        rock(f,(s*.386,.143,4.742),.271,.231,.27,'Crown',s*.043,6)
        crystal(f,(s*.327,.06,4.915),(.187,.153,.336),('stone_dark','clay','amber','sand'),'Crown',s)
    # Five lodged top geode facets create a crown-like cavern skyline.
    crystal(f,(0,-.052,4.803),(.259,.248,.58),('amber','sand','stone_lit','gold'),'Crown')
    f.wedgegem((0,.909,3.469),(.337,.204),.093,('amber','fire','clay'),'stone_dark','Chest')
    f.wedgegem((0,-.977,3.491),(.215,.185),.082,('amber','fire','sand'),'stone_dark','Chest')


def zevron_apex(f,h):
    build_zevron(f,h,True,apex=True)
    for side,s in [('L',1),('R',-1)]:
        W='Wing.'+side;T='WingTip.'+side
        c0=(s*.46,.402,3.63);c1=(s*1.09,.679,4.103);c2=(s*1.60,.826,4.69);c3=(s*1.95,.945,5.307)
        c4=(s*2.098,1.003,5.86)
        f.tube([(c0,.115,.119,W),(c1,.153,.144,W),(c2,.106,.091,weight(W,T,.62)),
                (c3,.094,.080,T),(c4,.018,.023,T)],7,('gold','electrum','obsidian','storm'),W,tri=True)
        # A diaphanous impression, but only opaque compact panels in Godot.
        D=(s*1.24,.82,4.74);E=(s*1.69,.83,5.48);F=(s*1.51,.92,5.20);G=(s*1.873,.95,5.2)
        f.poly([c1,D,E,c3,G],('arc' if s>0 else 'cyan'),[W,W,T,T,T])
        f.poly([c2,F,c3,G],('cyan' if s>0 else 'arc'),[weight(W,T,.62),T,T,T])
        contour(f,[c2,c3,c4],'arc',T,.039)
        contour(f,[c1,D,E],'cyan',W,.024)
        for i,(dx,z) in enumerate([(1.829,3.872),(2.114,4.13),(2.283,4.438)]):
            hue=('cyan','arc','lit_storm','jade') if i%2==0 else ('arc','ivory','cyan','gold')
            crystal(f,(s*dx,1.053+i*.039,z),(.093+i*.021,.078,.223+i*.061),hue,T,s)
        rows=[[(s*.28,.57,3.504),(s*.65,.61,3.645),(s*.92,.55,3.53)],
              [(s*.45,.792,3.03),(s*.84,.78,3.08),(s*1.10,.644,3.10)],
              [(s*.67,1.064,2.58),(s*.95,.99,2.52),(s*1.27,.854,2.46)],
              [(s*.74,1.19,1.90),(s*1.095,1.065,1.96),(s*1.19,.96,2.15)],
              [(s*.75,1.36,1.427),(s*.872,1.278,1.58),(s*.956,1.219,1.75)]]
        cloth_panel(f,rows,'Cloth.'+side,'ClothTip.'+side,
                    ('storm','lit_storm','obsidian','cyan'),'electrum',.048,'shadow')
        # Crooked metallic hairpins distinguish the profile, mounted on the same rig.
        contour(f,[(s*.172,.113,4.624),(s*.296,.147,4.965),(s*.469,.211,5.041),
                   (s*.56,.252,5.426)],'electrum','Head',.048)
    crystal(f,(0,.225,4.91),(.119,.109,.925),('storm','cyan','arc','ivory'),'Crown')
    h0=h.head('Hand.L')
    c=(h0.x+.201,h0.y-.221,h0.z+.256)
    segmented_ring(f,c,.732,.499,7,('arc','electrum','cyan','gold'),'Hand.L',.69,.042)
    segmented_ring(f,(c[0],c[1]+.12,c[2]),.612,.484,6,('cyan','storm','electrum'),'Hand.L',.56,.039)
    f.wedgegem((0,.858,3.592),(.187,.314),.038,('arc','cyan','electrum'),'gold','Chest')


def drakar_apex(f,h):
    build_drakar(f,h,True,apex=True)
    for side,s in [('L',1),('R',-1)]:
        W='Wing.'+side;T='WingTip.'+side;F='WingFan.'+side
        points=[(s*.52,-.443,2.868),(s*1.16,-.56,3.759),(s*1.817,-.192,4.288),
                (s*2.82,-.02,4.63),(s*4.08,.13,4.52),(s*3.63,.55,4.13),
                (s*3.56,1.35,3.39),(s*3.21,1.26,3.73),(s*2.80,1.54,3.49),
                (s*2.66,2.339,2.95),(s*2.303,2.071,3.16),(s*1.82,2.239,2.95),
                (s*1.67,2.680,2.62),(s*1.246,2.075,2.60),(s*.64,.836,2.44)]
        w=[W,W,weight(W,T,.48),T,T,T,T,T,weight(T,F,.41),F,F,F,F,F,W]
        faces=[((0,1,14),'ash'),((1,2,13),'rust'),((1,13,14),'slag'),
               ((2,3,7),'oxblood'),((3,4,5),'fire'),((3,5,7),'warm'),((5,6,7),'ember'),
               ((2,7,8),'rust'),((2,8,10),'copper'),((8,9,10),'ember'),
               ((2,10,11),'warm'),((2,11,13),'slag'),((11,12,13),'rust')]
        for ids,color in faces:
            f.poly([points[i] for i in ids],color,[w[i] for i in ids])
        for idx in [(0,1,2,3,4),(2,7,6),(2,8,9),(2,11,12),(1,13,14)]:
            r=[(.162,.140),(.096,.082),(.070,.060),(.053,.042),(.025,.026)]
            radi=[(.032,.032) if i==len(idx)-1 else r[i] for i in range(len(idx))]
            f.tube([(points[j],*radi[i],w[j]) for i,j in enumerate(idx)],
                   7,('ash','copper','gold','warm','ember'),W,tri=True)
        # A serrated gold cheek fin has real movement from the jaw/cast rig.
        j='Head';outline=[(.473,3.42),(.690,3.61),(.870,3.80),(1.046,4.08),
                         (1.196,4.10),(1.068,3.80),(.907,3.53),(.711,3.37)]
        f.plate(mirror_poly(outline,s),-2.088,.201,
                ('ash','horn','copper','gold','ember'),j,.18,.079,'copper')
        contour(f,[(s*.46,-2.181,3.47),(s*.654,-2.215,3.59),(s*.832,-2.207,3.70)],'fire',j,.032)
        f.tube([((s*.31,-1.759,3.752),.184,.137),((s*.458,-1.522,4.203),.145,.102),
                ((s*.504,-1.262,4.671),.093,.081),((s*.566,-1.02,5.031),.026,.021)],
               7,('ash','horn','gold','warm','ember'),'Crown',tri=True)
        f.tube([((s*.04,4.218,1.789),.087,.083),((s*.414,4.551,1.975),.102,.076),
                ((s*.690,4.668,2.056),.093,.060),((s*.829,4.813,2.204),.020,.018)],
               6,('oxblood','copper','gold','fire'),'Tail_4',tri=True)
        f.poly([(0,4.201,1.79),(s*.414,4.551,1.975),(s*.62,4.912,2.115),(0,4.951,1.973)],
               'warm' if s>0 else 'rust','Tail_4')
    crystal(f,(0,-1.43,3.88),(.194,.160,.927),('horn','gold','lava','fire'),'Crown')
    for i,y in enumerate([.68,.265,-.188,-.617]):
        b='Spine' if i<2 else 'Chest'
        crystal(f,(0,y,2.91),(.212,.170,.64+i*.047),('rust','warm','gold','fire'),b)


def glups_apex(f,h):
    build_glups(f,h,True,apex=True)
    # A larger, open crown and twin little gel moons keep the silly face visible.
    for side,s in [('L',1),('R',-1)]:
        L='Lobe.'+side; H='Hand.'+side; F='Fin.'+side; B='Bubble.'+side
        f.tube([((s*.988,.291,2.24),.351,.318,F),
                ((s*1.322,.65,2.605),.415,.325,F),
                ((s*1.621,.89,3.037),.270,.259,weight(F,B,.49)),
                ((s*1.89,1.12,3.603),.163,.125,B),
                ((s*1.60,1.19,3.886),.079,.090,B)],
               8,('teal','mint_dark','jade','cyan','lime'),F,tri=True)
        f.orb((s*1.633,.814,3.856),(.425,.352,.434),10,
              ('cyan','mint','soul','teal','arc'),B,pi/10,5)
        for i,(x,z,scale) in enumerate([(1.82,3.295,.13),(2.28,2.955,.194),(2.43,3.52,.076)]):
            f.orb((s*x,.748+.15*i,z),(scale,scale*.741,scale*1.073),7,
                  ('mint','cyan','arc','lime'),B,pi/7,3)
        # These are connected lobes, not mechanically independent minions.
        f.tube([((s*1.277,-.26,1.401),.29,.266,weight('Puddle',L,.58)),
                ((s*1.94,-.16,1.551),.297,.305,L),
                ((s*2.26,-.155,1.725),.255,.256,weight(L,H,.53)),
                ((s*2.39,-.236,1.95),.178,.167,H),
                ((s*2.27,-.293,2.097),.042,.042,H)],
               8,('teal','jade','mint','cyan','mint_dark'),L,tri=True)
        f.orb((s*1.532,-.718,2.286),(.153,.119,.160),7,('jade','mint','cyan'),'Core',pi/7,3)
        f.orb((s*.854,.917,2.867),(.130,.100,.159),7,('mint','cyan','lime'),F,pi/7,3)
    crown='Crown'
    y=.116
    for i in range(9):
        a=2*pi*i/9;b=a+.52
        p0=(cos(a)*.55,y+sin(a)*.49,3.583);p1=(cos(a)*.70,y+sin(a)*.59,3.724)
        p2=(cos(b)*.70,y+sin(b)*.59,3.724);p3=(cos(b)*.55,y+sin(b)*.49,3.583)
        peak=(cos(a+.26)*.862,y+sin(a+.26)*.64,4.22+(i%2)*.11)
        f.poly([p0,p1,p2,p3],('old_gold','gold','electrum')[i%3],crown)
        f.poly([p1,peak,p2],('mint_dark','electrum','gold')[i%3],crown)
        contour(f,[p0,p1,peak],'gold',crown,.038)
        f.orb(peak,(.105,.094,.119),6,('lime','cyan','soul'),crown,segments=3)
    segmented_ring(f,(0,y+.04,3.941),1.089,.449,7,('cyan','arc','mint_dark'),crown,.65,.050)
    f.wedgegem((0,-.583,3.812),(.186,.230),.069,('lime','cyan','soul'),'gold',crown)
    f.orb((0,.179,4.478),(.195,.178,.233),8,('mint','soul','cyan','jade'),crown,pi/8)


ALTERNATE_APEX={'gromm':gromm_apex,'zevron':zevron_apex,'drakar':drakar_apex,'glups':glups_apex}
