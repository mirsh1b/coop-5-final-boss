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
