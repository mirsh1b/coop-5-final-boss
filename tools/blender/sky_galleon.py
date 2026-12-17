"""Original storybook sky galleon: the ship is a distant ornament only."""
from math import cos,pi,sin

SWATCHES={
    'shadow':('272a42',False),'hull':('473a54',False),'rosewood':('745367',False),
    'deck':('886355',False),'cut':('ad7b67',False),'copper':('c39578',False),
    'old_gold':('946e60',False),'bone':('d6c8bc',False),'cloth':('c7adb8',False),
    'plum':('806b96',False),'lilac':('aa93b5',False),'sky':('9dcae3',False),
    'light':('d1e0f2',True),'lantern':('f1be9b',True),
}
BANDS=('hull','rosewood','shadow','cut','hull','deck')


def _shape(x,forward,aft):
    return [(0,-forward),(-x*.56,-forward*.86),(-x*.89,-forward*.58),(-x,-forward*.19),
            (-x*.96,aft*.33),(-x*.69,aft*.70),(-x*.30,aft*.94),(0,aft),
            (x*.30,aft*.94),(x*.69,aft*.70),(x*.96,aft*.33),(x,-forward*.19),
            (x*.89,-forward*.58),(x*.56,-forward*.86)]


def _skeel(f):
    levels=[(-.718,.16,1.82,1.38),(-.568,.429,1.977,1.55),(-.349,.745,2.12,1.88),
            (-.156,.929,2.28,2.08),(.06,1.05,2.358,2.18),(.245,1.049,2.405,2.196)]
    rings=[]
    for z,x,forward,aft in levels:
        ring=[((a,b,z+.112*(abs(b)/max(forward,aft))**2),'Stone') for a,b in _shape(x,forward,aft)]
        rings.append(ring)
    f.rings(rings,BANDS,'deck',True)
    deck_edges=_shape(1.095,2.400,2.186)
    for sign in (-1,1):
        side=[(x,y,.218+.10*(abs(y)/2.43)**2) for x,y in deck_edges if x*sign>=0]
        # Sort by forward coordinate for a stripe that follows the upper shell.
        side=sorted(side,key=lambda a:a[1])
        f.curve(side,[.045]+[.055]*(len(side)-2)+[.041],('copper','cut','old_gold'),6)
        for j in range(len(side)-1):
            A=side[j];B=side[j+1]
            tip_a=(A[0]*.973,A[1],A[2]+.067);tip_b=(B[0]*.973,B[1],B[2]+.067)
            f.poly([A,B,tip_b,tip_a],('hull','rosewood','deck')[j%3],'Stone')
        for j,y in enumerate((-.965,-.473,.112,.707,1.196)):
            radius=.965 if j<3 else .94-j*.025
            fs=sign*radius
            f.curve([(fs*.771,y,-.476),(fs*.886,y,-.324),(fs*.985,y,-.146),
                     (fs*1.079,y,.062),(fs*1.065,y,.231)],
                    [.029,.034,.046,.046,.039],('old_gold','hull','rosewood','copper'),5)
        for i,y in enumerate((-.74,-.17,.45,1.004)):
            xstep=sign*(.927 if i<3 else .802)
            f.gem((xstep,y,-.161),(.093,.115,.086),('rosewood','cut','lantern'),5,pi/8)
    # High stern cabin and split fo'c'sle, never functional doors or weaponry.
    f.prism([(-.51,.931),(-.421,1.67),(-.184,1.92),(.19,1.92),(.430,1.681),(.51,.932)],
            .235,.687,('hull','deck','rosewood','cut'),'deck',.13)
    f.prism([(-.621,1.028),(-.474,1.774),(-.208,2.041),(.198,2.041),(.474,1.757),(.621,1.016)],
            .631,.862,('plum','hull','rosewood','copper'),'lilac',.18)
    for s in (-1,1):
        for i in range(2):
            x=s*(.132+.142*i)
            f.relief([(x-.051,.548),(x+.048,.549),(x+.047,.690),(x-.048,.693)],
                     1.837,.043,('old_gold','lantern','hull'),'copper',-1)
        f.curve([(s*.191,-2.079,.222),(s*.232,-2.179,.458),(s*.158,-2.352,.586),
                 (s*.084,-2.401,.672)],[.069,.059,.048,.025],('copper','rosewood','old_gold'),7)
    f.gem((0,-2.257,.408),(.177,.123,.287),('cut','rosewood','bone','lantern'),6,pi/9)
    f.gem((0,1.953,.804),(.122,.092,.109),('bone','old_gold','sky'),6,pi/8)


def _sails(f):
    # One large soft triangular sail, one short offset jib, both opaque cloth.
    f.curve([(0,.175,.218),(0,.161,1.438),(0,.167,2.846),
             (0,.146,3.254)],[.101,.069,.052,.032],('hull','copper','deck'),7)
    f.curve([(-.931,.115,2.102),(-.519,.103,2.124),(0,.128,2.206),
             (.817,.102,2.312),(.99,.10,2.333)],
            [.035,.038,.057,.049,.028],('old_gold','copper','deck'),6)
    for s in (-1,1):
        a=(s*.152,.089,2.970);b=(s*.393,-.031,2.623);c=(s*.864,-.171,2.154)
        d=(s*.759,-.252,1.733);e=(s*.963,-.214,1.500);q=(s*.604,-.336,1.359)
        g=(s*.331,-.334,1.302);h=(s*.188,-.167,1.461);at=(s*.330,-.372,2.031)
        for i,tri in enumerate([(a,b,at),(b,c,at),(c,d,at),(d,q,at),(d,e,q),
                               (q,g,at),(g,h,at),(h,a,at)]):
            f.poly(list(tri),('cloth','bone','lilac','cloth','plum','lilac','cloth','bone')[i],'Stone')
        f.curve([a,b,c,d,e],[.018,.027,.031,.026,.017],('bone','cloth','lilac'),5)
        f.curve([h,g,q,e],[.029,.030,.026,.021],('plum','bone','cloth'),6)
        for i,(x,y,z) in enumerate([h,at,c]):
            f.gem((x,y-.033,z),(.050,.037,.066),('bone','sky','lilac'),5,pi/8)
    p=[(.07,-.059,2.76),(.638,-.61,2.424),(.782,-1.029,1.700),
       (.354,-1.617,.954),(.166,-1.751,.687),(.081,-.79,1.028)]
    A=[p[0],p[1],p[2]];B=[p[0],p[2],p[5]];C=[p[5],p[2],p[3],p[4]]
    f.poly(A,'lilac','Stone');f.poly(B,'bone','Stone');f.poly(C,'cloth','Stone')
    f.curve(p+[p[0]],[.025,.020,.031,.026,.019,.031,.023],('copper','cloth','plum'),5)
    f.curve([(0,.144,3.153),(.386,.194,3.172),(.750,.216,3.078)],
            [.026,.028,.015],'old_gold',6)
    f.poly([(0,.148,3.217),(.726,.216,3.142),(.659,.243,2.979),(.271,.238,3.011),(.0,.147,3.038)],
           'plum','Stone')
    f.gem((0,.146,3.272),(.069,.062,.08),('bone','lantern','old_gold'),6,pi/6)


def _skids(f):
    # Broad storybook glider fins and lit ballast decorate the underside.
    for s in (-1,1):
        points=[(s*.791,-1.163,.005),(s*1.056,-.963,-.064),(s*1.311,-.501,-.154),
                (s*1.278,.264,-.171),(s*.907,.813,-.085),(s*.722,.608,.026)]
        ins=(s*.984,-.246,-.082)
        for i in range(len(points)):
            f.poly([points[i],points[(i+1)%len(points)],ins],
                   ('old_gold','cut','hull','rosewood','plum','copper')[i],'Stone')
        f.curve(points[:5],[.028,.033,.038,.035,.028],('copper','old_gold','rosewood'),6)
        f.curve([(s*.772,-1.04,-.12),(s*.990,-.473,-.29),(s*.898,.490,-.323)],
                [.036,.039,.032],('hull','rosewood','cut'),6)
        for i,y in enumerate((-.599,.324,.907)):
            f.gem((s*(.777-.07*i),y,-.414),(.128,.140,.215),
                  ('lilac','sky','light','rosewood','copper'),5,pi/8)
    f.curve([(0,-1.646,-.525),(0,-.84,-.741),(0,.083,-.799),(0,.996,-.724),
             (0,1.637,-.474)],[.073,.084,.098,.081,.067],('old_gold','hull','rosewood'),7)
    for z,y in ((-.766,-.406),(-.752,.319),(-.665,1.016)):
        f.gem((0,y,z),(.118,.149,.171),('rosewood','light','sky','lilac'),6,pi/8)


def build(f):
    _skeel(f)
    _sails(f)
    _skids(f)
