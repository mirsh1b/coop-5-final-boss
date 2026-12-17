"""Three compact original landmarks for Frostkeep's non-walkable perimeter."""
from math import pi,cos,sin

SWATCHES={
    'deep': ('253447',False),'dusk': ('334b5c',False),
    'slate': ('4c6876',False),'frost': ('71959d',False),
    'rim': ('9cc5c7',False),'snow': ('cde0da',False),
    'bronze': ('8c7e61',False),'old_metal': ('526072',False),
    'ice': ('77b5c0',False),'blue': ('53798d',False),
    'light': ('b7edef',True),'aqua': ('77cfd8',True),
}
STONE=('deep','dusk','slate','blue')
FROST=('dusk','slate','frost','ice','rim','slate')
CRYSTAL=('ice','rim','light','slate','ice')


def arch(f):
    # Large balanced silhouette at a distance; the 2.4m opening has real air.
    rows=[(.02,.43,.53),(.23,.48,.51),(.71,.38,.414),(1.84,.35,.399),
          (2.78,.38,.414),(3.20,.43,.425),(3.46,.38,.39)]
    for side in (-1,1):
        x=side*1.91
        f.disc(x,0,0,.19,.52,.60,('slate','dusk','frost'),8,rot=pi/8)
        f.torso([(z,x-side*.12*(z/3.46),0,rx,ry) for z,rx,ry in rows],
                7,FROST,'Stone',pi/7,tri=True)
        f.disc(side*1.805,0,3.13,3.41,.454,.518,
               ('frost','ice','slate'),8,rot=pi/8)
        # Frozen masonry bands, no opacity effects or fake obstruction.
        for z,k in ((.66,1.0),(1.31,.86),(2.17,.90),(2.92,.92)):
            f.disc(x-side*.10*(z/3),0,z,z+.085,.393*k,.435*k,
                   ('dusk','slate','rim'),7,rot=pi/7)
        for outside in (-1,1):
            face_y=-outside*.431
            stone=[(x-side*.21,2.49),(x-side*.196,2.85),(x-side*.046,3.06),
                   (x+side*.166,2.938),(x+side*.209,2.56),(x+side*.070,2.53)]
            f.relief(stone,face_y,.092,('ice','blue','frost'),'rim',outside)
            f.curve([(x-side*.065,face_y-outside*.059,2.632),
                     (x+side*.029,face_y-outside*.099,2.794),
                     (x-side*.009,face_y-outside*.065,2.905)],[.025,.038,.023],'light')
        # Knee braces and edge shards build up solid silhouettes on both sides.
        f.gem((x+side*.225,.031,1.07),(.252,.261,.424),('slate','ice','rim','frost'),5,pi/7)
        f.gem((x-side*.107,-.12,3.412),(.232,.294,.395),('blue','rim','slate','aqua'),5,pi/7)

    for y in (-.37,.37):
        o=1 if y<0 else -1
        for i in range(9):
            a=2.95-i*(2.76/9);b=a-(2.76/9)*.945
            outer=2.23+(i%3)*.053;inner=1.59
            def at(t,r):return (cos(t)*r,3.155+sin(t)*r*.83)
            quad=[at(a,inner),at(a,outer),at(b,outer),at(b,inner)]
            f.relief(quad,y,.182,('slate','frost','ice','blue'),'rim',o)
        outline=[(-.38,4.738),(-.345,5.049),(-.184,5.207),(0,5.302),
                 (.184,5.207),(.345,5.049),(.38,4.738),(.0,4.474)]
        f.relief(outline,y-.095*o,.255,('slate','ice','frost','snow'),'rim',o)
        f.relief([(-.111,4.817),(0,5.040),(.111,4.817),(0,4.648)],
                 y-.277*o,.135,('aqua','ice','light'),None,o)
    # Thicker wedge fills the top ring and leaves an open clear ground gate.
    for i in range(8):
        a=2.95-i*.35
        b=a-.30
        A=(2.198*cos(a),-.31,3.141+1.82*sin(a))
        B=(2.198*cos(b),-.31,3.141+1.82*sin(b))
        taper=1.66
        C=(taper*cos(b),-.28,3.150+1.40*sin(b))
        D=(taper*cos(a),-.28,3.150+1.40*sin(a))
        f.poly([A,B,(B[0],.31,B[2]),(A[0],.31,A[2])],
               ('slate','frost','ice')[i%3],'Stone')
        f.poly([D,C,(C[0],.28,C[2]),(D[0],.28,D[2])],
               ('dusk','blue','slate')[i%3],'Stone')
    f.gem((0,.045,5.045),(.357,.485,.390),('slate','ice','rim','light'),6,pi/8)


def monolith(f):
    f.disc(0,0,0,.22,.829,.696,STONE,7,rot=pi/7)
    f.disc(0,0,.18,.38,.677,.612,FROST,7,rot=pi/7)
    # Deliberately asymmetric face planes break the all-cylinder look.
    f.torso([(.26,-.041,0,.409,.421),(.58,-.051,.03,.631,.514),
             (1.22,.06,.041,.580,.49),(1.86,-.067,.03,.561,.432),
             (2.51,.097,.061,.411,.356),(2.955,.109,.110,.304,.282),
             (3.364,.159,.111,.042,.071)],7,FROST,'Stone',pi/7,tri=True)
    for orientation in (-1,1):
        yy=-orientation*.502
        f.relief([(-.335,1.197),(-.246,1.823),(.109,2.587),(.287,2.031),(.234,1.426),
                  (.032,1.014)],yy,.089,('deep','blue','slate'),'rim',orientation)
        f.curve([(-.173,yy-orientation*.067,1.344),(-.034,yy-orientation*.089,1.699),
                 (.121,yy-orientation*.091,1.824),(.107,yy-orientation*.101,2.151)],
                [.044,.053,.047,.023],('aqua','light','ice'),6)
        for sign in (-1,1):
            f.curve([(sign*.164,yy-orientation*.091,1.635),(sign*.231,yy-orientation*.061,1.787),
                     (sign*.158,yy-orientation*.057,1.948)],[.027,.035,.020],'frost',5)
    for s in (-1,1):
        f.gem((s*.495,.111,1.177),(.343,.309,.667),CRYSTAL,5,pi/8)
        f.gem((s*.633,.019,.797),(.193,.161,.397),('slate','ice','frost'),5,pi/9)
    for x,y,z in [(-.359,-.45,.396),(.337,-.432,.443),(.095,.46,.461)]:
        f.gem((x,y,z),(.134,.21,.214),('deep','dusk','rim','slate'),5,0)


def wind_bell(f):
    f.disc(0,0,0,.113,.322,.291,('deep','slate','rim'),7,rot=pi/7)
    f.disc(0,.025,.113,.197,.256,.243,FROST,7,rot=pi/7)
    for s in (-1,1):
        f.curve([(s*.193,.02,.164),(s*.248,.052,.462),(s*.241,.066,1.319),
                 (s*.220,.041,1.618),(s*.160,.042,1.884)],
                [.061,.052,.048,.057,.042],('old_metal','frost','bronze'),7)
        f.gem((s*.177,.047,1.867),(.094,.078,.19),('rim','ice','bronze'),6,pi/6)
    f.curve([(-.188,.021,1.827),(0,.023,1.923),(.188,.021,1.827)],.051,
            ('frost','rim','slate'),7)
    f.curve([(0,.023,1.88),(0,.017,1.66)],.037,'bronze')
    f.torso([(1.085,0,0,.196,.171),(1.125,0,0,.199,.174),(1.211,0,0,.145,.132),
             (1.416,0,0,.116,.106),(1.546,0,0,.065,.068),(1.662,0,0,.042,.059)],
            8,('bronze','old_metal','rim','slate'),'Stone',pi/8,tri=True)
    f.disc(0,0,1.083,1.134,.205,.18,('rim','snow','bronze'),8,rot=pi/8)
    f.curve([(0,0,1.16),(0,0,.986),(0,0,.805)],[.029,.024,.020],'dusk')
    f.gem((0,0,.766),(.077,.06,.12),('aqua','light','rim'),6,0)
    f.gem((0,.023,1.987),(.087,.079,.109),CRYSTAL,6,pi/6)
    for s in (-1,1):
        f.relief([(s*.098,.353),(s*.14,.635),(s*.093,.791),(s*.044,.535)],
                 -.167,.083,('dusk','frost','slate'),'ice')
    f.curve([(-.063,-.199,.43),(0,-.199,.542),(.065,-.199,.43)],.020,'rim')


ASSETS={'crystal_arch':arch,'ice_monolith':monolith,'wind_bell':wind_bell}
