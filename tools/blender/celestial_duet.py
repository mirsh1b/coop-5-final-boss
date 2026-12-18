"""Original counterpart costumes and downed poses for the two-person encounter."""
from math import cos, sin, tau

DUET = ('twins','twins_moon')
DYES = {
    'twins': ('5a3040','995649','d19a70','db744e','853d3a','f6ca7e','fff0b0'),
    'twins_moon': ('2d3250','59628a','94a7ba','768ac4','43426f','b2d8de','d6f5fb'),
}

def _diadem(f,h,lunar):
    from legion_designs import curve, jewel, plate, shell
    # The masks deliberately have different contours even without any color.
    shell(f,h,[(1.438,0,0,.101,.099),(1.485,0,-.013,.124,.119),
               (1.634,0,-.005,.148,.140),(1.711,0,.012,.123,.114)],8,
          ('crest_dark','wood','dark_metal'),'Head')
    plate(f,h,[(-.157,1.654),(-.084,1.701),(0,1.69),(.103,1.706),
               (.154,1.642),(.113,1.539),(0,1.469),(-.107,1.54)],
          -.108,.056,('metal','trim','metal','crest_dark'),'Head','crest_dark')
    for s in (-1,1):
        curve(f,h,[(s*.024,-.181,1.599),(s*.098,-.147,1.627)],[.013,.013],'void','Head',4)
    if lunar:
        # A long silver crescent grows from one temple; the short opposing
        # ear leaves an unmistakable asymmetric open space above the mask.
        curve(f,h,[(-.10,.038,1.627),(-.207,.035,1.655),(-.276,.053,1.777),
                   (-.236,.070,1.878),(-.156,.085,1.942)],
              [.052,.072,.062,.032,.006],('metal','trim','crest'),'Head',5)
        curve(f,h,[(.098,.023,1.639),(.167,.054,1.705),(.155,.077,1.776)],
              [.056,.044,.006],('metal','trim'),'Head',5)
        jewel(f,h,-.005,-.169,1.657,.027,.063,'Head')
    else:
        # Seven sunbeams sit behind (not through) the face.
        for i in range(7):
            a=(-.13+i*1.26/6)*3.141593
            dx,dz=cos(a),sin(a)
            curve(f,h,[(dx*.14,.065,1.614+dz*.117),(dx*.20,.068,1.614+dz*.188),
                       (dx*.270,.087,1.614+dz*(.309 if i%2 else .26))],
                  [.034,.046,.006],('trim','metal','crest'),'Head',4)
        jewel(f,h,0,-.183,1.655,.045,.042,'Head')

def _disc(f,h,lunar):
    from legion_designs import curve, jewel
    r='Hand.R'; x,y,z=-.789,-.163,1.228
    if lunar:
        # Crescent lantern with a free luminous bead in the hollow.
        curve(f,h,[(x+.066,y,z+.322),(x-.122,y,z+.292),(x-.230,y+.007,z+.155),
                   (x-.218,y+.010,z-.028),(x-.102,y,z-.172),(x+.061,y,z-.186),
                   (x+.171,y,z-.119)],
              [.006,.050,.073,.080,.069,.038,.006],('trim','metal','crest','metal'),r,6)
        jewel(f,h,x-.023,y-.019,z+.077,.064,.109,r)
        curve(f,h,[(x-.044,y,z-.014),(x-.123,y,z-.093)],[.021,.028],'metal',r,5)
    else:
        # A pierced round astrolabe, not a solid shield. Gaps remain legible
        # in front, above or behind the tall bosses.
        loop=[(x+cos(tau*i/12)*.230,y,z+.073+sin(tau*i/12)*.263) for i in range(13)]
        curve(f,h,loop,.025,('trim','metal','trim'),r,5)
        for i in range(4):
            a=tau*i/4+.22
            dx,dz=cos(a),sin(a)
            curve(f,h,[(x+.065*dx,y,z+.073+.065*dz),(x+.225*dx,y,z+.073+.259*dz),
                       (x+.281*dx,y,z+.073+.309*dz)],[.017,.026,.008],('metal','trim'),r,5)
        jewel(f,h,x,y-.016,z+.073,.087,.113,r)

def costume(f,h):
    from legion_designs import boots, curve, jewel, plate, shell
    lunar=h.key=='twins_moon'
    boots(f,h)
    shell(f,h,[(.730,0,.02,.22,.151),(.844,0,.018,.235,.176),
               (.968,0,.012,.206,.148)],8,('cloth','crest_dark','cloth_high'),'Pelvis')
    shell(f,h,[(.933,0,.014,.219,.154),(1.008,0,.010,.237,.181),
               (1.234,0,.016,.274,.197),(1.324,0,.015,.296,.170),(1.423,0,.014,.182,.123)],8,
          ('cloth','crest_dark','metal','crest'),'Chest')
    shell(f,h,[(.858,0,.005,.235,.166),(.916,0,.005,.228,.164)],8,('trim','metal','cloth'),'Pelvis')
    plate(f,h,[(-.226,1.306),(0,1.4),(.226,1.306),(.153,1.183),(0,1.098),(-.153,1.183)],
          -.143,.046,('metal','crest','crest_dark'),'Chest','trim')
    jewel(f,h,0,-.211,1.264,.062,.086 if lunar else .067,'Chest')
    for side,s in [('L',1),('R',-1)]:
        upper,fore,hand='UpperArm.'+side,'Forearm.'+side,'Hand.'+side
        a,b,c=h.head(upper),h.head(fore),h.head(hand)
        f.limb(a,b,h.m(.091),h.m(.078),('cloth','crest_dark','cloth_high'),upper,6,.83)
        f.tube([(b,h.m(.080),h.m(.073)),(b.lerp(c,.43),h.m(.094),h.m(.074)),
                (b.lerp(c,.91),h.m(.069),h.m(.060))],6,('trim','metal','crest_dark'),fore)
        f.orb(c,(h.m(.065),h.m(.062),h.m(.066)),6,('metal','wood','cloth'),hand,segments=3)
        if lunar:
            # One rising fin and one falling shoulder-guard carry around the corner.
            tip=1.553 if s==1 else 1.370
            plate(f,h,[(s*.208,1.386),(s*.341,1.430),(s*.444,tip),
                       (s*.411,1.276),(s*.285,1.185)],-.058,.101,
                  ('trim','metal','crest'),upper,'crest_dark')
            hem=.42 if s==1 else .635
            plate(f,h,[(s*.022,.899),(s*.235,.911),(s*.286,.673),(s*.221,hem),
                       (s*.118,hem+.118),(s*.057,.63)],-.139,.036,
                  ('crest_dark','cloth_high','metal'),'Flap.'+side,'trim')
            plate(f,h,[(s*.012,1.373),(s*.231,1.363),(s*.304,1.129),
                       (s*.318,hem+.073),(s*.207,hem-.043),(s*.035,.738)],
                  .19,.028,('crest','crest_dark','cloth_high'),'Cape.'+side,'crest_dark',outward=1)
        else:
            for i in range(2):
                q=.017*i
                plate(f,h,[(s*(.196+q),1.41-.079*i),(s*(.341+q),1.431-.079*i),
                           (s*(.422+q),1.352-.079*i),(s*(.350+q),1.278-.079*i),(s*(.236+q),1.31-.079*i)],
                      -.065-.018*i,.096,('trim','metal','crest','metal'),upper,'trim')
            plate(f,h,[(s*.022,.895),(s*.231,.924),(s*.295,.679),
                       (s*.231,.533),(s*.111,.583),(s*.045,.729)],
                  -.146,.041,('crest','metal','crest_dark'),'Flap.'+side,'trim')
            plate(f,h,[(s*.016,1.371),(s*.282,1.39),(s*.351,1.097),
                       (s*.339,.706),(s*.167,.592),(s*.036,.772)],
                  .19,.03,('crest','crest_dark','cloth_high'),'Cape.'+side,'trim',outward=1)
    _diadem(f,h,lunar)
    _disc(f,h,lunar)

def performance(h):
    from forge_actions import p
    if h.key=='twins_moon':
        return [p(hip=(.013,.038,-.131),chest=(9,4,-12),head=(4,0,10),r=(-.40,-.12,1.10),
                  l=(.16,-.25,1.31),ra=(4,-28,-18),la=(-19,16,-14),lf=(-.10,0,1),rf=(.10,0,-1),cape=-7),
                p(hip=(.025,.027,-.116),chest=(-8,7,-22),head=(3,2,18),r=(-.43,-.048,1.47),
                  l=(.15,-.28,1.36),ra=(-31,-39,-18),la=(-11,11,-19),lf=(-.14,0,1),rf=(.12,0,-1),cape=15),
                p(hip=(-.027,-.08,-.197),chest=(19,-7,26),head=(-6,3,-18),r=(-.21,-.415,1.029),
                  l=(.46,-.20,1.457),ra=(68,-21,-17),la=(-12,17,29),lf=(-.2,0,2),rf=(.09,0,0),cape=23)]
    return [p(hip=(-.017,.045,-.107),chest=(8,-5,9),head=(4,2,-7),r=(-.26,-.26,1.155),
              l=(.135,-.252,1.23),ra=(-4,-16,11),la=(-13,14,9),lf=(-.096,0,2),rf=(.09,0,0),cape=-6),
            p(hip=(-.016,.031,-.084),chest=(-8,-7,19),head=(-5,2,-14),r=(-.34,-.24,1.392),
              l=(.123,-.34,1.351),ra=(-14,-30,10),la=(-19,16,12),lf=(-.125,0,2),rf=(.1,0,0),cape=9),
            p(hip=(.027,-.065,-.076),chest=(-3,4,-16),head=(-8,1,13),r=(-.535,-.28,1.49),
              l=(.384,-.371,1.264),ra=(-2,9,24),la=(-24,12,16),lf=(-.167,0,3),rf=(.123,0,-1),cape=19)]

def kneel(h,t):
    from forge_actions import p, stage
    from legion_motion import default
    lunar=h.key=='twins_moon'
    # Remains upright on one knee with the emblazoned hand at the chest. Unlike
    # death there is no fall onto the back and no clock after the pose settles.
    rest=default(h)
    catch=p(hip=(.012,.025,-.174),chest=(25,-3,8),head=(17,2,-4),
            r=(-.30,-.26,1.014),l=(.35,-.24,.906),ra=(14,-14,8),la=(17,9,-9),
            lf=(-.134,0,7),rf=(.101,0,4),cape=8)
    held=p(hip=(.025,.020,-.404),chest=(15,5,-12 if lunar else 10),
           head=(17,1,7 if lunar else -6),r=(-.18,-.286,.928),l=(.35,-.26,.542),
           ra=(-3,-8,14),la=(29,6,-14),lf=(-.220,0,0),rf=(.240,.124,32),cape=-4)
    return stage([(0,p()),(.35,catch),(.82,held),(1,held)],t,rest)
