"""Original field service and herald costumes. They are art, not combat definitions."""
from math import cos, sin, tau

SPECIALISTS = ('banner', 'engineer')
FIELD_PAINT = {
    # fabric, light fabric, fittings, team cloth, fabric shadow, edge, glyph
    'banner': ('35283e','805567','c7a69c','c05d87','6d385d','f1c47b','fde0a1'),
    'engineer': ('363d4a','637079','ae9c80','b7773b','6d4a3f','e4c071','95e8df'),
}


def pennon_point(column, fraction):
    """Fold and swallowtail in the register of the right wrist, not the body."""
    return (-.789 - column*.134, -.144 + .070*sin(column*1.65) - .026*fraction,
            1.920 - .032*column + fraction * (-.277 + .045*column + (.095 if column==3 else 0)))


def add_pennon_bones(h):
    if h.key != 'banner':
        return
    h.add('Pennon',h.v(pennon_point(0,.40)),h.v(pennon_point(2,.40)),'Hand.R')
    h.add('PennonTip',h.v(pennon_point(2,.40)),h.v(pennon_point(4,.40)),'Pennon')


def herald_cloth(f,h):
    from forge_geometry import weight
    from legion_designs import curve, jewel
    r = 'Hand.R'; x,y,z = -.789,-.12,1.228
    # Weighted, double-sided opaque cloth. Five folded sections, with gold
    # piping and a repeated lozenge visible from the back as well as front.
    weights=[r,weight(r,'Pennon',.82),'Pennon',weight('Pennon','PennonTip',.79),'PennonTip']
    for i in range(4):
        for a,b,colors in [(0,.12,('trim','trim')),(.12,.47,('crest','crest_dark')),
                           (.47,.84,('crest_dark','crest')),(.84,1.,('trim','cloth_high'))]:
            p=[pennon_point(i,a),pennon_point(i+1,a),pennon_point(i+1,b),pennon_point(i,b)]
            f.poly([h.v(q) for q in p], colors[i%2], [weights[i],weights[i+1],weights[i+1],weights[i]])
    curve(f,h,[(x,y,z-.67),(x,y,z-.46),(x,y,z+.23),(x,y,z+.65),(x,y,z+.75)],
          [.026,.036,.027,.037,.023],('wood','trim','wood'),r,6)
    jewel(f,h,x,y-.016,z+.764,.055,.072,r)
    for dz in [-.45,.31,.635]:
        curve(f,h,[(x,y,z+dz),(x,y,z+dz+.033)],[.044,.044],'trim',r,7)


def mechanic_gear(f,h):
    from legion_designs import curve, jewel, plate, shell
    # Tall asymmetric roll of tools behind one shoulder; the defining read
    # is the broad brass arch of the pack, not small features on the face.
    shell(f,h,[(.915,.062,.197,.16,.10),(1.00,.067,.202,.215,.126),
               (1.19,.075,.209,.231,.13),(1.35,.065,.187,.191,.11)],
          7,('wood','cloth','metal','crest_dark'),'Chest')
    for s in (-1,1):
        curve(f,h,[(.064+s*.18,.241,1.04),(.064+s*.23,.237,1.26),
                   (.065+s*.163,.21,1.43),(.067+s*.083,.202,1.465)],
              [.036,.041,.039,.025],('trim','metal','metal'),'Chest',6)
    for i in range(2):
        x=.045+i*.119
        curve(f,h,[(x,.259,1.14),(x+.032,.263,1.37),(x+.052,.249,1.49+i*.084)],
              [.038,.036,.027],('void','metal','trim'),'Chest',5)
    for s in (-1,1):
        plate(f,h,[(s*.15,1.383),(s*.218,1.343),(s*.169,1.07),(s*.101,1.058)],
              -.165,.037,('wood','cloth_high'),'Chest','trim')
    # Right hand holds a compact oversize workshop mallet, not a staff.
    r='Hand.R'; x,y,z=-.789,-.12,1.228
    curve(f,h,[(x,y,z-.115),(x,y,z+.08),(x,y-.012,z+.245)],
          [.038,.031,.034],('wood','metal','wood'),r,6)
    curve(f,h,[(x-.13,y-.012,z+.276),(x-.102,y-.012,z+.276),
               (x+.058,y-.012,z+.276),(x+.123,y-.012,z+.292),(x+.190,y-.018,z+.342)],
          [.102,.087,.084,.057,.020],('metal','dark_metal','trim','metal'),r,6)
    jewel(f,h,x,y-.094,z+.278,.045,.045,r)


def costume(f,h):
    from legion_designs import boots, curve, jewel, plate, shell
    boots(f,h)
    herald = h.key=='banner'
    shell(f,h,[(.735,0,.013,.222,.145),(.854,0,.016,.239,.159),(.981,0,.013,.197,.135)],
          8,('cloth','cloth_high','cloth','crest_dark'),'Pelvis')
    shell(f,h,[(.938,0,.018,.191,.152),(1.105,0,.011,.252,.170),
               (1.316,0,.016,.298,.180),(1.422,0,.018,.180,.124)],8,
          ('crest_dark','cloth_high','crest','cloth') if herald else ('cloth_high','cloth','cloth_high','crest_dark'),'Chest')
    shell(f,h,[(.866,0,.009,.225,.161),(.943,0,.009,.222,.162)],8,('wood','trim','wood'),'Pelvis')
    jewel(f,h,0,-.17,.908,.049,.034,'Pelvis','trim')
    for side,s in [('L',1),('R',-1)]:
        upper,fore,hand='UpperArm.'+side,'Forearm.'+side,'Hand.'+side
        a,b,c=h.head(upper),h.head(fore),h.head(hand)
        f.limb(a,b,h.m(.094),h.m(.078),('cloth','cloth_high','crest_dark'),upper,6,.83)
        f.limb(b,c,h.m(.081),h.m(.061),('wood','metal','dark_metal'),fore,6,.88)
        f.orb(c,(h.m(.065),h.m(.065),h.m(.068)),6,('wood','face','cloth'),hand,segments=3)
        if herald:
            plate(f,h,[(s*.25,1.414),(s*.353,1.422),(s*.414,1.352),(s*.387,1.270),(s*.276,1.290)],
                  -.088,.105,('trim','metal','crest_dark'),upper,'trim')
            plate(f,h,[(s*.035,.91),(s*.235,.90),(s*.248,.62),(s*.166,.457),(s*.059,.539)],
                  -.141,.026,('crest','crest_dark','cloth_high'),'Flap.'+side,'trim')
        else:
            plate(f,h,[(s*.016,.94),(s*.207,.931),(s*.238,.624),(s*.176,.488),(s*.04,.509)],
                  -.162,.050,('wood','crest','wood'),'Flap.'+side,'crest_dark')
            shell(f,h,[(.768,s*.235,.014,.078,.073),(.839,s*.242,.018,.089,.084),
                       (.894,s*.235,.014,.082,.073)],5,('wood','metal','crest_dark'),'Pelvis')
    shell(f,h,[(1.431,0,-.002,.097,.097),(1.484,0,-.016,.134,.118),
               (1.646,0,-.007,.154,.139),(1.711,0,0,.121,.113)],8,
          ('wood','face','face','cloth_high'),'Head')
    if herald:
        # Broad officer's collar, gold baldric and a high double fan crest.
        shell(f,h,[(1.304,0,.005,.305,.184),(1.359,0,.015,.313,.203),
                   (1.414,0,.014,.176,.118)],8,('crest_dark','trim','crest'),'Chest')
        plate(f,h,[(-.23,1.345),(-.164,1.374),(.145,1.035),(.059,.997)],
              -.172,.028,('trim','cloth_high'),'Chest','trim')
        shell(f,h,[(1.59,0,0,.162,.148),(1.665,0,0,.197,.165),
                   (1.736,0,.018,.145,.116),(1.758,0,.024,.083,.086)],8,
              ('cloth','crest_dark','trim','metal'),'Head')
        for s in (-1,1):
            plate(f,h,[(s*.013,1.736),(s*.115,1.798),(s*.172,1.840),
                       (s*.145,1.748),(s*.092,1.707)],.011,.052,('crest','cloth_high','crest_dark'),'Head','trim')
        for s in (-1,1):
            curve(f,h,[(s*.017,-.15,1.596),(s*.097,-.124,1.602)],[.012,.011],'void','Head',4)
        jewel(f,h,0,-.167,1.654,.041,.045,'Head')
        herald_cloth(f,h)
    else:
        # A low copper hardhat, turquoise twin eyeglasses and a generous brim.
        shell(f,h,[(1.618,0,-.014,.226,.194),(1.641,0,-.014,.232,.199),
                   (1.664,0,.007,.155,.143),(1.749,0,.017,.127,.115),
                   (1.787,0,.022,.076,.064)],8,('crest','trim','metal','crest_dark'),'Head')
        for s in (-1,1):
            q=h.v((s*.083,-.144,1.588))
            f.orb(q,(h.m(.077),h.m(.031),h.m(.055)),7,('wood','trim','metal'),'Head',segments=3)
            f.orb(h.v((s*.083,-.168,1.590)),(h.m(.057),h.m(.019),h.m(.038)),6,('glyph','crest_dark','glyph'),'Head',segments=3)
        mechanic_gear(f,h)


def performance(h):
    from forge_actions import p
    if h.key=='banner':
        return [p(hip=(.014,.04,-.11),chest=(7,-2,-9),head=(2,0,8),
                  r=(-.354,-.14,1.16),l=(.13,-.30,1.17),ra=(-6,-12,6),la=(-15,7,5),lf=(-.10,0,1),rf=(.06,0,0),cape=2),
                p(hip=(.01,.028,-.085),chest=(-8,3,-18),head=(-2,0,16),
                  r=(-.42,-.075,1.455),l=(.21,-.292,1.33),ra=(-9,-18,6),la=(-6,13,-13),lf=(-.12,0,1),rf=(.09,0,0),cape=9),
                p(hip=(-.02,-.038,-.045),chest=(-11,-8,12),head=(-14,1,-9),
                  r=(-.34,-.215,1.68),l=(.52,-.216,1.40),ra=(-5,4,0),la=(-19,23,21),lf=(-.16,0,1),rf=(.12,0,0),cape=17)]
    # Brace the free hand against the work, draw the mallet high, then
    # follow the flying chips with a short, low strike and bent knees.
    return [p(hip=(0,.03,-.15),chest=(18,-3,8),head=(11,1,-4),r=(-.40,-.12,1.16),
              l=(.16,-.32,.985),ra=(8,-10,-14),la=(-21,13,-9),lf=(-.09,0,1),rf=(.08,0,0)),
            p(hip=(.009,.025,-.115),chest=(5,-6,16),head=(14,4,-10),r=(-.36,-.055,1.54),
              l=(.15,-.32,.974),ra=(-28,-18,-13),la=(-17,7,-9),lf=(-.11,0,1),rf=(.07,0,0)),
            p(hip=(-.012,-.103,-.24),chest=(32,4,-18),head=(-3,3,11),r=(-.152,-.407,.891),
              l=(.294,-.34,.984),ra=(65,-9,21),la=(-11,15,12),lf=(-.18,0,2),rf=(.10,0,0))]


def pose_pennon(r,clip,t,contact):
    """Secondary creasing is a baked cyclic pose, never a new network clock."""
    if r.h.key!='banner':
        return
    phase=t*tau
    if clip in ('attack_1','cast'):
        # Recover gently after unfurling at the actual contact, no snap/restart.
        gather=sin(min(1,t/max(.001,contact))*3.141593)
        lift=sin(3.141593*max(0,(t-contact)/max(.001,1-contact)))
        root=8-24*gather+12*lift;tip=-6+42*gather-22*lift
    else:
        amp={'idle':6.,'walk':12.,'run':18.,'hurt':8.,'death':3.}.get(clip,5.)
        root=7+amp*sin(phase);tip=-6+amp*1.5*sin(phase-.9)
    r.local('Pennon',(root*.35,root,root*.29))
    r.local('PennonTip',(tip*.42,tip,-tip*.35))
