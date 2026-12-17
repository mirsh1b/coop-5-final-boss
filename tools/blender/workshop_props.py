"""Original compact structures for the Citadel pads. Gameplay-independent."""
from math import cos,pi,sin

SWATCHES={
    'obsidian':('2c283a',False),'basalt':('3e3b4e',False),'slate':('58596b',False),
    'edge':('818598',False),'ivory':('c5beaa',False),'void':('1b202a',False),
    'iron':('55485a',False),'wood':('6d4c43',False),'copper':('b78a65',False),
    'old_gold':('94733d',False),'gold':('dbb074',False),'amber':('e5ad61',True),
    'brick':('783e3a',False),'ember':('d07956',False),'bright_ember':('ffae72',True),
    'dark_teal':('2b5c60',False),'mint':('6da695',False),'bright_mint':('a3ecd3',True),
    'violet':('644d83',False),'plum':('514469',False),'iris':('9473b9',False),
    'bright_iris':('ceb0fa',True),'turquoise':('5d9faf',False),'bright_teal':('9ce4eb',True),
}

MASONRY=('basalt','obsidian','slate','slate','iron')
CERAMIC=('slate','edge','basalt','iron','slate')


def base(f,band,corner,shape=8):
    # A single broad integrated footing reads at game scale without claiming space.
    f.disc(0,0,0,.155,1.158,1.067,MASONRY,shape,rot=pi/shape)
    f.disc(0,0,.127,.237,1.019,.923,('basalt',band,'slate','edge'),shape,rot=pi/shape)
    for s in (-1,1):
        f.slab(s*.487,-.720,.192,.222,.291,.074,('slate',corner,'obsidian'),.13)
        f.relief([(s*.352,.152),(s*.523,.159),(s*.615,.193),(s*.356,.202)],
                 -.912,.041,('basalt',corner,'slate'),corner)


def portal(f):
    base(f,'plum','iris')
    for s in (-1,1):
        x=s*.632
        f.disc(x,.064,.215,.411,.276,.330,('obsidian','plum','slate','iris'),7,rot=pi/7)
        f.torso([(.393,x,.055,.199,.244),(.650,s*.700,.043,.178,.227),
                 (1.100,s*.788,.044,.176,.215),(1.445,s*.657,.057,.153,.193)],
                7,('basalt','plum','violet','slate'),'Stone',pi/7,tri=True)
        f.gem((s*.883,.014,.627),(.209,.215,.374),('plum','violet','iris'),5,pi/7)
        f.relief([(s*.634,.455),(s*.781,.712),(s*.806,.971),(s*.728,1.123),
                  (s*.629,.973),(s*.547,.610)],-.216,.071,('basalt','plum','violet'),'iris')
        f.curve([(s*.626,-.294,.641),(s*.700,-.294,.788),(s*.734,-.291,.940)],
                [.024,.040,.026],('bright_iris','iris','violet'))
    radius=.828;inner=.588;center=1.33
    for k in range(11):
        angle=(k+.035)*2*pi/11
        angle2=(k+.930)*2*pi/11
        def p(a,r):return (cos(a)*r,center+sin(a)*r*1.105)
        for sign in (-1,1):
            outline=[p(angle,inner),p(angle,radius),p(angle2,radius),p(angle2,inner)]
            f.relief(outline,-.053*sign,.176,('violet','slate','plum','iris'),
                     'iris' if k%3==1 else 'plum',sign)
            points=[]
            for factor in (.15,.47,.81):
                a=angle+(angle2-angle)*factor
                x,z=p(a,inner+.045)
                points.append((x,-.18*sign,z))
            f.curve(points,[.027,.036,.027],('iris','bright_iris','iris'),6)
    f.gem((0,.041,1.345),(.156,.149,.297),('violet','bright_iris','iris','plum'),7,pi/7)
    f.gem((0,.066,2.189),(.182,.155,.232),('bright_iris','plum','iris','slate'),6,pi/9)
    for s in (-1,1):
        f.curve([(s*.188,.113,.486),(s*.373,.105,.753),
                 (s*.411,.135,1.094)],[.037,.040,.022],'plum')


def forge(f):
    base(f,'brick','copper')
    f.slab(0,.085,.221,1.576,1.204,.524,('obsidian','iron','basalt','brick'),.135)
    # Cooling trough at the front; no tall opaque geometry above player sightline.
    f.relief([(-.741,.445),(-.439,.538),(.482,.528),(.731,.447),(.686,.318),(-.647,.317)],
             -.634,.122,('slate','iron','copper'),'ember')
    f.curve([(-.526,-.771,.425),(-.201,-.811,.422),(.163,-.808,.423),(.533,-.771,.428)],
            [.033,.061,.052,.037],('brick','bright_ember','ember'),7)
    for side in (-1,1):
        f.slab(side*.52,.027,.527,.265,.843,.61,('slate','basalt','iron','brick'),.165)
        f.slab(side*.570,-.406,.734,.229,.263,.194,('iron','copper','brick'),.19)
        f.curve([(side*.283,-.615,.733),(side*.44,-.615,.853),(side*.548,-.573,.961)],
                [.022,.037,.027],('copper','bright_ember','copper'),6)
    # The hood frames the oracle-like ember rather than obscuring it in a plain box.
    f.relief([(-.651,.905),(-.589,1.311),(-.213,1.491),(.217,1.489),(.601,1.300),(.650,.903),
              (.376,.874),(.275,1.177),(-.268,1.173),(-.376,.873)],-.441,.256,
              ('iron','brick','basalt','ember'),'copper')
    f.slab(0,.103,1.221,1.189,.975,.204,('iron','brick','copper','ember'),.171)
    f.slab(0,.282,1.391,.589,.557,.474,('basalt','brick','iron','slate'),.126)
    f.slab(0,.280,1.803,.731,.651,.155,('obsidian','iron','copper','brick'),.15)
    f.relief([(-.186,1.625),(-.186,1.756),(.178,1.756),(.178,1.625)],-.054,.035,
             ('ember','bright_ember','brick'),'copper')
    f.slab(0,.004,.754,.466,.51,.144,('iron','brick','bright_ember','copper'),.20)
    f.gem((0,-.273,1.006),(.217,.212,.274),('bright_ember','ember','brick','copper'),6,pi/6)
    for s in (-1,1):
        f.gem((s*.215,-.25,.865),(.127,.100,.169),('iron','bright_ember','ember'),5,pi/7)
    f.disc(-.689,.389,.224,.592,.233,.220,('iron','obsidian','wood'),7)


def altar(f):
    base(f,'dark_teal','mint')
    f.disc(0,0,.211,.43,.761,.689,('slate','basalt','mint','ivory'),8,rot=pi/8)
    f.torso([(.40,0,.012,.51,.479),(.589,0,.010,.478,.422),(.807,0,.019,.403,.382),
             (.948,0,.032,.462,.415),(1.066,0,.027,.373,.353)],
            8,('slate','mint','dark_teal','edge'),'Stone',pi/8,tri=True)
    f.relief([(-.367,.475),(-.242,.810),(.0,.936),(.242,.810),(.368,.475),(.180,.409),(-.18,.409)],
             -.428,.082,('dark_teal','slate','ivory','mint'),'mint')
    f.relief([(-.038,.566),(-.038,.654),(-.145,.654),(-.145,.722),(-.038,.722),
              (-.038,.818),(.038,.818),(.038,.722),(.145,.722),(.145,.654),(.038,.654),(.038,.566)],
             -.513,.030,('bright_mint','mint','ivory'),None)
    for s in (-1,1):
        f.curve([(s*.493,.094,.488),(s*.682,.071,.779),(s*.772,.050,1.069),
                 (s*.668,.026,1.390),(s*.459,.017,1.536)],[.099,.119,.114,.102,.024],
                ('slate','mint','ivory','dark_teal'),7)
        f.gem((s*.687,.002,1.223),(.139,.153,.256),('mint','bright_mint','dark_teal','turquoise'),6,pi/9)
        f.gem((s*.436,.080,1.535),(.076,.063,.136),('ivory','bright_mint','mint'),5,pi/7)
    f.disc(0,0,1.043,1.147,.391,.363,('ivory','mint','slate'),8,rot=pi/8)
    f.gem((0,-.015,1.601),(.315,.296,.574),('dark_teal','mint','bright_mint','ivory'),7,pi/10)
    f.disc(0,.010,2.193,2.25,.073,.071,('bright_mint','mint','ivory'),6)


def barracks(f):
    base(f,'wood','gold')
    f.slab(0,.045,.217,1.641,1.293,.377,('basalt','slate','wood','iron'),.104)
    side_hall=[(-.822,-.601),(-.621,-.697),(.604,-.700),(.826,-.61),(.865,.553),
               (.593,.678),(-.611,.678),(-.848,.540)]
    f.prism(side_hall,.56,1.362,('edge','wood','slate','basalt','wood'),'wood',.129)
    # Stepped entrance with a single recognizable opening painted by geometry.
    f.relief([(-.298,.576),(-.296,1.055),(-.173,1.207),(.180,1.207),(.291,1.062),
              (.298,.576)],-.698,.091,('wood','void','wood','iron'),'gold')
    f.relief([(-.198,.571),(-.192,1.024),(-.104,1.129),(.104,1.129),(.191,1.024),(.194,.568)],
             -.791,.104,('void','wood','void','iron'),None)
    f.slab(0,-.817,.241,.763,.356,.123,('slate','wood','edge','copper'),.13)
    # Large folded gable instead of a rotated placeholder cylinder.
    L=(-.976,-.798,1.260);R=(.976,-.798,1.260)
    T=(0,-.836,1.927);P=(0,.837,1.940)
    LB=(-.976,.765,1.272);RB=(.976,.765,1.272)
    for side in (-1,1):
        A=L if side==-1 else R;B=LB if side==-1 else RB
        f.poly([A,T,P,B],('brick' if side<0 else 'wood'),'Stone')
        f.poly([(A[0],A[1],A[2]-.083),A,B,(B[0],B[1],B[2]-.083)],'gold','Stone')
        for i in range(3):
            y=-.59+i*.48
            f.curve([(side*.959,y,1.281),(side*.529,y,1.583),(side*.047,y,1.906)],
                    [.028,.027,.020],('copper','brick','gold'),6)
        f.curve([A,T],[.055,.029],'gold',6)
        f.curve([B,P],[.044,.027],'old_gold',6)
        side_window=[(side*.440,.877),(side*.622,.878),(side*.646,1.122),(side*.439,1.139)]
        f.relief(side_window,-.672,.051,('wood','ember','amber','void'),'copper')
        f.relief([(side*.462,1.236),(side*.624,1.207),(side*.615,.923),(side*.545,.847),
                  (side*.463,.927)],-.778,.047,('gold','brick','ember'),'copper')
    f.poly([L,T,R],'wood','Stone');f.poly([LB,RB,P],'slate','Stone')
    f.curve([T,(0,0,1.995),P],[.05,.06,.049],('wood','gold','copper'),7)
    f.gem((0,-.929,1.562),(.149,.076,.155),('amber','gold','copper','wood'),6,pi/7)
    # A mast with polygonal cloth carries the barracks silhouette up a tier visually.
    f.curve([(0,.374,1.708),(0,.374,2.395)],[.038,.027],'wood',6)
    for sign in (-1,1):
        A=(0,.374+.034*sign,2.319);B=(.419,.373+.037*sign,2.292)
        C=(.358,.374+.03*sign,2.105);D=(0,.374+.034*sign,2.089)
        f.poly([A,B,C,D],('brick' if sign>0 else 'gold'),'Stone')
    f.gem((0,.374,2.396),(.072,.065,.082),('wood','gold','amber'),6)


EMISSION={'portal':'ccabff','forge':'ffc241','altar':'a5ffcf','barracks':'f4c57a'}
ASSETS={'portal':portal,'forge':forge,'altar':altar,'barracks':barracks}


def tower(f):
    base(f,'old_gold','gold')
    # Banded stone ward column and a single clearly exposed signal crystal.
    f.disc(0,0,.22,.414,.742,.698,('obsidian','slate','copper','iron'),8,rot=pi/8)
    f.torso([(.359,0,0,.562,.539),(.638,0,.017,.522,.495),
             (1.093,0,.017,.419,.407),(1.392,0,.027,.388,.369),
             (1.638,0,.031,.506,.480)],8,('basalt','iron','slate','edge'),'Stone',pi/8,tri=True)
    for z,s in [(.692,.51),(1.118,.434),(1.687,.611)]:
        f.disc(0,0,z-.061,z+.064,s,s*.97,('old_gold','slate','edge','iron'),8,rot=pi/8)
    for sign in (-1,1):
        f.relief([(-.184,.573),(-.156,1.324),(0,1.512),(.161,1.322),(.184,.571),(.0,.480)],
                 -.401*sign,.090,('iron','basalt','old_gold','slate'),'gold',sign)
        f.curve([(-.085,-.468*sign,.687),(0,-.473*sign,.865),(.090,-.484*sign,1.044),
                 (0,-.477*sign,1.220)],[.023,.028,.041,.016],('gold','amber','old_gold'),6)
    for i in range(4):
        a=i*pi*.5+pi/4
        x=.498*cos(a);y=.493*sin(a)
        f.curve([(x,y,1.685),(x*1.08,y*1.08,1.904),(x*.911,y*.911,2.081)],
                [.126,.110,.042],('iron','gold','copper'),7)
        f.gem((x*1.08,y*1.08,1.961),(.106,.107,.123),('amber','gold','iron'),6,pi/7)
    f.gem((0,-.01,2.114),(.211,.196,.361),('amber','old_gold','gold','copper'),7,pi/8)
    f.disc(0,0,1.735,1.878,.435,.431,('obsidian','gold','copper','old_gold'),8,rot=pi/8)


def trap(f):
    # Arcane ember-carved basin: not a depiction of functional real-world equipment.
    base(f,'brick','copper')
    f.disc(0,0,.224,.359,.927,.890,('basalt','copper','brick','iron'),9,rot=pi/9)
    f.disc(0,0,.344,.443,.731,.702,('void','obsidian','ember','brick'),9,rot=pi/9)
    for i in range(6):
        a=2*pi*i/6+pi/6;cx=cos(a);cy=sin(a)
        left=(cos(a-.19)*.84,sin(a-.19)*.809,.466)
        right=(cos(a+.19)*.84,sin(a+.19)*.809,.466)
        f.poly([left,(cx*.918,cy*.883,.585),right,(cx*.693,cy*.668,.465)],
               ('brick','copper','iron')[i%3],'Stone')
        f.curve([(cx*.221,cy*.221,.524),(cos(a+.14)*.380,sin(a+.14)*.37,.527),
                 (cx*.629,cy*.583,.502)],[.023,.039,.021],('ember','brick','copper'),6)
        f.gem((cx*.746,cy*.702,.508),(.142,.132,.167),('brick','copper','ember','iron'),6,pi/7)
    f.disc(0,0,.416,.552,.382,.361,('void','brick','copper','iron'),8,rot=pi/8)
    f.gem((0,0,.783),(.234,.211,.338),('brick','ember','bright_ember','copper'),7,pi/7)
    f.gem((0,.024,1.131),(.056,.044,.102),('copper','bright_ember','ember'),6)
    for s in (-1,1):
        f.relief([(s*.162,.244),(s*.379,.263),(s*.446,.307),(s*.206,.321)],-.818,.064,
                 ('slate','copper','ember','brick'),'copper')


def mine(f):
    base(f,'dark_teal','turquoise')
    f.disc(0,.040,.227,.548,.804,.741,('obsidian','slate','dark_teal','iron'),7,rot=pi/7)
    f.torso([(.314,0,.066,.674,.602),(.638,-.072,.073,.729,.579),
             (.921,.103,.143,.569,.465),(1.136,.071,.104,.463,.389),
             (1.307,-.094,.124,.313,.274)],7,('dark_teal','slate','basalt','edge'),'Stone',pi/7,tri=True)
    for i,(x,y,z,ra,rb,rz) in enumerate([(-.37,.133,1.074,.205,.173,.524),
                               (-.061,.167,1.532,.282,.187,.537),
                               (.36,.035,.999,.189,.157,.581),
                               (.588,.144,.803,.147,.132,.384),
                               (-.588,.276,.725,.152,.19,.376)]):
        shade=('dark_teal','turquoise','bright_teal','mint') if i%2 else ('turquoise','slate','mint','dark_teal')
        f.gem((x,y,z),(ra,rb,rz),shade,5,pi/9)
    # Burnished face and three small trade discs signal a resource building.
    f.relief([(-.678,.476),(-.489,.617),(-.211,.627),(-.104,.460),(-.264,.357),(-.631,.368)],
             -.609,.129,('wood','slate','gold','iron'),'copper')
    for i in range(3):
        x=-.528+i*.116
        f.relief([(x-.051,.503),(x-.036,.549),(x+.026,.558),(x+.052,.511),
                  (x+.034,.477),(x-.026,.476)],-.742,.068,('gold','old_gold','copper'),None)
    f.curve([(-.211,-.474,.609),(.165,-.515,.752),(.393,-.380,.728),(.598,-.308,.825)],
            [.024,.042,.033,.027],('turquoise','bright_teal','mint'),6)


def throne(f):
    base(f,'old_gold','gold')
    f.slab(0,.099,.230,1.559,1.21,.239,('obsidian','slate','old_gold','gold'),.15)
    f.slab(0,.151,.455,1.195,.919,.268,('obsidian','slate','iron','wood'),.136)
    f.slab(0,.065,.680,1.020,.783,.157,('plum','iron','brick','gold'),.153)
    # Ceremonial carved rise, chair opening remains visibly separate.
    crest=[(-.558,.709),(-.571,1.284),(-.502,1.725),(-.397,1.987),
           (-.199,2.096),(0,2.318),(.200,2.096),(.397,1.987),
           (.502,1.724),(.574,1.280),(.556,.698)]
    f.relief(crest,.476,.275,('iron','brick','plum','copper'),'gold')
    f.relief([(-.371,.785),(-.418,1.297),(-.396,1.628),(-.242,1.880),(0,2.015),
              (.242,1.880),(.396,1.628),(.418,1.297),(.369,.785)],
             .283,.144,('plum','iron','violet','brick'),'old_gold')
    f.relief([(-.234,1.387),(0,1.696),(.233,1.391),(0,1.066)],
             .130,.078,('old_gold','gold','amber','copper'),'gold')
    for s in (-1,1):
        f.relief([(s*.463,.558),(s*.726,.558),(s*.754,.796),(s*.707,1.013),
                  (s*.498,1.024),(s*.449,.829)],-.328,.095,
                 ('wood','iron','slate','copper'),'gold')
        f.slab(s*.604,.114,.927,.223,.783,.166,('wood','plum','gold','iron'),.17)
        f.gem((s*.475,.606,1.719),(.137,.137,.286),('old_gold','gold','copper','iron'),6,pi/7)
        f.curve([(s*.290,.663,.884),(s*.387,.668,1.294),(s*.370,.678,1.621),
                 (s*.258,.688,1.897)],[.035,.041,.045,.027],('old_gold','gold','copper'),7)
    f.gem((0,.511,2.259),(.171,.165,.207),('gold','amber','old_gold','copper'),7,pi/8)


EMISSION.update({'tower':'f4cd8a','trap':'f3a17b','mine':'9deef1','throne':'fff0a8'})
ASSETS.update({'tower':tower,'trap':trap,'mine':mine,'throne':throne})
