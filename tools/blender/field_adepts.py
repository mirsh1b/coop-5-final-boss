"""Original field-infantry costumes and casting performances for the elemental and healing orders.

Their combat profile, targeting, physical scale and cast timer remain the game's.
"""
from math import cos, sin, tau

FIELD_ADEPTS = ('fire_mage', 'frost_mage', 'healer')


def costume(f, h):
    from legion_designs import boots, curve, jewel, plate, shell
    fire = h.key == 'fire_mage'
    frost = h.key == 'frost_mage'
    boots(f,h)
    # Compact layered coat: open skirt, so the planted feet remain visible.
    shell(f,h,[(.72,0,.01,.19,.14),(.84,0,.02,.23,.17),(.97,0,.02,.19,.13)],
          8,('cloth','cloth_high','crest_dark'),'Pelvis')
    shell(f,h,[(.92,0,.02,.19,.14),(1.08,0,.015,.25,.175),
               (1.29,0,.02,.28,.16),(1.42,0,.01,.18,.12)],8,
          ('cloth','crest_dark','cloth_high','crest'),'Chest')
    shell(f,h,[(.86,0,.01,.238,.16),(.92,0,.01,.23,.16)],8,('wood','trim'),'Pelvis')
    shell(f,h,[(1.25,0,.015,.31,.20),(1.33,0,.016,.32,.195),
               (1.43,0,.01,.18,.13)],9,('crest','crest_dark','trim','crest'),'Chest')
    for side,s in [('L',1),('R',-1)]:
        upper,fore,hand='UpperArm.'+side,'Forearm.'+side,'Hand.'+side
        a,b,c=h.head(upper),h.head(fore),h.head(hand)
        f.limb(a,b,h.m(.091),h.m(.083),('cloth','cloth_high','crest'),upper,6,.86)
        f.tube([(b,h.m(.077),h.m(.069)),(b.lerp(c,.70),h.m(.095),h.m(.083)),
                (b.lerp(c,.88),h.m(.101),h.m(.082))],6,('crest_dark','crest','trim'),fore)
        f.orb(c,(h.m(.060),h.m(.060),h.m(.067)),6,('wood','face','cloth'),hand,segments=3)
        # Colored strips follow the feet instead of becoming a static skirt.
        pts = [(s*.044,.91),(s*.232,.935),(s*.26,.70),(s*.235,.47),
               (s*.110,.36 if fire else .39),(s*.038,.50)]
        plate(f,h,pts,-.145,.03,('crest','cloth_high','crest_dark'),'Flap.'+side,'trim')
        back=[(s*.032,1.34),(s*.245,1.36),(s*.293,.95),(s*.231,.63 if fire else .46),
              (s*.095,.71 if fire else .52),(s*.022,1.10)]
        plate(f,h,back,.18,.028,('cloth_high','crest','crest_dark'),'Cape.'+side,'cloth',outward=1)
    # Brow and face deliberately contrast with each order's crest from above.
    shell(f,h,[(1.435,0,0,.11,.11),(1.51,0,-.015,.145,.145),
               (1.66,0,.008,.155,.14),(1.715,0,.018,.116,.114)],8,
          ('cloth_high','cloth','crest_dark'),'Head')
    plate(f,h,[(-.125,1.62),(0,1.683),(.125,1.62),(.093,1.509),
               (0,1.477),(-.093,1.509)],-.105,.028,('face','wood','void'),'Head','cloth')
    for s in (-1,1):
        curve(f,h,[(s*.028,-.166,1.588),(s*.096,-.147,1.605)],[.017,.010],'glyph','Head',4)
    if fire:
        # Copper chimney cap and three ember shutters.
        shell(f,h,[(1.63,0,.01,.205,.157),(1.68,0,.018,.173,.155),
                   (1.79,-.014,.06,.147,.122),(1.81,-.014,.06,.154,.124)],7,
              ('crest_dark','metal','trim','crest'),'Head')
        for dx in [-.062,0,.062]:
            plate(f,h,[(dx-.010,1.691),(dx+.011,1.699),(dx+.024,1.752),
                       (dx+.003,1.743)],-.118,.014,'glyph','Head')
        jewel(f,h,0,-.226,1.29,.063,.078,'Chest')
        plate(f,h,[(-.11,1.14),(.08,1.18),(.13,1.08),(0,1.035)],-.164,.022,'crest','Chest','trim')
    elif frost:
        # Split hood and asymmetric swept-back shale crest. These are solid facets,
        # not overlapping transparent ice cards, so the profile reads in a crowd.
        shell(f,h,[(1.62,0,.03,.175,.174),(1.70,0,.044,.191,.171),
                   (1.775,.017,.081,.156,.113),(1.83,.045,.147,.079,.049)],
              5,('crest_dark','cloth_high','metal','crest'),'Head')
        for side in (-1,1):
            plate(f,h,[(side*.108,1.66),(side*.178,1.748),
                       (side*(.245 if side==-1 else .199),1.87 if side==-1 else 1.81),
                       (side*.069,1.744)],-.046,.055,
                  ('cloth_high','metal','crest'),'Head','trim')
            plate(f,h,[(side*.237,1.384),(side*.335,1.395),(side*.303,1.278),
                       (side*.241,1.193),(side*.205,1.307)],-.088,.080,
                  ('metal','crest','trim'),'Chest','crest_dark')
        jewel(f,h,0,-.224,1.305,.047,.097,'Chest')
    else:
        # A soft ivory cap, split green stole and the bellkeeper's field satchel.
        shell(f,h,[(1.65,0,.01,.184,.146),(1.70,0,.015,.20,.156),
                   (1.77,.018,.026,.148,.118),(1.80,.032,.04,.055,.061)],8,
              ('cloth_high','trim','cloth_high','crest'),'Head')
        for s in (-1,1):
            plate(f,h,[(s*.081,1.405),(s*.154,1.366),(s*.127,1.093),
                       (s*.070,1.036),(s*.048,1.115)],-.172,.034,'crest','Chest','trim')
        shell(f,h,[(.81,.20,.08,.096,.065),(.85,.21,.08,.12,.083),(.98,.20,.08,.11,.082)],
              6,('wood','trim','cloth'),'Pelvis')
        jewel(f,h,.215,-.004,.923,.039,.037,'Pelvis')
    bone='Hand.R';q=h.head(bone)/h.size;x=q.x/h.wide;y=q.y;z=q.z
    curve(f,h,[(x,y-.08,z-.61),(x,y-.09,z-.30),(x,y-.105,z+.19),(x,y-.105,z+.40)],
          [.029,.031,.033,.039],('wood','trim','crest_dark'),bone,6)
    if fire:
        # A suspended faceted coal within an open brazier; real negative space.
        for s in (-1,1):
            curve(f,h,[(x,y-.103,z+.36),(x+s*.131,y-.117,z+.46),
                       (x+s*.143,y-.107,z+.65),(x+s*.087,y-.10,z+.74)],
                  [.032,.031,.026,.009],('metal','trim','crest_dark'),bone,5)
        jewel(f,h,x,y-.137,z+.54,.078,.115,bone)
    elif frost:
        # The two unjoined tines enclose air; a faceted shard sprouts below.
        for side in (-1,1):
            n=.145 if side<0 else .094
            curve(f,h,[(x,y-.105,z+.33),(x+side*.074,y-.107,z+.44),
                       (x+side*n,y-.103,z+.57),(x+side*(n+.025),y-.09,z+.79 if side<0 else z+.68)],
                  [.041,.057,.044,.006],('crest','metal','glyph','crest'),bone,4)
        jewel(f,h,x,y-.119,z+.46,.038,.112,bone,'trim')
    else:
        # Circular crook and a contrasting hanging bell rather than an attack tip.
        ring=[]
        for i in range(13):
            a = tau*i/12
            ring.append((x+cos(a)*.16,y-.11,z+.55+sin(a)*.16))
        curve(f,h,ring,.023,('trim','metal','trim'),bone,5)
        shell(f,h,[(z+.442,x,y-.116,.065,.061),(z+.480,x,y-.116,.047,.044),
                   (z+.532,x,y-.116,.029,.026)],6,'glyph',bone)
        curve(f,h,[(x,y-.11,z+.532),(x,y-.109,z+.69)],[.009,.010],'trim',bone,4)


def performance(h):
    """Gather / strongest anticipation / contact for the existing action clock."""
    from forge_actions import p
    if h.key == 'frost_mage':
        # Angle the tuning fork away, gather the free hand against the chest;
        # turn sideways into a hard low jab, as distinct from the fire backswing.
        return [p(hip=(.015,.040,-.115),chest=(7,4,-10),head=(4,0,9),r=(-.40,-.12,1.18),
                  l=(.16,-.26,1.30),ra=(-7,-40,-19),la=(-24,18,-15),lf=(-.12,0,1),rf=(.08,0,-1),cape=-8),
                p(hip=(.015,.046,-.093),chest=(-5,4,-24),head=(-2,1,16),r=(-.47,-.02,1.37),
                  l=(.11,-.26,1.37),ra=(-22,-42,-37),la=(-27,12,-24),lf=(-.15,0,1),rf=(.11,0,0),cape=9),
                p(hip=(-.025,-.067,-.162),chest=(16,2,23),head=(-6,-3,-18),r=(-.245,-.475,1.085),
                  l=(.405,-.17,1.32),ra=(68,-18,-12),la=(-17,16,24),lf=(-.17,0,1),rf=(.11,0,0),cape=17)]
    if h.key == 'healer':
        # A low shared offering opens into a lifted, outward bell signal.
        return [p(hip=(0,.03,-.12),chest=(12,0,0),head=(9,1,1),r=(-.24,-.26,1.06),
                  l=(.16,-.33,1.04),ra=(0,-12,-6),la=(-10,12,4),cape=-6),
                p(hip=(0,.015,-.098),chest=(12,-3,8),head=(6,2,-6),r=(-.40,-.23,1.075),
                  l=(.15,-.34,1.16),ra=(24,-16,-7),la=(-5,4,-18),lf=(-.09,0,1),rf=(.08,0,0),cape=3),
                p(hip=(.015,-.035,-.035),chest=(-5,5,-8),head=(-9,-2,7),r=(-.58,-.26,1.49),
                  l=(.46,-.34,1.42),ra=(-7,-13,10),la=(-35,8,24),lf=(-.10,0,1),rf=(.08,0,0),cape=18)]
    # Draw the coal up on the staff side, plant the front foot, cast across the body.
    return [p(hip=(-.03,.04,-.13),chest=(13,-7,14),head=(-4,3,-8),r=(-.36,.00,1.13),
              l=(.16,-.31,1.20),ra=(-12,-31,-10),la=(-4,22,16),lf=(-.11,0,2),rf=(.10,0,0),cape=-6),
            p(hip=(-.02,.04,-.05),chest=(-15,-4,30),head=(-6,3,-22),r=(-.31,-.02,1.62),
              l=(.21,-.35,1.35),ra=(-28,-25,7),la=(-21,17,12),lf=(-.14,0,3),rf=(.10,0,-1),cape=22),
            p(hip=(.02,-.08,-.14),chest=(22,8,-27),head=(-8,2,16),r=(-.15,-.43,1.23),
              l=(.32,-.32,1.19),ra=(59,-25,-23),la=(-12,9,16),lf=(-.19,0,2),rf=(.11,0,-1),cape=28)]


def bake_two_surfaces(actor):
    """Collapse solid dies into vertex paint; tiny glyphs keep their own emissive paint."""
    import bpy
    mesh = actor.data
    mats = list(mesh.materials)
    glyph = next(m for m in mats if m.name == 'glyph')
    layer = mesh.color_attributes.new(name='FieldDye',type='BYTE_COLOR',domain='CORNER')
    mesh.color_attributes.active_color = layer
    slots = []
    for p in mesh.polygons:
        old = mats[p.material_index]
        rgba = old.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value[:]
        for loop in p.loop_indices:
            layer.data[loop].color = (1,1,1,1) if old == glyph else rgba
        slots.append(1 if old == glyph else 0)
    paint=bpy.data.materials.new('Field cloth and metal');paint.use_nodes=True
    principled=paint.node_tree.nodes.get('Principled BSDF')
    principled.inputs['Roughness'].default_value=.79
    principled.inputs['Metallic'].default_value=.12
    attribute=paint.node_tree.nodes.new('ShaderNodeVertexColor');attribute.layer_name='FieldDye'
    paint.node_tree.links.new(attribute.outputs['Color'],principled.inputs['Base Color'])
    mesh.materials.clear();mesh.materials.append(paint);mesh.materials.append(glyph)
    for p,idx in zip(mesh.polygons,slots,strict=True):p.material_index=idx
