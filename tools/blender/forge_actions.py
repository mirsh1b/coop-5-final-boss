"""Baked in-place actuation and planted gait for the source Blender rigs.

Pose timing is cartoon fantasy anticipation/settle. Runtime moves the root.
"""
from math import pi, sin, cos, sqrt
import bpy
from mathutils import Vector
from forge_rig import PoseRig
from creature_motion import drake_pose,slime_pose

# Seconds, loop. Engineers use these timings for in-place speed matching.
CLIPS={
 'idle':(2.40,True),'walk':(.90,True),'run':(.66,True),
 'attack_1':(.70,False),'attack_2':(.84,False),'attack_3':(1.02,False),
 'special':(1.08,False),'cast':(.96,False),'jump':(.78,False),'land':(.44,False),
 'dash':(.49,False),'hurt':(.47,False),'death':(1.56,False),'transform':(1.52,False),
 'revive':(1.42,False),'ultimate':(1.65,False),
}


# Authored contact beats in seconds, matched to the combat director's normal
# wind-ups. The remaining clip length is recovery, not a faster global pose.
IMPACTS={
 'vulkan':{'attack_1':.15,'attack_2':.15,'attack_3':.15,'special':.15,'cast':.20,'ultimate':.46},
 'mortis':{'attack_1':.15,'attack_2':.15,'attack_3':.15,'special':.20,'cast':.24,'ultimate':.50},
 'gromm':{'attack_1':.15,'attack_2':.15,'attack_3':.19,'special':.18,'cast':.18,'ultimate':.19},
 'zevron':{'attack_1':.15,'attack_2':.15,'attack_3':.15,'special':.15,'cast':.15,'ultimate':.40},
 'drakar':{'attack_1':.15,'attack_2':.15,'attack_3':.15,'special':.15,'cast':.15,'ultimate':.55},
 'glups':{'attack_1':.15,'attack_2':.15,'attack_3':.15,'special':.15,'cast':.15,'ultimate':.25},
}
POSE_CONTACT={'attack_1':.52,'attack_2':.52,'attack_3':.58,'special':.62,'cast':.70,'ultimate':.64}


def timing(actor,clip,t,duration):
    marker=IMPACTS.get(actor,{}).get(clip)
    if marker is None:return t
    raw=POSE_CONTACT[clip];target=marker/duration
    if t<=target:return t*raw/target
    return raw+(t-target)*(1-raw)/(1-target)


def clamp(x,lo=0,hi=1):return min(hi,max(lo,x))
def smooth(t):t=clamp(t);return t*t*(3-2*t)
def blend(a,b,j):
    if isinstance(a,tuple):return tuple(u+(v-u)*j for u,v in zip(a,b,strict=True))
    return a+(b-a)*j


def stage(keyframes,t,rest):
    for (t0,a),(t1,b) in zip(keyframes,keyframes[1:]):
        if t<=t1:
            f=smooth((t-t0)/(t1-t0))
            return {k:blend(a.get(k,v),b.get(k,v),f) for k,v in rest.items()}
    return rest|keyframes[-1][1]


def p(**kw):return kw


def action_table(actor):
    sorcerer=actor in ('mortis','zevron')
    cast_open=p(torso=(-14,-8,22),r=(-1.51,-.23,2.91),ra=(-12,-6,8),l=(1.37,-.46,3.48),
                la=(22,5,-27),head=(-13,0,-8),wings=18,cloak=14)
    cast_release=p(torso=(19,3,-16),hip=(.0,-.18,-.21),r=(-1.37,-.57,2.70),ra=(16,-9,-13),
                   l=(.62,-1.57,3.18),la=(-42,18,30),head=(14,-4,13),wings=-20,cloak=27)
    invoke_up=p(hip=(0,-.05,-.16),torso=(-17,4,-19),r=(-1.34,-.65,3.71),ra=(-18,-12,-21),
                l=(1.13,-.52,3.79),la=(29,18,2),head=(-21,0,14),wings=27,cloak=30)
    strike_high=p(hip=(.15,-.16,-.31),torso=(24,10,-31),r=(.25,-1.56,2.69),ra=(72,46,-20),
                  l=(-.07,-1.03,2.72),la=(33,20,15),head=(18,-7,15),grip=.92,wings=-30,cloak=45)
    blaze_wind=p(hip=(-.13,.18,-.10),torso=(-19,-12,44),r=(-1.36,.16,3.87),ra=(-35,-69,9),
                 l=(.89,-.55,3.15),head=(-9,7,-31),grip=.58,wings=25,cloak=-19)
    attack1=[(0,p()),(.31,cast_open if sorcerer else blaze_wind),(.52,cast_release if sorcerer else strike_high),
             (.70,p(torso=(13,9,-9),hip=(.05,-.15,-.21),r=(-.28,-1.30,2.45),ra=(53,27,-30),
                    l=(.44,-.79,2.41),grip=.45,cloak=24) if not sorcerer else cast_release), (1,p())]
    attack2=[(0,p()),(.30,p(torso=(-9,9,-28),hip=(.27,.03,-.14),r=(-.69,-.61,3.35),ra=(41,58,10),
                    l=(.95,-.92,3.7),grip=.48,wings=22,cloak=-24)),
             (.52,p(torso=(19,-14,39),hip=(-.17,-.13,-.19),r=(-1.67,-1.12,3.20),ra=(49,-74,-15),
                    l=(1.27,-1.21,3.03),la=(-42,5,-31),head=(11,0,-20),wings=-18,cloak=34,grip=.13)),
             (.72,p(torso=(11,8,12),r=(-1.32,-.97,2.79),ra=(28,-51,0),l=(.78,-1.02,2.97),cloak=18)),(1,p())]
    attack3=[(0,p()),(.25,p(hip=(0,.17,-.26),torso=(-25,1,-6),r=(-.38,-.17,3.96),ra=(-67,-19,-28),
                    l=(.53,-.42,3.76),grip=.48,head=(-20,0,6),wings=30,cloak=18)),
             (.43,invoke_up),(.58,strike_high if not sorcerer else cast_release),
             (.70,p(hip=(0,-.12,-.43),torso=(36,5,-5),r=(-.36,-1.26,2.23),ra=(101,-6,7),l=(.33,-1.13,2.22),
                    grip=.63,head=(21,0,-3),wings=-23,cloak=32) if not sorcerer else cast_release),(.86,p(hip=(0,0,-.15),cloak=18)),(1,p())]
    cast=[(0,p()),(.25,p(torso=(-10,-5,-15),r=(-1.2,-.25,3.3),ra=(-24,-9,11),l=(.75,-1.0,3.74),la=(28,4,-5),wings=15)),
          (.52,cast_open if not sorcerer else invoke_up),(.70,cast_release),(1,p())]
    special=[(0,p()),(.22,p(hip=(0,.05,-.22),torso=(17,-9,-10),r=(-1.0,-1.04,2.1),ra=(55,-14,-8),
                     l=(.81,-1.16,2.69),la=(-10,-18,20),wings=-26,cloak=24)),
             (.44,invoke_up),(.62,p(torso=(8,13,13),r=(-1.62,-1.08,3.23),ra=(35,-48,-23),l=(1.41,-1.08,3.44),
                                    la=(-37,4,-23),wings=33,cloak=31)),(.83,cast_release),(1,p())]
    jump=[(0,p()),(.22,p(hip=(0,.11,-.38),torso=(21,-4,3),r=(-1.37,-.52,2.4),ra=(34,-24,-11),
                         l=(1.31,-.63,2.31),wings=-24,cloak=16)),
          (.43,p(hip=(0,.01,-.04),torso=(-15,7,10),r=(-1.17,-.88,3.05),ra=(-49,-45,13),
                 l=(1.28,-.38,3.18),feet=(.43,.65),spread=.055,head=(-15,-7,0),wings=36,cloak=44)),
          (.68,p(hip=(0,-.08,-.15),torso=(12,-6,-9),r=(-.82,-1.05,3.16),ra=(29,-31,7),
                 l=(1.04,-.90,3.02),feet=(.25,.42),spread=.16,wings=20,cloak=34)),
          (1,p(hip=(0,-.03,-.13),torso=(14,0,0),cloak=19))]
    dash=[(0,p()),(.2,p(hip=(0,.17,-.30),torso=(24,1,5),r=(-1.14,-.71,2.33),ra=(15,-65,6),
                        l=(1.15,-.27,2.39),offset_l=-.58,offset_r=.40,wings=-22,cloak=32)),
          (.52,p(hip=(0,-.36,-.26),torso=(49,-15,9),r=(-1.21,.29,2.95),ra=(-40,-72,-3),
                 l=(.81,-1.01,2.79),feet=(.35,.13),offset_l=.53,offset_r=-.44,wings=-21,cloak=50)),
          (.78,p(hip=(0,-.10,-.29),torso=(28,-8,8),r=(-1.19,-.79,2.37),ra=(43,-32,-3),
                 l=(1.03,-.81,2.72),offset_l=.53,offset_r=-.37,cloak=32)),(1,p())]
    land=[(0,p(hip=(0,-.03,-.11))),(.30,p(hip=(0,-.25,-.45),torso=(42,-4,7),r=(-.96,-1.05,2.48),
              ra=(58,-32,0),l=(.89,-.99,2.11),wings=-17,cloak=36,spread=.10)),(.68,p(hip=(0,-.10,-.21),torso=(14,9,4),cloak=23)),(1,p())]
    hurt=[(0,p()),(.27,p(hip=(.21,.21,-.12),torso=(-22,-18,17),r=(-1.60,.28,2.74),
              ra=(-34,-45,50),l=(1.37,-.32,3.48),la=(40,-15,14),head=(-25,11,-12),wings=-31,cloak=19)),
          (.65,p(hip=(-.13,.06,-.19),torso=(17,12,-13),r=(-1.26,-.57,2.54),ra=(35,-22,15),l=(.95,-.53,2.85),cloak=-8)),(1,p())]
    fall=p(hip=(-.25,-.44,-1.05),torso=(72,-37,-18),head=(31,13,10),r=(-1.37,-.61,1.52),ra=(89,-73,4),
           l=(1.03,-1.43,.51),la=(-58,27,-45),feet=(.0,.025),offset_l=.7,offset_r=.92,spread=.17,
           wings=-42,cloak=21)
    death=[(0,p()),(.21,p(hip=(.04,.19,-.32),torso=(-26,12,-17),r=(-1.31,-.45,2.13),ra=(28,-61,7),
                        l=(1.31,-.64,2.80),head=(-30,7,12),wings=28,cloak=16)),
           (.50,p(hip=(.08,-.23,-.67),torso=(36,-17,-12),r=(-1.41,-.70,1.78),ra=(49,-52,-10),
                  l=(.97,-1.01,1.23),offset_l=.22,offset_r=.52,head=(26,6,8),cloak=44)),(.82,fall),(1,fall)]
    transform=[(0,p()),(.21,p(hip=(0,-.07,-.46),torso=(29,0,-4),r=(-.74,-.91,2.24),ra=(35,-21,15),
                             l=(.79,-.91,2.47),la=(37,-11,-19),cloak=24,wings=-38,head=(28,0,12),spread=.10)),
               (.46,p(hip=(0,0,-.03),torso=(-19,2,13),r=(-1.42,-.48,3.38),ra=(-36,-40,11),
                      l=(1.49,-.48,3.49),la=(20,27,-25),wings=53,head=(-29,0,-8),spread=.12,cloak=48,crown=.18)),
               (.68,p(hip=(0,0,-.14),torso=(-10,-4,-15),r=(-1.34,-.71,3.31),ra=(29,-32,-9),
                      l=(1.54,-.46,3.23),la=(-4,-12,-16),wings=31,cloak=32,crown=.13)),(1,p())]
    revive=[(0,fall),(.28,p(hip=(-.09,-.30,-.86),torso=(44,-17,-5),r=(-1.25,-.74,1.61),ra=(26,-29,5),
                             l=(.90,-1.14,.88),offset_l=.22,offset_r=.80,cloak=21,wings=-17)),
            (.67,p(hip=(0,-.19,-.31),torso=(13,6,9),r=(-1.40,-.57,2.36),ra=(30,-28,3),l=(1.28,-.68,2.70),wings=22,cloak=32)),(1,p())]
    ultimate=[(0,p()),(.21,p(hip=(0,-.02,-.34),torso=(21,9,-16),r=(-.98,.09,2.51),ra=(-50,-49,10),
                              l=(.77,-.78,2.95),head=(14,0,-7),wings=-20,cloak=21)),
              (.49,p(hip=(.0,.04,-.08),torso=(-22,-7,14),r=(-.91,-.43,4.1),ra=(-15,-19,10),
                      l=(1.23,-.53,4.02),la=(24,11,-9),head=(-32,0,-8),wings=56,cloak=35,crown=.23)),
              (.64,p(hip=(0,-.18,-.32),torso=(21,4,0),r=(-1.39,-.84,3.00),ra=(32,-48,-9),
                      l=(1.46,-1.16,3.35),la=(-32,11,-12),head=(18,0,-5),wings=44,cloak=43,crown=.20)),
              (.79,cast_release if sorcerer else strike_high),(1,p())]
    if actor=='gromm':
        # A rock colossus uses independent massive fists, not a sword pose.
        cock_r=p(hip=(-.09,.18,-.31),torso=(-7,10,35),r=(-1.92,.44,3.32),ra=(-29,-17,12),
                 l=(1.29,-.90,2.84),head=(-7,-4,-16),spread=.13,cloak=-8)
        cock_l=p(hip=(.11,.16,-.29),torso=(-9,-10,-37),r=(-1.29,-.87,2.84),
                 l=(1.93,.42,3.31),la=(41,18,-11),head=(-7,6,16),spread=.13,cloak=-8)
        punch_r=p(hip=(.09,-.21,-.33),torso=(20,-8,-28),r=(-.55,-1.82,3.15),ra=(9,23,32),
                  l=(1.44,-.25,2.46),head=(9,-3,14),spread=.14,offset_l=-.25,offset_r=.25,wings=13)
        punch_l=p(hip=(-.10,-.21,-.34),torso=(21,12,27),r=(-1.44,-.24,2.45),
                  l=(.56,-1.82,3.15),la=(6,-23,-32),head=(9,4,-13),spread=.14,offset_l=.25,offset_r=-.25,wings=11)
        raised=p(hip=(0,.10,-.12),torso=(-20,0,3),r=(-1.28,-.38,4.22),ra=(26,25,5),
                 l=(1.28,-.38,4.22),la=(26,-25,-5),spread=.17,head=(-25,0,0),wings=38)
        slam=p(hip=(0,-.28,-.61),torso=(47,0,0),r=(-.94,-1.31,1.41),ra=(80,-7,-10),
               l=(.94,-1.31,1.41),la=(80,7,10),spread=.22,head=(25,0,0),wings=-32,cloak=23)
        attack1=[(0,p()),(.31,cock_r),(.52,punch_r),(.72,p(hip=(0,-.13,-.18),torso=(11,0,-12),r=(-1.11,-1.04,2.76))), (1,p())]
        attack2=[(0,p()),(.28,cock_l),(.52,punch_l),(.73,p(hip=(0,-.12,-.13),torso=(11,0,9),l=(1.11,-1.01,2.76))), (1,p())]
        attack3=[(0,p()),(.32,raised),(.58,slam),(.72,slam),(.86,p(hip=(0,0,-.25),torso=(17,0,0))), (1,p())]
        special=[(0,p()),(.24,cock_r),(.48,raised),(.62,punch_r),(.80,p(hip=(0,-.17,-.20),torso=(15,0,-9))), (1,p())]
        cast=[(0,p()),(.33,raised),(.70,slam),(.82,slam),(1,p())]
        ultimate=[(0,p()),(.39,raised),(.64,slam),(.77,p(hip=(0,0,-.20),torso=(16,0,3),wings=27)),(.88,raised),(1,p())]
    elif actor=='zevron':
        # Fast, airy calligraphy with the left focus; right palm adds a counter-arc.
        gather=p(hip=(0,.055,-.04),torso=(-11,5,-17),r=(-1.22,-.42,2.95),ra=(6,28,-10),
                 l=(1.16,-.52,3.57),la=(53,12,-14),head=(-11,2,14),wings=29,cloak=14)
        snap=p(hip=(0,-.16,-.15),torso=(18,-7,18),r=(-1.03,-.96,3.12),ra=(34,-19,9),
               l=(.66,-1.48,3.25),la=(-35,28,21),head=(11,0,-15),wings=35,cloak=24)
        attack1=[(0,p()),(.32,gather),(.52,snap),(.70,p(hip=(0,-.08,-.09),torso=(9,-4,11),l=(.96,-1.11,3.17),wings=14)),(1,p())]
        attack2=[(0,p()),(.26,cast_open),(.52,snap),(.72,cast_release),(1,p())]
        attack3=[(0,p()),(.26,gather),(.42,invoke_up),(.58,snap),(.81,cast_release),(1,p())]
        cast=[(0,p()),(.33,gather),(.62,invoke_up),(.70,snap),(.81,cast_release),(1,p())]
        special=[(0,p()),(.25,gather),(.49,invoke_up),(.62,snap),(.77,cast_release),(1,p())]
    return {'attack_1':attack1,'attack_2':attack2,'attack_3':attack3,'special':special,'cast':cast,'jump':jump,
            'land':land,'dash':dash,'hurt':hurt,'death':death,'transform':transform,'revive':revive,'ultimate':ultimate}


def soft_step(phase,span,stance,lift):
    """Backward velocity is constant while planted. Match runtime travel to it."""
    q=phase%1.0
    if q<stance:
        t=q/stance
        return (-span/2+span*t,0, 3-8*smooth((t-.79)/.21))
    t=(q-stance)/(1-stance)
    return (span/2-span*smooth(t),lift*sin(pi*t)**1.45, blend(-12,21,smooth(t)))


def defaults(key):
    mage=key in ('mortis','zevron')
    if key=='gromm':
        return p(hip=(0,0,-.12),torso=(9,0,0),head=(-6,0,0),r=(-1.65,-.48,2.38),ra=(11,15,15),
                 l=(1.65,-.47,2.44),la=(13,-15,-14),feet=(0,0),offset_l=0.0,offset_r=0.0,spread=.095,
                 wings=0.0,cloak=0.0,crown=0.0,grip=0.0)
    return p(hip=(0,0,-.065) if not mage else (0,0,-.045),torso=(3,0,0),head=(0,0,0),
             r=(-1.20,-.47,2.85) if mage else (-1.44,-.46,2.72),
             ra=(4,-5,7) if mage else (12,-35,-3),
             l=(1.04,-.75,3.11) if mage else (1.13,-.67,2.61),la=(3,10,-18) if mage else (5,0,-17),
             feet=(0,0),offset_l=0.0,offset_r=0.0,spread=0.0,wings=0.0,cloak=0.0,crown=0.0,grip=0.0)


def gait(pose,hum,clip,t,stride_scale=1.0):
    run=clip=='run';stance=.43 if run else .585;span=(1.98 if run else 2.02)*stride_scale
    v=2*pi*t;w=sin(v);double=cos(2*v)
    pose['hip']=(.035*w,-.125 if run else -.038,(-.22 if run else -.17)+.052*double)
    pose['torso']=(20 if run else 8, (5.0 if run else 3.2)*w,(-11 if run else -7)*w)
    pose['head']=(-9 if run else -3,-2*w,(5 if run else 3)*w)
    a=soft_step(t,span,stance,.61 if run else .33);b=soft_step(t+.5,span,stance,.61 if run else .33)
    pose['offset_l'],pose['offset_r']=a[0],b[0]
    pose['feet']=(a[1],b[1]);pose['spread']=.03 if run else .015
    pose['cloak']=34+8*w if run else 14+5*w;pose['wings']=13*w+(12 if run else 3)
    mage=hum.key in ('mortis','zevron')
    if mage:
        pose['r']=(-1.34,-.55+.14*w,2.72+(.13 if run else .055)*double)
        pose['ra']=(12+9*w,-7+3*w,12*w)
        pose['l']=(.94,-.68-.31*w,2.65+.18*w)
        pose['la']=(12*w,-12,-15)
    else:
        pose['r']=(-1.43,-.48+.29*w,2.67+.17*w)
        pose['ra']=(22+13*w,-41+9*w,13*w)
        pose['l']=(1.08,-.61-.28*w,2.59+.19*w)
        pose['la']=(-12*w,12,-18)
    return a[2],b[2]


def animation_sample(r,clip,t,stride_scale=1.0):
    """Apply a posed sample to numeric constraints; keeps root exactly neutral."""
    hum=r.h;pose=defaults(hum.key);mage=hum.key in ('mortis','zevron')
    phase=2*pi*t;w=sin(phase)
    pitch_l=pitch_r=0
    if clip=='idle':
        dz=.035*(.5-.5*cos(phase))
        pose['hip']=(.023*w,0,pose['hip'][2]+dz)
        pose['torso']=(2.2+1.7*w,2.5*sin(phase*.999),3.3*w)
        pose['head']=(2+2*w,2.4*w,-5.4*sin(phase))
        pose['r']=blend(pose['r'],(pose['r'][0]+.07,pose['r'][1]-.055,pose['r'][2]+.12),.5-.5*cos(phase))
        pose['l']=blend(pose['l'],(pose['l'][0]+.075,pose['l'][1]+.07,pose['l'][2]+.11),.5-.5*cos(phase))
        pose['wings']=6*w;pose['cloak']=5*w;pose['crown']=.055*(.5-.5*cos(phase))
    elif clip in ('walk','run'):
        pitch_l,pitch_r=gait(pose,hum,clip,t,stride_scale)
    else:
        pose=stage(action_table(hum.key)[clip],t,pose)
    r.reset()
    # Hips may lower on long steps, preventing an unreachable planted contact.
    dx,dy,dz=pose['hip'];ground={}
    for side,sign,k in [('L',1,0),('R',-1,1)]:
        a=hum.head('Foot.'+side)
        a.x+=sign*pose['spread'];a.y+=pose['offset_'+side.lower()];a.z+=pose['feet'][k]
        ground[side]=a
        hip=hum.head('Thigh.'+side)
        length=(hum.tail('Thigh.'+side)-hip).length+(hum.tail('Shin.'+side)-hum.head('Shin.'+side)).length-.034
        hdist=(a.x-hip.x-dx)**2+(a.y-hip.y-dy)**2
        if clip in ('idle','walk','run','dash','land') and pose['feet'][k]<.05:
            dz=min(dz,a.z+sqrt(max(.13,length*length-hdist)) - hip.z)
    x,y,z=pose['torso']
    r.local('Pelvis',(x*.22,y*.22,z*.35),(dx,dy,dz))
    r.local('Spine',(x*.48,y*.35,z*.35))
    r.local('Chest',(x*.33,y*.50,z*.38))
    hx,hy,hz=pose['head'];r.local('Neck',(-x*.19+hx*.35,hy*.3,hz*.35))
    r.local('Head',(hx*.65,hy*.7,hz*.65));r.local('Crown',(2*w,5*w,8*w),(0,0,pose['crown']))
    for side,sign,pitch in [('L',1,pitch_l),('R',-1,pitch_r)]:
        r.local('Clavicle.'+side,(pose['wings']*.12,-sign*z*.07,z*.09))
        r.foot(side,ground[side],(pitch,0,-sign*8+z*.18))
        r.local('Toe.'+side,(-pitch*.26,0,0))
        r.local('Flap.'+side,(-pose['feet'][0 if side=='L' else 1]*22,sign*y*.15,-z*.26))
        c=pose['cloak']
        r.local('Cloth.'+side,(-c*.74,sign*(5*w+c*.19),sign*c*.13))
        r.local('ClothTip.'+side,(-c*.48,sign*9*w,sign*c*.20))
        e=pose['wings'];r.local('Wing.'+side,(-e*.38,sign*e*.45,sign*(e*.62+6*w)))
        r.local('WingTip.'+side,(-e*.11,sign*e*.68,sign*(e*.28+w*4)))
        r.local('SpectralArm.'+side,(-10+e*.32,sign*(w*8+e*.23),sign*e*.28))
        r.local('SpectralForearm.'+side,(-10+e*.22,sign*w*5,sign*e*.23))
        r.local('SpectralHand.'+side,(w*5,sign*e*.14,sign*w*9))
    r.hand('R',pose['r'],pose['ra'])
    l=Vector(pose['l'])
    if pose['grip'] and hum.key=='vulkan':
        # The supporting gauntlet follows the other end of the fantasy grip.
        target=r.offset_from_bind('Hand.R',hum.head('Hand.R')+Vector((.06,-.12,-.47)))
        l=l.lerp(target,pose['grip'])
    r.hand('L',l,pose['la'])


def sampled_cycle_end(duration, fps=30, step=2):
    """End on the last frame the regular glTF sampling lattice already keeps.

    Actions begin on frame one. An odd offset is otherwise authored but
    omitted by two-frame export sampling, making the skin snap at wrap.
    Round backward to keep the exported duration and physical stride intact.
    """
    end=round(duration*fps)
    return max(step,end-end%step)


def bake(hum,names=None,step=2):
    rig=hum.rig;rig.animation_data_create();p=PoseRig(hum)
    names=names or CLIPS.keys();actions=[]
    for name in names:
        duration,loop=CLIPS[name];a=bpy.data.actions.new(name);a.use_fake_user=True
        rig.animation_data.action=a
        authored_end=round(duration*30)
        end=sampled_cycle_end(duration,30,step) if loop else authored_end
        # Keep the same planted-foot travel per second over the retained cycle.
        stride_scale=end/authored_end if loop else 1.0
        marker=IMPACTS.get(hum.key,{}).get(name)
        frame_indices=set(range(0,end+1,step))|{end}
        if marker is not None:frame_indices|={round(marker*30),round(marker*30)-1}
        for frame in sorted(frame_indices):
            motion={'drakar':drake_pose,'glups':slime_pose}.get(hum.key,animation_sample)
            motion(p,name,timing(hum.key,name,frame/end,end/30),stride_scale)
            p.key(frame+1)
        # Linear between sampled actions prevents spline overshoot in planted feet.
        for f in a.fcurves:
            for k in f.keyframe_points:k.interpolation='LINEAR'
        a['loop']=loop;a['duration_seconds']=end/30
        if marker is not None:a['visible_contact_seconds']=marker
        actions.append(a)
    rig.animation_data.action=None
    for bone in rig.pose.bones:bone.matrix_basis.identity()
    return actions
