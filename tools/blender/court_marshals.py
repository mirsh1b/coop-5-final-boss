"""One original court uniform, four weighted insignia and four readable performances."""
from math import cos,sin,pi
KEY='general'
PAINT=('2f2735','665466','ac9fa6','ab493d','542c39','edbd71','ffedb9')
LABELS=('Tower','Furnace','Prism','Standard')
CLIPS=('cast','cast_censer','cast_prism','cast_standard','cast_command')

def add_props(h):
    if h.key!=KEY:return
    # All four district insignia pivot *inside the same fist*. The runtime
    # keeps precisely the current slot's joint at full size; the others nest
    # within the opaque glove. No per-role PackedScene or animated duplicate.
    for i,name in enumerate(LABELS):
        a=h.head('Hand.R');b=h.v((-.795,-.053,1.359+i*.011))
        h.add('Kit.'+name,a,b,'Hand.R')

def costume(f,h):
    from legion_designs import boots,curve,jewel,plate,shell
    boots(f,h)
    shell(f,h,[(.754,0,.027,.207,.16),(.849,0,.013,.254,.177),(.954,0,.006,.222,.155)],
          8,('cloth','crest_dark','cloth_high'),'Pelvis')
    shell(f,h,[(.927,0,.021,.229,.153),(1.057,0,.018,.269,.182),(1.284,0,.031,.322,.205),
               (1.398,0,.033,.301,.171),(1.447,0,.025,.173,.124)],8,
          ('metal','dark_metal','crest_dark','cloth_high'),'Chest')
    # A segmented double-breasted greatcoat with diagonal gilded sash.
    for s in (-1,1):
        plate(f,h,[(s*.028,1.409),(s*.261,1.379),(s*.251,1.282),(s*.082,1.076),(s*.037,1.152)],
             -.169,.044,('crest','crest_dark','cloth_high'),'Chest','trim')
        for iz in range(3):
            jewel(f,h,s*.065,-.223,1.286-.069*iz,.017,.024,'Chest','trim')
    plate(f,h,[(-.255,1.354),(-.193,1.417),(.234,1.093),(.199,1.002)],-.218,.023,
          ('trim','metal','trim'),'Chest','crest_dark')
    shell(f,h,[(.871,0,.012,.256,.183),(.934,0,.012,.244,.172)],8,('wood','trim'),'Pelvis')
    shell(f,h,[(1.414,0,.052,.200,.149),(1.482,0,.029,.175,.131)],8,
            ('cloth','crest','trim'),'Neck')
    shell(f,h,[(1.465,0,.005,.112,.104),(1.535,0,-.013,.152,.142),(1.650,0,.011,.158,.146),
              (1.706,0,.028,.137,.134)],8,('dark_metal','metal','crest_dark'),'Head')
    # Tricorne helmet; asymmetric split brim reads above the collar.
    shell(f,h,[(1.637,0,.019,.170,.151),(1.677,0,.014,.242,.199),
              (1.703,-.020,.046,.179,.146),(1.767,-.035,.051,.141,.096)],6,
              ('cloth','crest','crest_dark','trim'),'Head')
    plate(f,h,[(-.155,1.643),(.014,1.696),(.153,1.641),(.113,1.578),(-.008,1.552),(-.117,1.588)],
          -.147,.030,('void','dark_metal','metal'),'Head','trim')
    for s in (-1,1):
        plate(f,h,[(s*.018,1.614),(s*.103,1.637),(s*.103,1.61),(s*.031,1.592)],
              -.189,.010,'glyph','Head')
    for i in range(2):
        plate(f,h,[(-.114-i*.035,1.724),(-.180-i*.025,1.844),(-.292-i*.055,1.879-i*.025),
                   (-.218-i*.035,1.773),(-.155-i*.041,1.694)],.035+i*.024,.037,
            ('crest','trim','crest_dark'),'Head',outward=1)
    for side,s in [('L',1),('R',-1)]:
        u,a,g='UpperArm.'+side,'Forearm.'+side,'Hand.'+side
        A,B,C=h.head(u),h.head(a),h.head(g)
        f.limb(A,B,h.m(.091),h.m(.078),('cloth','cloth_high','crest'),u,6,.86)
        f.limb(B,C,h.m(.080),h.m(.070),('dark_metal','metal','cloth'),a,6,.88)
        f.orb(C,(h.m(.076),h.m(.065),h.m(.075)),6,('dark_metal','metal','cloth'),g,segments=3)
        plate(f,h,[(s*.196,1.406),(s*.307,1.452),(s*.421,1.398),(s*.455,1.306),(s*.320,1.314)],
              -.078,.139,('trim','metal','crest'),u,'trim')
        for i in range(3): # thick, separated officer's shoulder tassels
            x=s*(.295+i*.052);curve(f,h,[(x,-.089,1.373),(x+s*.018,-.095,1.251+.012*i)],
              [.021,.012],('trim','crest_dark'),u,4)
        plate(f,h,[(s*.037,.908),(s*.226,.937),(s*.258,.712),(s*.206,.558),(s*.121,.623),(s*.061,.557)],
              -.131,.033,('crest','crest_dark','cloth_high'),'Flap.'+side,'trim')
        plate(f,h,[(s*.019,1.343),(s*.247,1.375),(s*.306,.913),(s*.249,.760),(s*.157,.838),(s*.061,.735)],
              .187,.039,('cloth','crest','cloth_high'),'Cape.'+side,'dark_metal',outward=1)
    x,y,z=-.802,-.102,1.228
    # Tower: tall, opaque rimmed shield with a square-notched shoulder.
    g='Kit.Tower'
    plate(f,h,[(x-.248,z+.361),(x-.115,z+.361),(x-.115,z+.409),(x+.078,z+.409),
               (x+.078,z+.361),(x+.244,z+.361),(x+.218,z-.182),(x,z-.345),(x-.218,z-.182)],
               y-.040,.069,('metal','blue','dark_metal','blue'),g,'trim')
    plate(f,h,[(x-.109,z+.169),(x,z+.257),(x+.109,z+.169),(x+.076,z-.059),(x,z-.141),(x-.076,z-.059)],
               y-.153,.026,('blue','metal','trim'),g,'edge')
    # Furnace: looped brass chain and a wide suspended brazier bowl; no flame cards.
    g='Kit.Furnace'
    curve(f,h,[(x-.03,y,z-.084),(x-.07,y,z+.110),(x+.034,y,z+.236),(x+.101,y,z+.223)],
          [.038,.034,.027,.016],('trim','metal'),g,5)
    for s in (-1,1):
        curve(f,h,[(x+.101,y,z+.218),(x+.103+s*.153,y,z+.079),(x+.104+s*.179,y,z-.053)],
              [.020,.013,.019],('trim','metal'),g,4)
    shell(f,h,[(z-.242,x+.102,y,.071,.074),(z-.166,x+.102,y,.151,.117),
               (z-.064,x+.102,y,.212,.142),(z-.039,x+.102,y,.202,.137)],7,
              ('heat','trim','metal','heat'),g)
    for i in range(3):
        q=x+.104+(i-1)*.056
        plate(f,h,[(q-.049,z-.051),(q-.041,z+.024),(q+.025,z+.119-i*.017),(q+.041,z+.010),(q+.034,z-.042)],
              y-.040+i*.011,.027,('heat','glyph','heat'),g)
    # Prism: three staggered lengths, with skylight between the crystals.
    g='Kit.Prism'
    curve(f,h,[(x,y,z-.185),(x,y,z+.074),(x,y,z+.206)],[.034,.044,.061],('wood','trim'),g,5)
    for i in range(3):
        s=i-1;q=x+s*.112;height=[.415,.625,.495][i]
        plate(f,h,[(x+s*.025,z+.095),(q-.044,z+.198),(q-.039,z+height-.086),
              (q+.021,z+height),(q+.071,z+.231),(q+.033,z+.172)],y-.055+i*.009,.046,
              ('ice','ice','metal','glyph'),g,'ice')
    # Standard: split swallow-tail banner and transverse bar, deliberately
    # horizontal across the top unlike the other three vertical implements.
    g='Kit.Standard'
    curve(f,h,[(x,y,z-.25),(x,y,z+.115),(x,y,z+.510)],[.021,.027,.022],('wood','trim'),g,5)
    curve(f,h,[(x-.088,y,z+.465),(x+.091,y,z+.468),(x+.351,y,z+.474)],
              [.027,.023,.020],'trim',g,5)
    plate(f,h,[(x+.021,z+.445),(x+.306,z+.454),(x+.351,z+.159),(x+.210,z+.225),
              (x+.153,z+.113),(x+.079,z+.237),(x+.039,z+.192)],y-.027,.025,
              ('moss','moss','trim'),g,'moss')
    jewel(f,h,x+.170,y-.070,z+.342,.043,.063,g,'glyph')

def performance(h,t,c,slot):
    from forge_actions import p,stage
    from legion_motion import default
    if slot==1: # Gather behind the tower, lean forward, short hard shove.
        gather=p(hip=(.013,.051,-.142),chest=(18,-7,-19),head=(-2,4,11),
            r=(-.209,-.298,1.311),l=(.102,-.306,1.242),ra=(-6,-18,-29),la=(2,7,24),lf=(-.13,0,1),rf=(.10,0,0),cape=5)
        hold=p(hip=(.021,.067,-.168),chest=(20,-5,-31),head=(-5,4,22),
            r=(-.069,-.322,1.369),l=(.097,-.313,1.326),ra=(-14,-6,-37),la=(-6,11,24),lf=(-.18,0,1),rf=(.12,0,0),cape=11)
        hit=p(hip=(-.018,-.095,-.131),chest=(14,4,20),head=(-9,-3,-12),
            r=(-.395,-.496,1.265),l=(.241,-.213,1.139),ra=(11,-35,7),la=(11,4,-18),lf=(-.23,0,1),rf=(.12,0,2),cape=23)
        rebound=p(hip=(.008,.012,-.090),chest=(5,-3,-8),head=(0,0,4),
            r=(-.271,-.223,1.343),l=(.211,-.201,1.202),ra=(-7,-23,-14),lf=(-.16,0,0),rf=(.10,0,1),cape=12)
    elif slot==2: # Cast the burning bowl in an outside high arc.
        gather=p(hip=(-.012,.025,-.104),chest=(-4,6,24),head=(7,-4,-18),
            r=(-.467,-.062,1.415),l=(.144,-.304,1.162),ra=(-31,-17,27),la=(7,5,-11),lf=(-.13,0,0),rf=(.13,0,1),cape=14)
        hold=p(hip=(-.030,.051,-.047),chest=(-16,7,39),head=(7,-7,-24),
            r=(-.445,-.022,1.760),l=(.189,-.333,1.310),ra=(-47,-36,20),la=(-9,11,-7),lf=(-.15,0,0),rf=(.13,0,2),cape=28)
        hit=p(hip=(.013,-.089,-.159),chest=(25,-4,-29),head=(-8,8,19),
            r=(-.084,-.472,1.112),l=(.409,-.132,1.380),ra=(51,-12,-30),la=(-15,28,21),lf=(-.22,0,1),rf=(.12,0,2),cape=34)
        rebound=p(hip=(0,.010,-.085),chest=(8,-4,-13),head=(-3,4,7),
            r=(-.317,-.260,1.344),l=(.281,-.201,1.267),ra=(-10,-16,-19),lf=(-.16,0,1),rf=(.13,0,0),cape=17)
    elif slot==3: # Plant low and close, then unfold the three-point fan sideways.
        gather=p(hip=(.018,.027,-.170),chest=(20,4,-18),head=(-3,-3,14),
            r=(-.154,-.256,1.027),l=(.117,-.301,1.129),ra=(12,-3,-24),la=(2,7,18),lf=(-.17,0,1),rf=(.08,0,0),cape=-3)
        hold=p(hip=(.034,.052,-.207),chest=(26,-6,-35),head=(-9,3,26),
            r=(-.051,-.312,.937),l=(.077,-.294,1.077),ra=(26,3,-47),la=(4,13,16),lf=(-.23,0,0),rf=(.08,0,1),cape=7)
        hit=p(hip=(-.020,-.022,-.102),chest=(-4,5,37),head=(2,-3,-26),
            r=(-.678,-.221,1.403),l=(.358,-.173,1.108),ra=(-28,-29,36),la=(10,21,-24),lf=(-.24,0,1),rf=(.11,0,0),cape=32)
        rebound=p(hip=(.016,.016,-.124),chest=(6,-2,7),head=(-2,1,-2),
            r=(-.409,-.175,1.084),l=(.238,-.277,1.190),ra=(7,-13,15),lf=(-.17,0,0),rf=(.1,0,0),cape=13)
    elif slot==5: # A hostile command dips the *same* standard toward the line.
        gather=p(hip=(.013,.018,-.095),chest=(4,-4,-16),head=(-2,3,14),
            r=(-.244,-.162,1.305),l=(.162,-.270,1.27),ra=(-7,4,-21),lf=(-.13,0,1),rf=(.10,0,0),cape=6)
        hold=p(hip=(.015,.026,-.074),chest=(-13,3,-22),head=(7,2,16),
            r=(-.255,-.137,1.546),l=(.121,-.309,1.348),ra=(-34,-6,-32),lf=(-.16,0,1),rf=(.11,0,0),cape=14)
        hit=p(hip=(-.019,-.059,-.142),chest=(16,2,19),head=(-9,-3,-12),
            r=(-.329,-.518,1.192),l=(.386,-.122,1.265),ra=(52,-21,23),la=(-7,17,-20),lf=(-.21,0,1),rf=(.13,0,2),cape=23)
        rebound=p(hip=(0,.012,-.091),chest=(3,-4,-6),head=(-1,2,2),
            r=(-.351,-.216,1.302),l=(.221,-.267,1.186),ra=(10,-16,-7),lf=(-.15,0,1),rf=(.12,0,0),cape=15)
    else: # Drop the sign to hip height, then hoist the split standard above the head.
        gather=p(hip=(0,.026,-.122),chest=(11,1,7),head=(6,-3,-5),
            r=(-.312,-.234,1.081),l=(.136,-.280,1.168),ra=(22,-11,9),la=(4,6,-9),lf=(-.11,0,1),rf=(.11,0,0),cape=-4)
        hold=p(hip=(-.018,.046,-.159),chest=(20,4,15),head=(9,-2,-10),
            r=(-.452,-.161,.934),l=(.072,-.300,1.208),ra=(35,-27,20),la=(-7,17,14),lf=(-.16,0,0),rf=(.12,0,0),cape=-8)
        hit=p(hip=(.007,.014,-.032),chest=(-16,2,-9),head=(-13,-3,9),
            r=(-.353,-.082,1.775),l=(.496,-.188,1.468),ra=(-41,-29,-14),la=(-29,28,-20),lf=(-.16,0,0),rf=(.14,0,1),cape=31)
        rebound=p(hip=(-.009,.008,-.097),chest=(-2,0,6),head=(-4,0,-1),
            r=(-.443,-.132,1.452),l=(.260,-.263,1.246),ra=(-18,-20,11),lf=(-.14,0,0),rf=(.12,0,1),cape=18)
    return stage([(0,p()),(.40*c,gather),(.77*c,hold),(c,hit),(c+(1-c)*.12,hit),
                  (c+(1-c)*.53,rebound),(1,p())],t,default(h))

READIES=('idle','ready_censer','ready_prism','ready_standard')
def watch(h,t,slot):
    """What the role is holding *before* there is any threat/ward warning."""
    from legion_motion import default
    w=sin(2*pi*t);k=.5-.5*cos(2*pi*t)
    state=default(h)
    if slot==1:
        # Keep the actual frontal shield up at its shoulder; the lower edge
        # exposes the legs while the top stays below the officer's eye line.
        state.update(hip=(-.009+.009*w,.025,-.103+.008*k),chest=(8+2*w,-3,15+2*w),head=(-2,1,-11-3*w),
            r=(-.192,-.313,1.255+.015*k),ra=(3,-9,12),l=(.202,-.243,1.174+.012*w),la=(9,7,-13),
            lf=(-.102,0,0),rf=(.075,0,1),cape=4+3*w)
    elif slot==2:
        # A weighty suspended bowl has a tiny pendulum sway at the side. It
        # is deliberately low until the circling, overhead attack begins.
        state.update(hip=(.013*w,.007,-.072+.019*k),chest=(3+3*w,-4,9+4*w),head=(-1,2,-3-4*w),
            r=(-.456-.013*k,-.078-.025*w,.964+.022*k),ra=(10+7*w,-21,10+6*w),
            l=(.193,-.258,1.307+.015*w),la=(-9,7,-11),lf=(-.06,0,1),rf=(.045,0,0),cape=5+4*w)
    elif slot==3:
        # Fanned glass held obliquely across the coat, free hand below it.
        state.update(hip=(.012*w,.018,-.120+.012*k),chest=(8+2*w,4,-21+3*w),head=(-2,-3,16-4*w),
            r=(-.196,-.266,1.149+.019*w),ra=(18+4*w,4,-52+4*w),
            l=(.122,-.200,1.019+.013*k),la=(15,10,8),lf=(-.094,0,0),rf=(.059,0,0),cape=3+3*w)
    else:
        # An upright neutral signal at the flank, never the active overhead
        # ward gesture or the threatening lowered command.
        state.update(hip=(.008*w,.011,-.051+.015*k),chest=(1+1.5*w,1,1+2*w),head=(-3,1,-5*w),
            r=(-.486,-.096,1.246+.019*k),ra=(-7+3*w,-13,4+4*w),
            l=(.172,-.192,.995+.016*w),la=(10,13,-8),lf=(-.05,0,0),rf=(.042,0,0),cape=6+3*w)
    return state
