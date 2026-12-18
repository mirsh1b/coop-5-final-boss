"""Original storm-catcher costume and key poses. Pure legibility; no hit events."""
from math import cos,sin,pi

HERO = 'dragon_slayer'
PAINT = ('21303c','4b6671','8ca6af','287b86','214d5b','e9b46b','b9f4ed')

def add_vanes(h):
    if h.key != HERO:return
    # Extra articulated panels, anchored behind shoulders rather than arms.
    for side,s in [('L',1),('R',-1)]:
        h.add('Vane.'+side,h.v((s*.226,.162,1.220)),h.v((s*.337,.181,1.777)),'Chest')

def costume(f,h):
    from legion_designs import boots,curve,jewel,plate,shell
    boots(f,h)
    shell(f,h,[(.72,0,.03,.21,.15),(.82,0,.015,.25,.18),(.94,0,.025,.225,.153)],
          8,('cloth','cloth_high','metal','cloth'),'Pelvis')
    shell(f,h,[(.92,0,.032,.205,.157),(1.04,0,.02,.251,.193),
        (1.29,0,.026,.325,.211),(1.392,0,.035,.288,.174),(1.43,0,.03,.169,.116)],
          8,('dark_metal','metal','crest_dark','metal'),'Chest')
    # Three nested prow plates turn the torso into an unmistakable V.
    for z,span,y,deep in [(1.37,.273,-.166,.164),(1.266,.230,-.179,.133),(1.172,.163,-.168,.112)]:
        plate(f,h,[(-span,z),(-span*.48,z+.024),(0,z-.012),(span*.49,z+.024),
              (span,z),(span*.64,z-.080),(0,z-deep),(-span*.64,z-.081)],y,.046,
              ('crest','metal','crest_dark','crest'),'Chest','trim')
    jewel(f,h,0,-.224,1.242,.039,.096,'Chest')
    # Harness and folded-back shoulder fins, visible in the chase-camera view.
    shell(f,h,[(1.431,0,.052,.186,.139),(1.508,0,.023,.174,.121)],8,
          ('cloth','crest_dark','trim','cloth_high'),'Neck')
    shell(f,h,[(1.461,0,.014,.108,.107),(1.515,0,-.007,.143,.138),
               (1.650,0,.019,.157,.148),(1.730,0,.046,.138,.136),(1.765,0,.060,.094,.108)],
          8,('crest_dark','metal','dark_metal','crest'),'Head')
    for side,s in [('L',1),('R',-1)]:
        U,A,H='UpperArm.'+side,'Forearm.'+side,'Hand.'+side
        a,b,c=h.head(U),h.head(A),h.head(H)
        f.limb(a,b,h.m(.094),h.m(.082),('cloth','cloth_high','crest_dark'),U,7,.91)
        f.limb(b,c,h.m(.087),h.m(.070),('dark_metal','metal','cloth'),A,6,.86)
        f.tube([(b.lerp(c,.13),h.m(.098),h.m(.079)),(b.lerp(c,.48),h.m(.107),h.m(.084)),
                (b.lerp(c,.90),h.m(.069),h.m(.062))],6,('trim','crest','metal','dark_metal'),A)
        f.orb(c,(h.m(.066),h.m(.059),h.m(.063)),6,('dark_metal','metal','cloth'),H,segments=3)
        plate(f,h,[(s*.214,1.409),(s*.325,1.460),(s*.420,1.397),
                   (s*.464,1.294),(s*.349,1.313),(s*.273,1.265)],-.080,.131,
                   ('metal','crest','dark_metal'),U,'trim')
        plate(f,h,[(s*.130,1.702),(s*.040,1.674),(s*.009,1.632),
              (s*.038,1.540),(s*.129,1.580),(s*.167,1.637)],-.126,.050,
              ('metal','dark_metal','crest'),'Head','trim')
        plate(f,h,[(s*.022,1.627),(s*.135,1.661),(s*.116,1.625),(s*.040,1.602)],
              -.179,.010,'glyph','Head')
        # An aft-facing swept hood and the angular beak, not a reskinned crown.
        curve(f,h,[(s*.121,.063,1.63),(s*.159,.165,1.703),(s*.095,.291,1.715)],
              [.049,.060,.006],('metal','trim','crest'), 'Head',5)
        plate(f,h,[(s*.104,.910),(s*.230,.936),(s*.283,.727),
              (s*.278,.618),(s*.191,.670),(s*.121,.623)],-.128,.037,
              ('crest_dark','crest','cloth_high'),'Flap.'+side,'dark_metal')
        plate(f,h,[(s*.023,1.298),(s*.205,1.340),(s*.249,.876),
                   (s*.184,.789),(s*.100,.936),(s*.051,.847)],.195,.044,
                   ('cloth_high','crest','cloth','crest_dark'),'Cape.'+side,'dark_metal',outward=1)
        V='Vane.'+side
        # Each panel has four separate pointed scale feathers with visible sky
        # between their tips. Their pivots persist across all action clips.
        curve(f,h,[(s*.222,.201,1.190),(s*.266,.237,1.411),(s*.366,.292,1.788)],
              [.045,.034,.012],('trim','wood','metal'),V,6)
        for i in range(4):
            z=1.285+i*.104;x=.240+i*.027;tip=.448+i*.036
            plate(f,h,[(s*(x-.027),z-.055),(s*(x+.070),z+.033),(s*tip,z+.164),
                       (s*(tip-.041),z+.036),(s*(x+.110),z+.016),(s*(x+.060),z-.082)],
                  .211+i*.017,.046,('metal','crest','crest_dark','trim'),V,
                  'edge' if i in (0,3) else 'dark_metal',outward=1)
            # Pale notch on both front and rear faces reads against dark walls.
            curve(f,h,[(s*(x+.026),.188+i*.017,z-.030),(s*(tip-.064),.205+i*.017,z+.088)],
                  [.012,.008],'glyph',V,4)
        jewel(f,h,s*.222,.274,1.253,.043,.039,'Chest','trim')
    curve(f,h,[(0,-.119,1.632),(0,-.213,1.607),(0,-.281,1.560)],
          [.056,.044,.006],('trim','metal','glyph'),'Head',5)
    # A hand-held, hollow wind dial: open swept frame, floating gem and
    # braced wrist straps. The silhouette stays pierced instead of a shield.
    x,y,z=-.815,-.138,1.242; H='Hand.R'
    curve(f,h,[(x-.13,y,z-.112),(x-.261,y,z+.012),(x-.159,y,z+.230),
               (x+.023,y,z+.295),(x+.218,y,z+.216),(x+.290,y,z+.049)],
          [.015,.048,.044,.036,.042,.005],('trim','metal','crest','trim'),H,5)
    curve(f,h,[(x-.159,y,z+.23),(x-.262,y+.004,z+.341),(x-.217,y,z+.418)],
          [.034,.043,.005],('metal','trim','glyph'),H,5)
    curve(f,h,[(x+.023,y,z+.293),(x+.047,y,z+.459)], [.041,.007],'trim',H,5)
    jewel(f,h,x+.014,y-.020,z+.090,.053,.087,H)
    curve(f,h,[(x-.123,y,z-.013),(x+.014,y+.003,z+.091),(x+.185,y,z+.202)],
          [.014,.020,.007],('metal','trim'),H,5)
    for i in range(3):
        curve(f,h,[(.748,-.078,1.208+i*.038),(.858,-.131,1.211+i*.044),
                   (.892,-.154,1.258+i*.052)],[.024,.018,.006],('trim','crest','edge'),'Hand.L',5)

def cast_pose(h,t,c,phase):
    from forge_actions import p, stage
    from legion_motion import default
    if phase==1:
        # Draw the dial across the chest, frame it above the left hand, then
        # punch the axis forward. Hands line up differently from the beam phase.
        gather=p(hip=(-.030,.050,-.109),chest=(-8,6,24),head=(7,-4,-15),
          r=(-.125,-.262,1.283),l=(.27,-.264,1.076),ra=(-6,-20,17),la=(17,9,-18),lf=(-.12,0,2),rf=(.13,0,0),cape=8)
        hold=p(hip=(-.035,.051,-.089),chest=(-15,-4,36),head=(3,3,-23),
          r=(-.251,-.103,1.563),l=(.183,-.391,1.141),ra=(-46,-18,-2),la=(-4,10,26),lf=(-.14,0,0),rf=(.15,0,0),cape=16)
        hit=p(hip=(.025,-.090,-.132),chest=(19,4,-21),head=(-7,-6,19),r=(-.22,-.510,1.220),
          l=(.351,-.025,1.40),ra=(49,-31,30),la=(-22,28,-33),lf=(-.21,0,1),rf=(.14,0,2),cape=34)
    elif phase==2:
        # Low, cross-body windup becomes a broad horizontal opening.
        gather=p(hip=(.016,.031,-.154),chest=(13,-7,-28),head=(-6,3,18),r=(-.057,-.267,1.018),
          l=(.110,-.330,1.269),ra=(18,-8,-32),la=(-24,12,23),lf=(-.18,0,2),rf=(.127,0,0),cape=7)
        hold=p(hip=(.033,.052,-.183),chest=(22,-8,-44),head=(-9,9,29),r=(-.014,-.328,.963),
          l=(.071,-.328,1.372),ra=(24,18,-48),la=(-31,20,19),lf=(-.201,0,2),rf=(.117,0,0),cape=23)
        hit=p(hip=(-.028,-.060,-.096),chest=(-4,4,36),head=(-4,-3,-28),r=(-.654,-.239,1.421),
          l=(.488,-.110,1.127),ra=(-21,-32,37),la=(20,28,-22),lf=(-.207,0,1),rf=(.12,0,2),cape=40)
    else:
        # Both hands high like drawn wings; a heavy double downward beat.
        gather=p(hip=(.018,.043,-.102),chest=(-12,2,-4),head=(9,1,1),r=(-.412,-.071,1.491),
          l=(.39,-.089,1.459),ra=(-49,-17,-9),la=(-41,18,11),lf=(-.154,0,2),rf=(.144,0,0),cape=18)
        hold=p(hip=(.005,.047,-.033),chest=(-24,-3,3),head=(17,2,1),r=(-.421,-.024,1.799),
          l=(.404,-.028,1.727),ra=(-64,-18,11),la=(-61,20,-8),lf=(-.166,0,0),rf=(.153,0,1),cape=34)
        hit=p(hip=(-.006,-.078,-.218),chest=(33,2,-4),head=(-12,-3,4),r=(-.264,-.372,.914),
          l=(.262,-.364,.983),ra=(54,-16,11),la=(47,16,-14),lf=(-.211,0,1),rf=(.158,0,2),cape=39)
    # The existing presentation retains 0.27 s past contact. Within that
    # window, author an actual recoil instead of letting a hit hang until idle.
    if phase==1:
        rebound=p(hip=(-.012,.025,-.091),chest=(-6,3,14),head=(4,0,-12),
          r=(-.392,-.188,1.107),l=(.258,-.286,1.233),ra=(14,-24,5),la=(1,14,-14),lf=(-.15,0,1),rf=(.14,0,1),cape=21)
    elif phase==2:
        rebound=p(hip=(.014,.016,-.126),chest=(7,-4,4),head=(-2,4,0),
          r=(-.365,-.172,1.086),l=(.198,-.303,1.191),ra=(9,-19,8),la=(12,15,-9),lf=(-.17,0,1),rf=(.12,0,1),cape=17)
    else:
        rebound=p(hip=(.001,.020,-.108),chest=(-5,2,5),head=(6,-2,-4),
          r=(-.384,-.147,1.342),l=(.239,-.267,1.241),ra=(-6,-21,4),la=(9,16,-11),lf=(-.19,0,1),rf=(.149,0,0),cape=19)
    return stage([(0,p()),(.40*c,gather),(.76*c,hold),(c,hit),(c+(1-c)*.11,hit),
                  (c+(1-c)*.53,rebound),(1,p())],t,default(h))

def change_pose(h,t,final):
    """Brief acknowledgement of a *newly observed* phase, never a new hit."""
    from forge_actions import p, stage
    from legion_motion import default
    if final:
        brace=p(hip=(0,.034,-.157),chest=(19,1,1),head=(-12,-1,-1),
          r=(-.122,-.264,1.158),l=(.128,-.280,1.214),ra=(14,4,-21),la=(-9,8,18),cape=-7)
        open_pose=p(hip=(0,.034,-.074),chest=(-13,3,5),head=(-4,0,-2),
          r=(-.574,-.061,1.430),l=(.561,-.071,1.432),ra=(-21,-34,29),la=(-23,28,-29),cape=29)
    else:
        brace=p(hip=(.021,.020,-.115),chest=(6,-8,-16),head=(-2,4,8),
          r=(-.182,-.287,1.261),l=(.11,-.236,1.115),ra=(-4,-12,9),la=(13,9,19),cape=5)
        open_pose=p(hip=(-.012,.025,-.091),chest=(-5,4,26),head=(-4,0,-18),
          r=(-.105,-.321,1.269),l=(.526,-.025,1.410),ra=(8,-17,-8),la=(-35,32,-27),cape=17)
    return stage([(0,p()),(.26,brace),(.65,open_pose),(1,p())],t,default(h))

def planted_toe(r,h,side,target,pitch,sign):
    """Protect the actual swept boot sole, not just its ankle pivot."""
    foot='Foot.'+side
    # The seven perimeter points are the same lower and bevel rings as boots().
    # Account for the exact solved IK orientation before lifting its ankle.
    floor=min(r.offset_from_bind(foot,h.v((.19*sign+cos(i*2*pi/7+pi/8)*rx,
                 y+sin(i*2*pi/7+pi/8)*ry,z))).z
              for z,y,rx,ry in ((.004,-.065,.09,.155),(.054,-.073,.092,.167))
              for i in range(7))
    if floor < .002:
        corrected=target.copy()
        corrected.z += .002-floor
        r.foot(side,corrected,(pitch,0,-sign*4))
