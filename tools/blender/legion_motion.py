"""Authored arcade motion for the small citadel models. No gameplay authority."""
from math import cos, pi, sin, sqrt

import bpy
from forge_actions import blend, p, sampled_cycle_end, soft_step, stage
from forge_rig import PoseRig
from legion_designs import PROFILES
from court_marshals import KEY as COURT, CLIPS as COURT_CASTS, READIES as COURT_IDLE, performance as court_cast, watch as court_watch
from sky_vanguard import HERO as SKY, cast_pose as sky_cast, change_pose as sky_change, planted_toe
from celestial_duet import DUET, performance as duet_performance, kneel
from field_specialists import SPECIALISTS, pose_pennon, performance as specialist_performance
from field_adepts import FIELD_ADEPTS, performance

FPS=30
CYCLE = {'walk': (.76, .565, .730, .134),
         'run': (.58, .400, .968, .211)}


def stride_scale(key,kind):
    # A royal model's torso is taller, not proportionally faster. Shorten its
    # local stride so pose playback does not race against the authored timing.
    return ({COURT:.83,SKY:.77,'twins':.85,'twins_moon':.85,'captain': .85,'king': .67,'archmage': .85,'paladin': .81,'golem': .69} if kind=='walk' else
            {COURT:.72,SKY:.653,'shieldbearer': .779,'archer': .968,'captain': .716,'king': .473,
             'archmage': .646,'paladin': .629,'golem': .438,'twins':.83,'twins_moon':.83,'banner': .824, 'engineer':.907,'healer': .842,'frost_mage': .787,'fire_mage': .804}).get(key,1.)


def nominal_gaits(key):
    s=PROFILES[key][0]/1.78
    return {kind: (span*stride_scale(key,kind)*s/(round(d*FPS)/FPS*stance))
            for kind,(d,stance,span,lift) in CYCLE.items()}


def default(h):
    shield=h.key in ('shieldbearer','paladin')
    archer=h.key=='archer'
    return p(hip=(0,0,-.047),chest=(4,0,0),head=(-2,0,0),cape=0.,
             r=(-.36,-.113,1.019) if not archer else (-.242,-.351,1.11),
             l=(.337,-.31,1.115) if shield or archer else (.335,-.134,1.007),
             ra=(11,-26,14) if not archer else (2,15,10),
             la=(0,-7,-12) if shield or archer else (13,15,-10),
             lf=(.0,.0,0.),rf=(.0,.0,0.), spread=0.)


def attack(h, t, c):
    is_bow=h.key=='archer'
    shield=h.key=='shieldbearer'
    king=h.key=='king'
    if h.key in DUET:
        load,aiming,release=duet_performance(h)
    elif h.key in SPECIALISTS:
        load,aiming,release=specialist_performance(h)
    elif h.key in FIELD_ADEPTS:
        load,aiming,release=performance(h)
    elif h.key=='archmage':
        load=p(hip=(.01,.047,-.075),chest=(-9,-8,19),head=(5,-5,-16),r=(-.245,-.146,1.427),
               l=(.192,-.344,1.211),ra=(-38,-31,-9),la=(16,24,18),lf=(-.11,0,4),rf=(.08,0,-1),cape=22)
        aiming=p(hip=(.008,.038,-.020),chest=(-16,-9,25),head=(-7,-10,-24),r=(-.271,-.108,1.612),
                 l=(.223,-.368,1.474),ra=(-27,-9,2),la=(-37,18,7),lf=(-.159,0,3),rf=(.103,0,-1),cape=30)
        release=p(hip=(.003,-.06,-.079),chest=(19,6,-17),head=(-9,3,17),r=(-.250,-.377,1.338),
                  l=(.184,-.451,1.300),ra=(27,-24,-22),la=(-9,6,-16),lf=(-.154,0,2),rf=(.110,0,-2),cape=41)
    elif h.key=='paladin':
        load=p(hip=(.033,.053,-.137),chest=(8,8,18),head=(6,-4,-19),r=(-.288,-.183,1.097),
               l=(.305,-.348,1.144),ra=(-11,-32,9),la=(-16,-11,22),lf=(-.131,0,2),rf=(.143,0,-3),cape=-11)
        aiming=p(hip=(.004,.037,-.141),chest=(-12,9,38),head=(-4,-6,-21),r=(-.274,-.211,1.148),
                 l=(.249,-.371,1.374),ra=(16,-37,-19),la=(-38,14,-27),lf=(-.151,0,3),rf=(.164,0,-3),cape=8)
        release=p(hip=(.023,-.059,-.116),chest=(14,-8,-8),head=(-3,6,6),r=(-.281,-.269,1.206),
                  l=(.208,-.465,1.303),ra=(72,-52,39),la=(-11,-26,-19),lf=(-.191,0,3),rf=(.151,0,-2),cape=28)
    elif h.key=='golem':
        load=p(hip=(0,.031,-.202),chest=(16,-5,13),head=(-3,-7,-12),r=(-.478,-.017,1.104),
               l=(.471,-.036,1.103),ra=(11,-46,38),la=(-29,-41,-25),lf=(-.13,0,2),rf=(.142,0,-2),cape=11)
        aiming=p(hip=(0,.009,-.077),chest=(-23,-4,0),head=(22,-4,1),r=(-.338,-.022,1.617),
                 l=(.346,-.047,1.634),ra=(-42,-24,36),la=(-45,25,-37),lf=(-.134,0,3),rf=(.142,0,-3),cape=24)
        release=p(hip=(0,-.098,-.237),chest=(31,-3,4),head=(-10,3,-6),r=(-.286,-.356,1.004),
                  l=(.292,-.371,1.004),ra=(58,-12,35),la=(61,2,-26),lf=(-.181,0,4),rf=(.155,0,-3),cape=32)
    elif is_bow:
        load=p(hip=(0,.022,-.074),chest=(4,-4,11),head=(-5,-6,-7),r=(-.121,-.327,1.129),
               l=(.273,-.378,1.143),ra=(4,19,-41),la=(2,24,17),cape=7,lf=(-.17,0,2),rf=(.09,0,-2))
        aiming=p(hip=(0,.018,-.063),chest=(-3,-4,24),head=(-7,-6,-15),r=(-.112,-.251,1.352),
                 l=(.295,-.434,1.347),ra=(-3,4,-38),la=(-5,23,12),lf=(-.17,0,2),rf=(.10,0,-1),cape=4)
        release=p(hip=(0,-.014,-.078),chest=(8,-2,19),head=(-1,-4,-10),r=(-.302,-.232,1.389),
                  l=(.336,-.426,1.302),ra=(-18,42,-21),la=(5,10,13),lf=(-.17,0,3),rf=(.10,0,-3),cape=17)
    elif shield:
        load=p(hip=(.031,.075,-.109),chest=(-6,5,21),head=(6,-4,-16),r=(-.26,-.12,1.238),
               l=(.32,-.315,1.126),la=(-16,-10,1),ra=(-21,-46,6),cape=9,lf=(-.148,0,-4),rf=(.148,0,0))
        aiming=p(hip=(.006,.049,-.146),chest=(9,5,26),head=(1,-7,-17),r=(-.266,.011,1.362),
                 l=(.21,-.364,1.155),la=(3,10,-27),ra=(-32,-61,3),lf=(-.18,0,-1),rf=(.158,0,-3))
        release=p(hip=(.02,-.107,-.139),chest=(21,-10,-24),head=(-9,8,14),r=(-.231,-.381,1.24),
                  l=(.14,-.449,1.006),la=(16,-11,-26),ra=(57,-27,-42),lf=(-.23,0,3),rf=(.152,0,-2),cape=19)
    elif king:
        load=p(hip=(0,.083,-.083),chest=(-7,3,18),head=(-7,-4,-16),r=(-.31,.020,1.581),
               l=(.23,-.35,1.31),ra=(-55,-32,-27),la=(-8,23,14),cape=13,lf=(-.174,0,1),rf=(.15,0,-2))
        aiming=p(hip=(.01,.07,-.114),chest=(-15,10,30),head=(-3,0,-17),r=(-.25,-.034,1.628),
                 l=(.154,-.37,1.363),ra=(-59,-24,-8),la=(-23,14,21),cape=25,lf=(-.17,0,1),rf=(.15,0,-2))
        release=p(hip=(0,-.093,-.149),chest=(29,-7,-22),head=(-13,2,13),r=(-.21,-.420,1.27),
                  l=(.24,-.366,1.145),ra=(73,-26,-29),la=(13,-6,-17),cape=35,lf=(-.223,0,3),rf=(.15,0,-2))
    else:
        load=p(hip=(-.04,.059,-.096),chest=(-11,-8,36),head=(10,8,-28),r=(-.39,.068,1.249),
               l=(.236,-.281,1.156),ra=(-32,-53,-31),la=(17,16,-15),cape=-10,lf=(-.168,0,1),rf=(.145,0,-2))
        aiming=p(hip=(-.02,.025,-.096),chest=(-14,-7,43),head=(10,2,-33),r=(-.235,.036,1.592),
                 l=(.214,-.32,1.174),ra=(-30,-53,-32),la=(15,15,13),cape=8,lf=(-.176,0,2),rf=(.151,0,-3))
        release=p(hip=(.012,-.094,-.134),chest=(20,7,-31),head=(-8,-6,23),r=(-.06,-.416,1.199),
                  l=(.18,-.31,1.067),ra=(91,-43,27),la=(11,8,-16),cape=32,lf=(-.23,0,0),rf=(.134,0,-3))
    return stage([(0,p()),(.40*c,load),(.76*c,aiming),(c,release),(.12+.88*c,release),
                  (1,p())],t,default(h))


def evaluate(r,clip,t,contact_fraction=0.0,sample_stride=1.0):
    h=r.h
    rest=default(h)
    state=rest.copy()
    if h.key==COURT and clip in COURT_IDLE:
        state=court_watch(h,t,COURT_IDLE.index(clip)+1)
    elif clip=='idle':
        w=sin(2*pi*t)
        state.update(hip=(.009*w,0,-.047+.022*(1-cos(2*pi*t))),chest=(4+3*w,2*w,2.2*w),
                     head=(-2-2*w,1.4*w,-7*w),cape=6*w)
    elif clip in CYCLE:
        _,stance,span,lift=CYCLE[clip];run=clip=='run'
        span*=stride_scale(h.key,clip)*sample_stride
        w=sin(2*pi*t);double=cos(4*pi*t)
        shift={'hip':(.018*w,-.033 if run else -.010,(-.173 if run else -.102)+.025*double),
               'chest':(17 if run else 8,4*w,(-13 if run else -7)*w),
               'head':(-8 if run else -4,-3*w,(5 if run else 3)*w),'cape':(29 if run else 12)+8*w}
        state.update(shift)
        state['lf']=soft_step(t,span,stance,lift);state['rf']=soft_step(t+.5,span,stance,lift)
        factor=.63 if h.key in (*SPECIALISTS,*FIELD_ADEPTS,'shieldbearer','archer','archmage','paladin') else 1
        rx,ry,rz=rest['r'];lx,ly,lz=rest['l']
        state['r']=(rx,ry+.145*w*factor,rz+.073*w)
        state['l']=(lx,ly-.143*w*factor,lz-.045*w)
        state['ra']=blend(rest['ra'],(36,-32,21),.35+.35*w)
        state['la']=blend(rest['la'],(-17,12,-12),.35+.35*w if factor==1 else .19+.19*w)
    elif h.key==COURT and (clip in COURT_CASTS or clip=='attack_1'):
        state=court_cast(h,t,contact_fraction,COURT_CASTS.index(clip)+1 if clip in COURT_CASTS else 1)
    elif h.key==SKY and clip in ('open_single','open_double'):
        state=sky_change(h,t,clip=='open_double')
    elif h.key==SKY and clip in ('attack_1','cast','cast_crosswind','cast_downbeat'):
        state=sky_cast(h,t,contact_fraction,2 if clip=='cast_crosswind' else (3 if clip=='cast_downbeat' else 1))
    elif clip in ('attack_1','cast'):
        state=attack(h,t,contact_fraction)
    elif clip=='kneel':
        state=kneel(h,t)
    elif clip=='hurt':
        state=stage([(0,p()),(.28,p(hip=(.032,.073,-.078),chest=(-25,-7,22),head=(14,4,-20),
             r=(-.415,-.049,1.009),l=(.37,-.182,1.116),ra=(-14,-42,28),cape=-21)),
             (.62,p(hip=(.005,-.011,-.103),chest=(17,4,7),cape=15)),(1,p())],t,rest)
    else:
        drop=p(hip=(.056,.23,-.638),chest=(-58,21,16),head=(15,7,-16),
               r=(-.413,.19,.27),l=(.28,.02,.29),ra=(80,-38,21),la=(-26,12,-39),
               cape=-37,lf=(-.19,0,16),rf=(-.26,0,8),spread=.11)
        state=stage([(0,p()),(.19,p(hip=(.025,.058,-.17),chest=(-29,-11,26),head=(10,7,-6),
                       r=(-.34,.049,1.17),l=(.34,-.359,1.15),cape=-19,lf=(-.18,0,3),rf=(.05,0,-3))),
                     (.54,p(hip=(.044,.119,-.425),chest=(-34,20,19),head=(13,0,-2),
                       r=(-.37,.169,.695),l=(.35,-.118,.673),cape=-24,lf=(-.21,0,6),rf=(-.23,0,9))),
                     (.82,drop),(1,drop)],t,rest)
    r.reset()
    hip=h.v(state['hip']);ang=state['chest']
    ground={}
    for side,sign,key in [('L',1,'lf'),('R',-1,'rf')]:
        bone='Foot.'+side
        fore,lift,pitch=state[key]
        ground[side]=(h.head(bone)+h.v((state['spread']*sign,fore,lift)),pitch)
        if (clip in ('walk','run','idle') or (h.key==COURT and clip in COURT_IDLE)) and lift<.019:
            top=h.head('Thigh.'+side)
            length=(h.tail('Thigh.'+side)-top).length+(h.tail('Shin.'+side)-h.head('Shin.'+side)).length
            horizontal=(ground[side][0].x-top.x-hip.x)**2+(ground[side][0].y-top.y-hip.y)**2
            hip.z=min(hip.z,ground[side][0].z+sqrt(max(.02,(length-.021)**2-horizontal))-top.z)
    r.local('Pelvis',(ang[0]*.22,ang[1]*.34,ang[2]*.35),hip)
    r.local('Chest',(ang[0]*.78,ang[1]*.63,ang[2]*.64))
    hx,hy,hz=state['head']
    r.local('Neck',(hx*.40,hy*.42,hz*.41))
    r.local('Head',(hx*.60,hy*.58,hz*.59))
    for side,sign,hand in [('L',1,'l'),('R',-1,'r')]:
        loc,pitch=ground[side]
        if h.key in (SKY,COURT) and clip=='death':
            # The heavy sabaton settles flat; its extended sole cannot hinge
            # into the floor as if the ankle and toe were a single point.
            pitch*=.22
        r.foot(side,loc,(pitch,0,-sign*4))
        if h.key in (SKY,COURT) and clip in ('walk','run','death'):
            planted_toe(r,h,side,loc,pitch,sign)
        r.local('Toe.'+side,(-pitch*.34,0,0))
        # A downed counterpart's tabard spills forward and long mantle
        # fans back over the floor instead of cutting through the stone.
        spill = max(0,min(1,(t-.15)/.60)) if clip=='death' and h.key in (*DUET,SKY,COURT) else 0
        r.local('Flap.'+side,(-state[hand+'f'][1]*88-78*spill,sign*(4+16*spill),ang[2]*-.19))
        c=state['cape'] + 110*spill
        r.local('Cape.'+side,(-c,sign*c*.23,sign*c*.09))
        r.hand(side,h.v(state[hand]),state[hand+'a'])
    pose_pennon(r,clip,t,contact_fraction)


def bake_legion(h):
    windup=PROFILES[h.key][2]
    durations = {'idle':2.10,'walk':CYCLE['walk'][0],'run':CYCLE['run'][0],
                 'attack_1':windup+.43,'cast':windup+.43,'hurt':.46,'death':1.27}
    if h.key==COURT:
        durations.update({name:windup+.43 for name in COURT_CASTS[1:]})
        durations.update({name:1.60 for name in COURT_IDLE[1:]})
    if h.key==SKY:
        durations.update(cast_crosswind=windup+.43, cast_downbeat=windup+.43, open_single=.50, open_double=.50)
    if h.key in DUET:
        durations['kneel']=.80
    rig=h.rig
    rig.animation_data_create()
    poses=PoseRig(h)
    actions=[]
    for name,duration in durations.items():
        loop=name in ('idle','walk','run') or (h.key==COURT and name in COURT_IDLE)
        authored_end=round(duration*FPS)
        end=sampled_cycle_end(duration,FPS) if loop else authored_end
        sample_stride=end/authored_end if loop else 1.0
        contact=round(windup*FPS) if name in ('attack_1',*COURT_CASTS,'cast_crosswind','cast_downbeat') else None
        action=bpy.data.actions.new(name)
        rig.animation_data.action=action
        action.use_fake_user=True
        frames=set(range(0,end+1,2))|{end}
        if contact is not None:
            frames|={contact-1,contact}
        for n in sorted(frames):
            evaluate(poses,name,n/end,contact/end if contact else 0.,sample_stride)
            poses.key(n+1)
        for curve in action.fcurves:
            for k in curve.keyframe_points:k.interpolation='LINEAR'
        action['loop']=loop
        if contact is not None:
            action['visible_contact_seconds']=contact/FPS
        actions.append(action)
    rig.animation_data.action=None
    for bone in rig.pose.bones:
        bone.matrix_basis.identity()
    return actions
