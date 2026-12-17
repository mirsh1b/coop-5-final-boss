"""The Boss Forge, original character models specified as bespoke faceted solids."""
from math import pi, sin, cos
from mathutils import Vector
from forge_geometry import Forge, mat, mix, weight


SWATCHES={
 'ash':('241823',.43,.56,0),'iron':('484053',.55,.43,0),'edge':('74607b',.55,.46,0),
 'shadow':('130f21',.18,.83,0),'dark':('1c1b33',.26,.68,0),'stitch':('49273d',.13,.79,0),
 'oxblood':('651c2a',.38,.65,0),'rust':('a94438',.48,.49,0),'warm':('c46742',.40,.50,0),
 'copper':('e08c58',.56,.42,0),'brown':('622f38',.12,.78,0),'lava':('ff6b24',.03,.42,1.25),
 'ember':('ffa445',.06,.36,1.30),'fire':('fff091',.06,.37,1.8),'slag':('49243a',.35,.59,0),
 'cape':('8f2e46',.03,.88,0),'cape_edge':('c95c5e',.08,.71,0),'horn':('b99079',.13,.75,0),
 'horn_light':('edc5a1',.12,.63,0),'obsidian':('292441',.45,.51,0),'plum':('50345f',.32,.69,0),
 'violet':('735078',.18,.63,0),'bruise':('926e98',.22,.68,0),'soft_black':('180f29',.04,.82,0),
 'teal':('184f54',.38,.51,0),'jade':('398d83',.34,.55,0),'mint':('86eab6',.08,.48,1.18),
 'soul':('bdfcc4',.09,.38,1.70),'mint_dark':('4cb997',.26,.51,.40),'gold':('d6a674',.59,.45,0),
 'old_gold':('946058',.45,.55,0),'ivory':('ead9b6',.08,.72,0),'ivory_low':('ab999a',.09,.78,0),
 'stone':('525975',.22,.82,0),'stone_lit':('8489a6',.22,.76,0),'stone_dark':('313953',.20,.85,0),
 'clay':('977155',.12,.81,0),'sand':('deb279',.21,.71,0),'amber':('ffbc67',.09,.46,1.14),
 'storm':('3f4181',.36,.51,0),'lit_storm':('6168bf',.38,.46,0),'cyan':('54c8f1',.07,.38,.75),
 'arc':('b1f4ff',.05,.29,1.68),'electrum':('e9c57b',.51,.45,0),'lime':('c0f267',.08,.47,.82),
 'sap':('5cc97b',.11,.52,0),'deep_sap':('267a69',.23,.52,0)
}


def sculpt_palette():return [mat(key,*spec) for key,spec in SWATCHES.items()]


def mirror_poly(points,sign):
    return [(sign*p[0],p[1],*p[2:]) for p in points]


def contour(f, points, kind, bone, r=.035):
    f.streak(points,[r*.67]+[r]*(len(points)-2)+[r*.72],kind,bone,5)


def pauldrons(f,h,side,plate_slot,trim,accent,width=1.0):
    sign=1 if side=='L' else -1
    mid=h.head('UpperArm.'+side);x=abs(mid.x)
    plate='Clavicle.'+side
    # Each plate has an undercut edge and its own bevel-light facets.
    f.torso([(3.23,sign*(x+.12*width),.04,.45*width,.48),
             (3.47,sign*(x+.19*width),.03,.68*width,.60),
             (3.77,sign*(x+.16*width),.06,.69*width,.58),
             (4.04,sign*(x+.10*width),.14,.47*width,.49),
             (4.15,sign*(x+.015*width),.19,.22*width,.32)],8,plate_slot,plate,pi/8,trim,True)
    poly=[(x-.43*width,3.60),(x-.28*width,3.97),(x+.10*width,4.14),(x+.54*width,3.98),
          (x+.78*width,3.62),(x+.39*width,3.34),(x+.10*width,3.48)]
    f.plate(mirror_poly(poly,sign),-.49,.14,plate_slot,plate,.145,.08,trim)
    poly=[(x-.20*width,3.72),(x+.08*width,3.97),(x+.54*width,3.79),(x+.26*width,3.55)]
    f.plate(mirror_poly(poly,sign),-.585,.07,accent,plate,.25,.025,trim)
    # Rim follows the armor on both camera-facing surfaces.
    contour(f,[(sign*(x-.35*width),.43,3.65),(sign*(x+.06*width),.64,3.87),
               (sign*(x+.56*width),.55,3.67)],trim,plate,.046)


def boot(f,h,side,palette,sole_color,trim,orb_size=1.00, cloth=False):
    s=1 if side=='L' else -1
    a=h.head('Foot.'+side);x=a.x
    # Wide faceted front is clearly readable in the isometric and chase views.
    rx=.36*orb_size
    f.torso([(0.005,x,-.238,rx*.83,.55),(0.075,x,-.265,rx,.60),(0.19,x,-.266,rx,.61),
             (0.35,x,-.19,rx*.966,.546),(0.61,x,.012,rx*.71,.35)],
            8,palette,'Foot.'+side,pi/8,sole_color,True)
    f.torso([(0.012,x,-.24,rx*.84,.56),(0.075,x,-.26,rx*1.03,.61),(0.112,x,-.26,rx*1.03,.61)],
            8,sole_color,'Foot.'+side,pi/8)
    outline=[(x-rx*.69,.45),(x+rx*.62,.45),(x+rx*.94,.30),(x+rx*.73,.17),
             (x-rx*.80,.17),(x-rx*.96,.30)]
    f.plate(outline,-.735,.12,palette,'Foot.'+side,.13,.02,trim)
    if not cloth:
        contour(f,[(x-rx*.78,-.64,.32),(x-rx*.12,-.79,.32),(x+rx*.70,-.71,.31)],trim,'Foot.'+side,.026)


def finger_armor(f,h,side,palette,trim,sharp=False):
    sign=1 if side=='L' else -1
    b='Hand.'+side;hand=h.head(b);tail=h.tail(b)
    middle=mix(hand,tail,.70)
    f.orb(middle,(.27,.205,.20),8,palette,b,pi/8,5)
    for j,delta in enumerate((-.13,-.045,.047,.136)):
        body=middle+Vector((sign*.135,delta,-.04))
        tip=body+Vector((sign*(.15-j*.013),.022,-.14))
        f.limb(body,tip,.068 if sharp else .091,.031 if sharp else .068,trim,b,6)
    palm=middle+Vector((sign*.01,-.147,.112))
    f.limb(palm,palm+Vector((sign*.12,-.03,-.12)),.09,.061,palette,b,6)


def cloth_panel(f,rows,bone0,bone1,slot,edge,thickness=.043,dark=None):
    """Tapering, lightly weighted cloth with back face and colored bottom hem.

    Each row is left,center,right absolute positions, so design can fold and
    make the hem triangular instead of adding a rectangular drape primitive.
    """
    n=len(rows);front=[];back=[]
    for j,points in enumerate(rows):
        w=weight(bone0,bone1,min(1,max(0,(j-1)/(n-2))))
        front.append([f.vert(p,w) for p in points]);back.append([f.vert((p[0],p[1]+thickness,p[2]),w) for p in points])
    for j in range(n-1):
        for k in range(2):
            a,b=front[j],front[j+1];aa,bb=back[j],back[j+1]
            f.face((a[k],a[k+1],b[k+1]),f.palette(slot,k,j));f.face((a[k],b[k+1],b[k]),f.palette(slot,k+1,j))
            f.face((aa[k],bb[k],bb[k+1],aa[k+1]),dark or f.palette(slot,k,j+1))
        f.face((front[j][0],front[j+1][0],back[j+1][0],back[j][0]),edge)
        f.face((front[j][-1],back[j][-1],back[j+1][-1],front[j+1][-1]),edge)
    for k in range(2):
        f.face((front[-1][k],front[-1][k+1],back[-1][k+1],back[-1][k]),edge)
        f.face((front[0][k+1],front[0][k],back[0][k],back[0][k+1]),edge)


def vulkan_arm(f,h,side,evolved):
    sign=1 if side=='L' else -1
    u='UpperArm.'+side;l='Forearm.'+side;j='Hand.'+side
    a=h.head(u);b=h.tail(u);c=h.tail(l)
    f.limb(a,b,.41,.29,('oxblood','ash','oxblood','slag'),u,9,.84,True)
    f.limb(b,c,.35,.254,('iron','ash','iron','rust'),l,8,.84,True)
    f.orb(b,(.34,.32,.31),7,('ash','rust','copper'),l,pi/7)
    for t,thick in ((.32,.385),(.72,.315),(.92,.257)):
        p=mix(b,c,t);q=mix(b,c,min(.994,t+.14))
        f.tube([(p,thick,thick*.79),(q,thick*.93,thick*.72)],8,'copper' if t!=.72 else 'rust',l,pi/8)
    center=mix(b,c,.43);center.y-=.257
    f.wedgegem(center,(.128,.195),.075,'lava' if evolved else 'copper','ash',l)
    finger_armor(f,h,side,('iron','ash','rust'),'copper')


def vulkan_leg(f,h,side,evolved):
    sign=1 if side=='L' else -1;t='Thigh.'+side;n='Shin.'+side
    a=h.head(t);b=h.tail(t);c=h.tail(n);x=b.x
    f.limb(a,b,.43,.397,('oxblood','slag','ash','ash'),t,9,.86,True)
    f.limb(b,c,.345,.232,('ash','iron','slag','iron'),n,8,.85,True)
    f.orb((x,-.25,b.z+.03),(.447,.253,.32),7,('ash','rust','iron'),n,pi/7)
    f.plate([(x-.27,1.42),(x+.18,1.43),(x+.35,1.23),(x+.15,1.09),(x-.23,1.17)],
            -.437,.10,('iron','rust','ash'),n,.17,.066,'copper')
    f.wedgegem((x,-.539,1.259),(.093,.124),.033,'lava' if evolved else 'warm','iron',n)
    outline=[(x-.265,1.04),(x+.258,1.07),(x+.24,.68),(x+.164,.39),(x-.163,.38),(x-.245,.66)]
    f.plate(outline,-.27,.115,('iron','ash','rust','iron'),n,.165,.06,'copper')
    contour(f,[(x-sign*.12,-.392,.42),(x-sign*.04,-.437,.62),(x+sign*.072,-.425,.88)],'lava' if evolved else 'warm',n,.022)
    boot(f,h,side,('ash','iron','rust'),'shadow','copper',1.12)


def vulkan_blade(f,h,evolved):
    # An intentionally fantastical flame-spire prop, integrated with the hand skin.
    bone='Hand.R';w=h.head(bone);x=w.x-.02;y=w.y-.13;z=w.z+.06
    reach=1.24 if evolved else 1.0
    blade=[(-.23,.38),(-.51,.84),(-.37,1.39),(-.43,1.80),(-.22,2.15),(-.286,2.70),
           (-.08,3.34),(.18,2.93),(.38,2.82),(.26,2.12),(.435,1.70),(.30,1.33),(.47,.92),(.24,.41)]
    f.plate([(x+u*reach,z+v*reach) for u,v in blade],y,.205,('iron','rust','ash','warm','slag'),bone,.12,.103,'copper')
    points=[(x-.085,y-.182,z+.45*reach),(x+.05,y-.205,z+1.00*reach),(x-.06,y-.207,z+1.34*reach),
            (x+.10,y-.207,z+1.68*reach),(x+.035,y-.202,z+2.12*reach),(x-.095,y-.195,z+2.54*reach),
            (x-.04,y-.163,z+3.11*reach)]
    f.streak(points,[.103,.127,.10,.086,.072,.07,.022],('ember','lava','fire'),bone,6)
    f.streak([(p[0],y+.214,p[2]) for p in points],[.056,.090,.070,.061,.047,.043,.014],('lava','ember'),bone,5)
    f.limb((x,y,z-.66),(x,y,z+.39),.118,.105,('brown','ash','oxblood'),bone,8,.92)
    f.orb((x,y,z-.74),(.22,.18,.19),7,('iron','copper','lava'),bone,pi/7)
    for sign in (-1,1):
        f.tube([((x,y,z+.38),.225,.159),((x+sign*.38,y,z+.29),.246,.163),
                ((x+sign*.63,y,z+.40),.176,.127),((x+sign*.78,y-.07,z+.67),.026,.035)],6,('ash','iron','copper'),bone,tri=True)
    f.wedgegem((x,y-.237,z+.365),(.186,.212),.092,('ember','lava','fire'),'copper',bone)
    if evolved:
        for sign in (-1,1):
            f.tube([((x+sign*.35,y,z+1.3),.13,.073),((x+sign*.53,y,z+1.65),.162,.095),
                    ((x+sign*.75,y,z+2.38),.018,.030)],6,('lava','ember','copper'),bone,tri=True)


def vulkan_wings(f,h):
    for side,sign in [('L',1),('R',-1)]:
        j='Wing.'+side;j2='WingTip.'+side
        p0=(sign*.59,.57,3.63);p1=(sign*1.41,.62,4.16);p2=(sign*2.02,.79,4.74)
        end=(sign*3.13,1.10,5.23);q2=(sign*2.95,.98,4.66);q3=(sign*2.91,1.22,3.77)
        q4=(sign*2.24,1.18,3.95);q5=(sign*1.89,1.21,3.24);q6=(sign*1.40,.97,3.61);q7=(sign*.74,.83,3.01)
        p=[p0,p1,p2,end,q2,q3,q4,q5,q6,q7]
        vis=[j,weight(j,j2,.35),weight(j,j2,.68),j2,j2,j2,weight(j,j2,.62),weight(j,j2,.53),j,j]
        for ids,color in [((0,1,8),'slag'),((0,8,9),'ash'),((1,2,6),'oxblood'),((1,6,8),'rust'),
                          ((2,3,4),'lava'),((2,4,6),'warm'),((4,5,6),'rust'),((6,7,8),'oxblood')]:
            f.poly([p[i] for i in ids],color,[vis[i] for i in ids])
        f.tube([(p0,.152,.122,j),(p1,.143,.12,vis[1]),(p2,.118,.088,vis[2]),(end,.028,.029,j2)],
               7,('iron','ash','copper'),j,tri=True)
        for ia,ib,ic in [(1,6,5),(1,8,7),(0,8,9)]:
            # Struts share the surface's skin weights so they remain joined
            # during a strong flap instead of floating off the membrane.
            f.tube([(p[ia],.024,.025,vis[ia]),(p[ib],.046,.042,vis[ib]),
                    (p[ic],.019,.020,vis[ic])],6,('ember','copper','warm'),j,tri=True)
        f.tube([(p2,.058,.056,vis[2]),(q2,.055,.050,j2),(q3,.024,.023,j2)],6,'lava',j,tri=True)


def build_vulkan(f,h,evolved=False,apex=False):
    armor=('ash','iron','slag','iron','rust'); skin=('oxblood','rust','brown','oxblood')
    f.torso([(2.06,0,.035,.67,.455),(2.27,0,.045,.83,.49),(2.55,0,.013,.76,.50),(2.75,0,-.015,.71,.49)],
            10,skin,'Pelvis',pi/10,tri=True)
    f.torso([(2.49,0,.015,.67,.49,'Pelvis'),(2.83,0,-.024,.76,.515,'Spine'),
             (3.13,0,-.027,.93,.60,'Spine'),(3.43,0,.046,1.13,.63,'Chest'),
             (3.66,0,.072,1.13,.62,'Chest'),(3.82,0,.090,.91,.53,'Chest'),(3.95,0,.035,.55,.40,'Chest')],
            10,armor,'Spine',pi/10,tri=True)
    for side,sign in [('L',1),('R',-1)]:
        vulkan_leg(f,h,side,evolved);vulkan_arm(f,h,side,evolved)
        pauldrons(f,h,side,('iron','ash','oxblood','slag'),'copper','lava' if evolved else 'rust',1.15)
        f.plate(mirror_poly([(.025,3.36),(.24,3.78),(.68,3.85),(.986,3.64),(.88,3.29),(.39,3.095)],sign),
                -.525,.19,armor,'Chest',.121,.121,'copper')
        f.plate(mirror_poly([(.122,3.18),(.54,3.30),(.68,3.18),(.48,2.921),(.17,2.96)],sign),
                -.521,.118,('ash','iron','rust'),'Spine',.14,.065,'warm')
        f.plate(mirror_poly([(.05,2.68),(.32,2.82),(.72,2.73),(.72,2.52),(.37,2.38),(.085,2.44)],sign),
                -.447,.128,('iron','oxblood','ash'),'Pelvis',.12,.027,'copper')
        f.plate(mirror_poly([(.35,2.37),(.78,2.51),(.98,2.25),(.76,1.96),(.38,1.92),(.32,2.16)],sign),
                -.395,.17,('ash','iron','rust','ash'),'Flap.'+side,.14,.075,'copper')
        contour(f,[(sign*.27,-.728,3.213),(sign*.48,-.718,3.376),(sign*.67,-.690,3.408),
                   (sign*.90,-.615,3.61)],'lava' if evolved else 'ember','Chest',.046 if evolved else .026)
        contour(f,[(sign*.63,.555,3.64),(sign*.49,.65,3.42),(sign*.31,.59,3.31)],'lava' if evolved else 'warm','Chest',.046)
        rows=[[(sign*.04,.51,3.44),(sign*.43,.612,3.43),(sign*.76,.45,3.38)],
              [(sign*.03,.71,2.93),(sign*.49,.71,2.96),(sign*.97,.58,2.87)],
              [(sign*.065,.851,2.34),(sign*.56,.90,2.36),(sign*.88,.79,2.24)],
              [(sign*.135,1.035,1.58),(sign*.52,1.08,1.51),(sign*.71,.97,1.63)],
              [(sign*.16,1.139,1.18),(sign*.43,1.21,1.05 if evolved else 1.32),(sign*.63,1.18,1.38)]]
        cloth_panel(f,rows,'Cloth.'+side,'ClothTip.'+side,('cape','oxblood','cape','slag'),'cape_edge',.063,'oxblood')
        f.tube([((sign*.10,.753,2.88),.019,.022,'Cloth.'+side),((sign*.40,.924,2.42),.039,.033,weight('Cloth.'+side,'ClothTip.'+side,.33)),
                ((sign*.16,1.051,1.96),.032,.032,weight('Cloth.'+side,'ClothTip.'+side,.58)),
                ((sign*.45,1.18,1.46),.028,.027,weight('Cloth.'+side,'ClothTip.'+side,.86))],5,
               ('copper','cape_edge','lava') if evolved else ('warm','cape_edge','rust'),'Cloth.'+side)
        contour(f,[(sign*.42,.43,3.72),(sign*.25,.53,3.52),(sign*.10,.61,3.44)],'copper','Chest',.065)
    f.wedgegem((0,-.76,3.56),(.194,.258),.088,('fire','ember','lava'),'copper','Chest')
    f.wedgegem((0,-.661,2.54),(.20,.198),.100,('ember','lava','rust'),'copper','Pelvis')
    f.plate([(-.235,2.29),(0,2.37),(.235,2.29),(.18,1.89),(0,1.71),(-.18,1.89)],
            -.574,.128,('ash','rust','iron'),'Pelvis',.14,.038,'copper')
    f.torso([(3.89,0,0,.425,.40),(4.13,0,-.035,.37,.365),(4.26,0,-.056,.32,.32)],8,skin,'Neck')
    f.torso([(4.01,0,-.09,.30,.31),(4.16,0,-.14,.47,.43),(4.36,0,-.098,.53,.48),
             (4.64,0,-.036,.49,.40),(4.82,0,.046,.32,.30),(4.91,0,.106,.15,.16)],8,armor,'Head',pi/8,tri=True)
    f.plate([(-.45,4.41),(-.31,4.58),(.00,4.67),(.31,4.58),(.45,4.41),(.35,4.18),
             (0,4.035),(-.35,4.18)],-.412,.13,('iron','ash','rust','ash'),'Head',.13,.115,'rust')
    f.plate([(-.404,4.48),(-.264,4.62),(0,4.525),(.263,4.62),(.404,4.48),(.26,4.40),(0,4.466),(-.26,4.40)],
            -.583,.075,('ash','iron','warm'),'Head',.12,.045,'copper')
    for sign in (-1,1):
        f.plate(mirror_poly([(.070,4.462),(.350,4.51),(.292,4.374),(.134,4.383)],sign),
                -.642,.031,'shadow','Head',.07,.006,'ash')
        f.plate(mirror_poly([(.101,4.432),(.302,4.473),(.254,4.401),(.128,4.393)],sign),
                -.678,.027,('ember','fire','lava'),'Head',.12,.007,'lava')
        f.orb((sign*.45,-.033,4.355),(.195,.25,.254),7,('oxblood','iron','warm'),'Head')
        f.tube([((sign*.345,.058,4.535),.258,.278),((sign*.521,.11,4.71),.235,.231),
                ((sign*.730,.14,4.771),.203,.183),((sign*.942,.097,4.850),.150,.133),
                ((sign*1.036,.03,5.024),.105,.084),((sign*1.026,-.025,5.213),.065,.043),
                ((sign*.963,-.134,5.377 if evolved else 5.237),.018,.019)],7,
               ('ash','slag','horn','warm','horn_light'),'Head',pi/7,tri=True)
        for shift in (0,.084,.175):
            contour(f,[(sign*(.12+shift),-.626,4.15),(sign*(.158+shift),-.654,4.259)],'warm','Head',.020)
    f.wedgegem((0,-.581,4.745),(.117,.19),.055,('lava','ember','fire'),'copper','Head')
    if evolved and not apex:vulkan_wings(f,h)
    vulkan_blade(f,h,evolved)


def mortis_staff(f,h,evolved):
    b='Hand.R';w=h.head(b);x=w.x-.035;y=w.y-.18;z=w.z+.065
    top=2.68 if evolved else 2.25
    f.tube([((x,y,z-2.28),.113,.098),((x-.11,y,z-1.79),.129,.092),
            ((x,y,z-.55),.104,.101),((x,y,z+.58),.095,.090),
            ((x+.025,y,z+1.51),.133,.124),((x-.02,y,z+top-.49),.116,.107)],8,
           ('obsidian','teal','gold','plum'),b,pi/8,tri=True)
    for side in (-1,1):
        f.tube([((x,y,z+top-.58),.207,.198),((x+side*.38,y,z+top-.30),.197,.176),
                ((x+side*.57,y+.02,z+top+.03),.162,.139),((x+side*.51,y+.045,z+top+.37),.118,.105),
                ((x+side*.29,y+.015,z+top+.53),.025,.030)],7,
               ('gold','old_gold','ivory','jade'),b,tri=True)
    f.orb((x,y,z+top+.02),(.292,.252,.437),8,('mint','mint_dark','soul','jade'),b,pi/8,5)
    f.wedgegem((x,y-.26,z+top+.01),(.135,.256),.053,('soul','mint'),'jade',b)
    for zz,r in ((z-1.75,.165),(z-.61,.141),(z+.44,.132),(z+top-.56,.218)):
        f.torso([(zz-.065,x,y,r,.133),(zz+.082,x,y,r*1.11,.15),(zz+.13,x,y,r*.82,.107)],8,('gold','teal'),b,pi/8)
    f.tube([((x,y,z-2.35),.107,.11),((x,y,z-2.44),.13,.12),((x,y,z-2.61),.038,.043)],7,('ivory','gold','jade'),b)
    if evolved:
        for sign in (-1,1):
            f.tube([((x+sign*.19,y,z+top-.13),.138,.114),((x+sign*.62,y-.045,z+top+.28),.099,.082),
                    ((x+sign*.71,y-.064,z+top+.70),.027,.026)],7,('mint_dark','mint','soul'),b)


def mortis_arm(f,h,side):
    sign=1 if side=='L' else -1;a='UpperArm.'+side;l='Forearm.'+side
    p,q,r=h.head(a),h.tail(a),h.tail(l)
    f.limb(p,q,.28,.185,('obsidian','plum','violet','dark'),a,8,.91,True)
    f.tube([(mix(p,q,.23),.269,.259),(mix(p,q,.40),.251,.233)],8,('jade','gold','teal'),a)
    f.limb(q,r,.195,.144,('ivory','ivory_low','ivory','gold'),l,8,.86)
    p1=mix(q,r,.33)+Vector((sign*.093,-.103,.025));p2=mix(q,r,.83)+Vector((sign*.072,-.082,.05))
    f.limb(p1,p2,.092,.078,('ivory_low','ivory'),l,7,.82)
    shell=mix(q,r,.26)
    f.tube([(shell,.239,.233),(mix(q,r,.54),.222,.209),(mix(q,r,.59),.125,.12)],7,
           ('violet','obsidian','gold'),l,pi/7,tri=True)
    p1=(r.x,r.y-.1,r.z)
    f.wedgegem(p1,(.148,.134),.069,'mint','gold',l)
    finger_armor(f,h,side,('ivory','ivory_low','gold'),'ivory',True)


def mortis_extra_arms(f,h):
    for side in ('L','R'):
        sign=1 if side=='L' else -1
        a='SpectralArm.'+side;fa='SpectralForearm.'+side;ha='SpectralHand.'+side
        socket=h.head(a);elbow=h.tail(a);palm=h.tail(fa)
        f.orb(socket,(.38,.33,.32),7,('jade','soul','mint_dark'),a,pi/7)
        f.limb(socket,elbow,.194,.153,('jade','mint_dark','mint','teal'),a,7,.68,True)
        f.limb(elbow,palm,.155,.125,('mint','mint_dark','soul'),fa,7,.75,True)
        f.orb(palm,(.183,.17,.132),7,('mint','jade','soul'),ha,pi/7)
        for k in range(4):
            p=palm+Vector((sign*.108,-.105+k*.062,0));q=p+Vector((sign*(.175-k*.014),-.07,-.12));r=q+Vector((sign*.07,-.072,-.085))
            f.streak([p,q,r],[.063,.046,.016],('mint_dark','soul','mint'),ha,5)


def build_mortis(f,h,evolved=False,apex=False):
    cloth=('obsidian','plum','violet','plum','dark')
    f.torso([(2.04,0,.018,.52,.365),(2.25,0,.025,.672,.414),(2.57,0,.015,.54,.387),
             (2.72,0,-.027,.50,.379)],10,cloth,'Pelvis',pi/10,tri=True)
    f.torso([(2.52,0,.01,.48,.386,'Pelvis'),(2.81,0,-.021,.56,.414,'Spine'),
             (3.13,0,-.013,.65,.45,'Spine'),(3.42,0,.033,.815,.527,'Chest'),
             (3.72,0,.08,.79,.452,'Chest'),(3.86,0,.076,.47,.384,'Chest')],
            10,cloth,'Chest',pi/10,tri=True)
    for side,sign in [('L',1),('R',-1)]:
        mortis_arm(f,h,side);t='Thigh.'+side;n='Shin.'+side
        a=h.head(t);b=h.tail(t);c=h.tail(n)
        f.limb(a,b,.305,.24,('obsidian','plum','dark','violet'),t,8,.89,True)
        f.limb(b,c,.218,.135,('obsidian','dark','ivory_low'),n,7,.85,True)
        f.orb(b,(.263,.221,.237),7,('gold','plum','ivory'),n,pi/7)
        x=b.x
        f.plate([(x-.147,1.35),(x+.126,1.365),(x+.209,1.17),(x+.097,.81),(x-.134,.72),(x-.213,1.06)],
                -.225,.105,('teal','gold','plum','violet'),n,.14,.047,'gold')
        boot(f,h,side,('obsidian','plum','dark'),'shadow','gold',.80,True)
        f.wedgegem((x,-.765,.278),(.13,.14),.034,'mint_dark','gold','Foot.'+side)
        # Crescent collar and rib-like sculpted heraldry, not anatomy.
        outline=[(.353,3.55),(.484,3.85),(.779,4.02),(1.143,3.94),(1.335,3.70),(.912,3.45),(.654,3.54)]
        f.plate(mirror_poly(outline,sign),-.33,.195,('teal','jade','plum','obsidian'),
                'Clavicle.'+side,.15,.081,'gold')
        f.plate(mirror_poly([(.307,3.755),(.445,4.088),(.673,4.51),(.930,4.34),(.918,4.049),(.684,3.83)],sign),
                .10,.156,('obsidian','plum','jade'),'Chest',.19,.096,'old_gold',outward=-1)
        f.tube([((sign*.815,.25,3.68),.255,.186),((sign*1.03,.29,3.85),.213,.149),
                ((sign*1.306,.32,3.899),.129,.098),((sign*1.45,.28,4.07),.024,.027)],
               7,('gold','ivory_low','ivory','teal'),'Clavicle.'+side,tri=True)
        f.plate(mirror_poly([(.102,3.225),(.30,3.47),(.676,3.663),(.744,3.44),(.573,3.142),(.26,3.034)],sign),
                -.414,.108,('obsidian','jade','teal','plum'),'Chest',.16,.062,'old_gold')
        for i in range(3):
            z=3.56-i*.173
            f.tube([((sign*.167,-.571,z+.052),.037,.028),((sign*(.38-i*.035),-.599,z-.012),.077,.05),
                    ((sign*(.583-i*.044),-.525,z-.126),.039,.033)],6,('ivory','gold','ivory_low'),'Chest')
        # Open robes leave both articulated feet and knee silhouettes exposed.
        rows=[[(sign*.09,-.351,2.51),(sign*.395,-.429,2.58),(sign*.655,-.30,2.49)],
              [(sign*.17,-.49,2.11),(sign*.49,-.50,2.15),(sign*.785,-.329,2.17)],
              [(sign*.24,-.44,1.65),(sign*.59,-.40,1.64),(sign*.826,-.257,1.71)],
              [(sign*.335,-.324,1.22),(sign*.64,-.338,1.16),(sign*.826,-.221,1.22)],
              [(sign*.390,-.298,.70),(sign*.70,-.274,.66),(sign*.783,-.202,.85)]]
        cloth_panel(f,rows,'Flap.'+side,'Thigh.'+side,('violet','plum','obsidian','violet'),'gold',.059,'obsidian')
        contour(f,[(sign*.23,-.471,2.17),(sign*.61,-.484,2.06),(sign*.65,-.429,1.84)],'gold','Flap.'+side,.021)
        backs=[[(sign*.015,.52,3.74),(sign*.51,.469,3.74),(sign*.895,.329,3.668)],
               [(sign*.02,.791,3.096),(sign*.63,.702,3.041),(sign*1.039,.584,3.14)],
               [(sign*.03,.906,2.49),(sign*.735,.875,2.45),(sign*1.223,.684,2.48)],
               [(sign*.05,1.058,1.69),(sign*.837,1.012,1.65),(sign*1.259,.809,1.72)],
               [(sign*.03,1.262,.66),(sign*.768,1.194,.51 if sign>0 else .68),(sign*1.078,.976,.91)]]
        cloth_panel(f,backs,'Cloth.'+side,'ClothTip.'+side,('obsidian','plum','violet','dark'),
                    'gold' if evolved else 'teal',.055,'dark')
        f.tube([((sign*.105,.746,3.25),.016,.016,'Cloth.'+side),
                ((sign*.40,.919,2.58),.025,.023,weight('Cloth.'+side,'ClothTip.'+side,.43)),
                ((sign*.70,1.013,1.94),.033,.028,weight('Cloth.'+side,'ClothTip.'+side,.68)),
                ((sign*.51,1.162,1.45),.028,.028,weight('Cloth.'+side,'ClothTip.'+side,.80)),
                ((sign*.24,1.282,1.08),.012,.013,'ClothTip.'+side)],5,
               ('gold','mint_dark','jade') if evolved else ('old_gold','gold','teal'),'Cloth.'+side)
        contour(f,[(sign*.165,.484,3.58),(sign*.24,.565,3.55),(sign*.37,.508,3.45)],'jade','Chest',.049)
    f.wedgegem((0,-.603,3.463),(.152,.201),.066,('mint','jade','soul'),'gold','Chest')
    f.wedgegem((0,-.523,2.519),(.156,.145),.064,('gold','mint_dark','soul'),'teal','Pelvis')
    # Royal hood and relief faceplate, with unmistakable bright but friendly eyes.
    f.torso([(4.095,0,-.037,.257,.318),(4.234,0,.076,.435,.42),
             (4.488,0,.113,.486,.450),(4.735,0,.151,.453,.401),(4.945,0,.214,.282,.244),
             (5.095,0,.290,.081,.10)],9,('plum','obsidian','dark','violet'),'Head',pi/9,tri=True)
    f.plate([(-.357,4.55),(-.307,4.687),(-.149,4.767),(.156,4.767),(.305,4.657),(.362,4.51),
             (.283,4.357),(.166,4.221),(.141,4.131),(-.143,4.131),(-.186,4.242),(-.281,4.368)],
            -.334,.143,('ivory','ivory','ivory_low','ivory'),'Head',.12,.10,'ivory_low')
    for sign in (-1,1):
        f.plate(mirror_poly([(.068,4.550),(.158,4.607),(.283,4.579),(.327,4.505),(.277,4.431),(.124,4.411),(.070,4.464)],sign),
                -.489,.046,'soft_black','Head',.15,.012,'ivory_low')
        f.plate(mirror_poly([(.102,4.505),(.170,4.554),(.274,4.539),(.294,4.467),(.149,4.449)],sign),
                -.528,.024,('mint_dark','soul','mint'),'Head',.12,.006,'jade')
        contour(f,[(sign*.328,-.383,4.65),(sign*.379,-.402,4.51),(sign*.304,-.426,4.295)],'gold','Head',.031)
    f.plate([(-.051,4.391),(0,4.467),(.063,4.392),(.035,4.345),(-.044,4.345)],-.517,.04,
            'soft_black','Head',.10,.005,'ivory_low')
    contour(f,[(-.143,-.447,4.269),(-.073,-.505,4.238),(.078,-.506,4.235),(.141,-.442,4.270)],
            'plum','Head',.030)
    for i in range(5):
        x=(i-2)*.048
        f.plate([(x-.016,4.260),(x+.014,4.260),(x+.012,4.191),(x-.018,4.195)],-.51,.022,
                'ivory','Head',.10,.01,'ivory_low')
    contour(f,[(-.371,-.295,4.695),(-.250,-.345,4.801),(0,-.371,4.803),(.248,-.345,4.802),(.362,-.304,4.693)],
            'gold','Head',.057)
    if evolved:
        if not apex:
            # A detached crown follows the head but has independent orbit/float keys.
            for i in range(8):
                theta=i*pi/4;theta2=(i+1)*pi/4;r=.48
                a=(cos(theta)*r,.064+sin(theta)*.414,5.24)
                b=(cos(theta2)*r,.064+sin(theta2)*.414,5.24)
                c=(cos(theta+pi/8)*r*1.16,.064+sin(theta+pi/8)*.48,5.65+(i%2)*.13)
                f.tube([(a,.06,.056),(mix(a,b,.52),.091,.074),(b,.062,.059)],6,
                       ('gold','jade','mint'),'Crown')
                f.poly([a,b,c],'ivory' if i%2 else 'gold','Crown')
                f.streak([mix(a,b,.50),c],[.077,.012],('soul','mint'),'Crown',5)
        mortis_extra_arms(f,h)
    else:
        f.wedgegem((0,-.473,4.803),(.103,.128),.051,('jade','mint','soul'),'gold','Head')
    mortis_staff(f,h,evolved)


MAIN={'vulkan':build_vulkan,'mortis':build_mortis}
