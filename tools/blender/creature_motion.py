"""Procedurally authored pose choreography for the dragon and the slime.

The resulting actions are real keyframed deform poses. There is no runtime
Python dependency and the root never moves in the export.
"""
from math import sin,cos,pi,sqrt
from mathutils import Vector


def c(x,a=0.,b=1.):return min(b,max(a,x))
def smooth(x):x=c(x);return x*x*(3-2*x)
def p(**kwargs):return kwargs


def lerp(a,b,t):
    if isinstance(a,tuple):return tuple(x+(y-x)*t for x,y in zip(a,b,strict=True))
    return a+(b-a)*t


def key_pose(keys,t,rest):
    for (t0,a),(t1,b) in zip(keys,keys[1:]):
        if t<=t1:
            s=smooth((t-t0)/(t1-t0));return {k:lerp(a.get(k,v),b.get(k,v),s) for k,v in rest.items()}
    return rest|keys[-1][1]


def plant(t,span,stance,lift):
    q=t%1
    if q<stance:
        a=q/stance
        return (-span/2+span*a,0,3-7*smooth((a-.79)/.21))
    a=(q-stance)/(1-stance)
    return (span/2-span*smooth(a),lift*sin(pi*a)**1.40,lerp(-16,20,smooth(a)))


DRAKE_IDLE=p(hip=(0,0,-.08),body=(0,0,0),neck=(1,0,0),face=(3,0,0),fists=(0,0,0,0),
             fore_l=0.,fore_r=0.,hind_l=0.,hind_r=0.,flap=0.,tail=0.,jaw=3.,spread=0.)


def drake_curves(actor,clip):
    h=p(hip=(0,.10,-.16),body=(-9,3,-9),neck=(-27,8,-33),face=(-16,-8,16),jaw=28.,tail=35.,flap=11.)
    snap=p(hip=(0,-.19,-.16),body=(6,-5,10),neck=(12,4,22),face=(11,0,-19),jaw=11.,tail=-24.,flap=-12.)
    gather=p(hip=(0,.10,-.24),body=(-19,0,5),neck=(-29,0,9),face=(-16,0,-5),jaw=28.,tail=-19.,flap=-14.)
    breath=p(hip=(0,-.13,-.19),body=(5,0,5),neck=(8,-4,-8),face=(11,-2,-5),jaw=43.,flap=24.,tail=14.)
    raised=p(hip=(0,.18,-.16),body=(-17,-2,6),neck=(-22,2,-9),face=(-13,6,-2),jaw=35.,fists=(.69,.76,.12,.09),flap=38.,tail=26.)
    cliff=p(hip=(0,-.09,-.24),body=(22,0,-5),neck=(21,2,17),face=(28,3,-6),jaw=15.,flap=54.,tail=-17.,spread=.09)
    down=p(hip=(-.12,-.07,-1.24),body=(19,-23,-12),neck=(30,-10,-18),face=(31,11,3),jaw=12.,fists=(.07,.025,0,0),
           fore_l=-.51,fore_r=-.62,hind_l=.34,hind_r=.48,flap=-54.,tail=-55.,spread=.29)
    table={
      'attack_1':[(0,p()),(.32,h),(.52,snap),(.73,p(hip=(0,-.12,-.18),jaw=7.,neck=(7,0,15),tail=-12.)),(1,p())],
      'attack_2':[(0,p()),(.31,p(hip=(0,.13,-.23),body=(-9,-11,26),neck=(-20,7,-17),jaw=15.,fists=(.20,.65,0,0),
                    fore_r=.39,tail=22.,flap=16.)),(.52,p(hip=(-.19,-.21,-.27),body=(24,11,-17),neck=(14,5,25),face=(15,0,-10),
                    jaw=18.,fists=(0,.29,0,0),fore_r=-.76,hind_l=.13,flap=-23.,tail=-29.)),(.71,snap),(1,p())],
      'attack_3':[(0,p()),(.25,p(hip=(.11,.07,-.19),body=(-11,14,41),neck=(8,-12,-44),face=(7,15,13),
                     fists=(.11,.12,.18,.06),spread=.16,flap=23.,tail=92.)),(.58,p(hip=(-.24,.06,-.28),body=(13,-19,-42),
                     neck=(5,14,65),face=(-8,0,-21),fists=(.03,.19,.08,.12),jaw=16.,flap=29.,tail=-113.,spread=.24)),
                     (.78,p(hip=(-.08,-.05,-.23),body=(5,-7,-15),tail=-42.,flap=17.)),(1,p())],
      'special':[(0,p()),(.34,gather),(.62,breath),(.76,breath),(.87,p(jaw=22.,flap=16.)),(1,p())],
      'cast':[(0,p()),(.34,gather),(.53,raised),(.70,cliff),(.81,breath),(1,p())],
      'jump':[(0,p()),(.23,p(hip=(0,.14,-.47),body=(19,0,0),neck=(21,0,0),jaw=10.,flap=-34.,tail=-14.,spread=.11)),
              (.45,raised),(.69,p(hip=(0,-.08,-.21),body=(12,-5,0),neck=(10,-3,4),face=(-13,6,0),
                  fists=(.41,.38,.43,.46),flap=71.,tail=-27.)),(.88,cliff),(1,p())],
      'land':[(0,p()),(.30,p(hip=(0,-.21,-.55),body=(25,0,0),neck=(31,0,2),jaw=21.,tail=-20.,flap=-25.,spread=.17)),
              (.71,p(hip=(0,-.12,-.23),body=(12,0,0),flap=27.,tail=18.)),(1,p())],
      'dash':[(0,p()),(.28,p(hip=(0,.17,-.35),body=(10,2,-5),neck=(13,0,0),jaw=19.,flap=-33.,tail=-18.,
                            fore_l=-.39,fore_r=-.37,hind_l=.27,hind_r=.27)),
              (.54,p(hip=(0,-.28,-.21),body=(-17,3,9),neck=(-11,-8,0),fists=(.44,.5,.52,.62),
                     fore_l=-.24,fore_r=-.32,hind_l=.58,hind_r=.52,tail=36.,flap=-11.)),(.79,cliff),(1,p())],
      'hurt':[(0,p()),(.28,p(hip=(.12,.21,-.27),body=(-15,-17,-20),neck=(-32,12,18),face=(-28,8,17),jaw=26.,
                            fists=(.13,.06,.10,.15),flap=-26.,tail=-36.)),(.72,p(hip=(-.09,.02,-.19),body=(10,13,4),flap=16.,tail=20.)),(1,p())],
      'death':[(0,p()),(.27,p(hip=(.11,.23,-.34),body=(-19,11,-16),neck=(-30,18,-10),jaw=28.,flap=24.,tail=33.)),
               (.57,p(hip=(.03,-.07,-.77),body=(11,-13,-9),neck=(20,-8,-7),jaw=13.,flap=-31.,tail=-26.,spread=.16)),(.85,down),(1,down)],
      'transform':[(0,p()),(.21,p(hip=(0,.09,-.43),body=(16,0,0),neck=(22,0,0),jaw=21.,flap=-33.,tail=-21.,spread=.18)),
                   (.49,p(hip=(0,.05,-.11),body=(-14,0,5),neck=(-35,0,0),face=(-23,0,0),jaw=52.,flap=57.,tail=41.)),
                   (.72,cliff),(1,p())],
      'revive':[(0,down),(.29,p(hip=(-.08,.04,-.86),body=(14,-11,-7),neck=(12,0,8),flap=-23.,tail=-30.,spread=.16)),
                (.68,raised),(1,p())],
      'ultimate':[(0,p()),(.29,gather),(.47,raised),(.64,p(hip=(0,-.07,-.08),body=(-20,-3,6),neck=(-19,-1,3),
                       face=(-6,-9,-4),fists=(.45,.48,.32,.26),jaw=55.,flap=76.,tail=46.)),(.80,cliff),(1,p())],
    }
    return table[clip]


def drake_pose(r,clip,t,stride_scale=1.0):
    q=DRAKE_IDLE.copy();q0=2*pi*t;w=sin(q0);m=cos(q0);walk=clip in ('walk','run')
    pitches=[0,0,0,0]
    if clip=='idle':
        q.update(hip=(.021*w,.009*m,-.075+.031*m),body=(1.7*m,1.7*w,2.4*w),neck=(2.9*m,1.8*w,-5.0*w),
                 face=(3.8*w,2.1*m,3.0*w),jaw=3.2+2.6*w,flap=6*w,tail=15*w)
    elif walk:
        run=clip=='run';span=(1.93 if run else 1.94)*stride_scale
        stance=.438 if run else .569;lift=.55 if run else .27
        samples=[plant(t+offset,span,stance,lift) for offset in ((0,.5,.47,-.03) if run else (0,.5,.28,.78))]
        q.update(hip=(.044*w,-.12 if run else -.047,(-.30 if run else -.249)+.043*cos(2*q0)),
                 body=(7 if run else 3,5.1*w,4.8*w),neck=(6.8*cos(2*q0),-3*w,-4.9*w),
                 face=(-5*cos(2*q0),2.2*w,3.9*w),jaw=7 if run else 2,
                 flap=(18 if run else 7)*w-(14 if run else 4),tail=(27 if run else 17)*w,
                 fists=tuple(a[1] for a in samples),fore_l=samples[0][0],fore_r=samples[1][0],hind_l=samples[2][0],hind_r=samples[3][0])
        pitches=[v[2] for v in samples]
    else:q=key_pose(drake_curves(r.h.key,clip),t,DRAKE_IDLE)
    r.reset()
    dx,dy,dz=q['hip'];a,b,d=q['body']
    r.local('Pelvis',(a*.37,b*.48,d*.52),(dx,dy,dz))
    r.local('Spine',(a*.33,b*.27,d*.32));r.local('Chest',(a*.38,b*.32,d*.29))
    k,l,n=q['neck'];r.local('Neck',(k*.52,l*.5,n*.64));r.local('NeckTip',(k*.48,l*.50,n*.48))
    r.local('Head',q['face']);r.local('Jaw',(-q['jaw'],0,0));r.local('Crown',(w*3.2,m*2.7,q['tail']*.1))
    for i in range(5):
        wave=sin(q0-i*.64)*(5+1.35*i) if clip in ('idle','walk','run') else 0
        r.local('Tail_'+str(i),(m*(i*.75+1.9),i*.37*m,q['tail']*(.31-.032*i)+wave))
    for s,side,index in [(1,'L',0),(-1,'R',1)]:
        f=q['flap'];r.local('Wing.'+side,(f*.35,-s*f*.68,s*f*.39))
        r.local('WingTip.'+side,(f*.37,-s*f*.58,s*f*.20));r.local('WingFan.'+side,(-f*.21,-s*f*.56,s*f*.33))
        for rear in (False,True):
            ii=index+(2 if rear else 0);pre='Rear' if rear else ''
            leg=lambda k:pre+k+'.'+side
            p=r.h.head(leg('Foot'));p.x+=s*q['spread'];p.y+=q[('hind_' if rear else 'fore_')+side.lower()];p.z+=q['fists'][ii]
            r.pair(leg('Thigh'),leg('Shin'),leg('Foot'),p,(s*.18,-1,.03),(pitches[ii],0,s*(2 if rear else 4)))
            r.local(leg('Toe'),(-pitches[ii]*.18,0,0))


SLIME_IDLE=p(v=1.,z=0.,x=0.,y=0.,lean=(0,0,0),jaw=0.,eyes=0.,lobe=0.,crown=0.,wave=0.)


def slime_curves(clip):
    wind=p(v=.73,z=.04,y=.21,lean=(-13,-7,18),jaw=16.,eyes=-.12,lobe=-11.,crown=19.,wave=14.)
    burst=p(v=1.18,z=.29,y=-.31,lean=(24,9,-24),jaw=22.,eyes=.12,lobe=33.,crown=-18.,wave=-21.)
    launch=p(v=1.19,z=.71,y=-.018,lean=(-11,7,7),jaw=11.,eyes=.05,lobe=19.,crown=-13.,wave=32.)
    splash=p(v=.53,z=.0,y=-.20,lean=(23,13,-13),jaw=13.,eyes=-.22,lobe=57.,crown=26.,wave=-31.)
    ooze=p(v=.22,z=.0,y=-.27,lean=(15,4,19),jaw=7.,eyes=-.82,lobe=39.,crown=31.,wave=8.)
    table={
      'attack_1':[(0,p()),(.31,wind),(.52,burst),(.73,p(v=.88,y=.10,jaw=3.,crown=11.,wave=-5.)),(1,p())],
      'attack_2':[(0,p()),(.28,p(v=.69,y=.22,x=.18,lean=(-9,14,-17),jaw=17.,eyes=-.17,lobe=30.,crown=21.)),
                  (.52,p(v=.83,y=-.30,x=-.22,z=.14,lean=(30,-19,31),jaw=32.,eyes=.17,lobe=-32.,crown=-24.,wave=35.)),
                  (.70,splash),(1,p())],
      'attack_3':[(0,p()),(.29,wind),(.47,launch),(.58,splash),(.76,p(v=.66,y=-.18,jaw=18.,eyes=-.2,lobe=28.,crown=15.)),(1,p())],
      'special':[(0,p()),(.29,wind),(.54,p(v=1.20,z=.22,y=-.09,lean=(-17,8,8),jaw=35.,eyes=.31,lobe=48.,wave=18.)),
                  (.62,burst),(.79,p(v=.62,z=.01,eyes=-.11,jaw=18.,lobe=14.)),(1,p())],
      'cast':[(0,p()),(.23,wind),(.51,launch),(.70,burst),(.83,p(v=.81,y=-.09,jaw=18.,wave=17.)),(1,p())],
      'jump':[(0,p()),(.22,p(v=.54,eyes=-.22,jaw=9.,lean=(15,0,0),lobe=16.,crown=22.)),(.48,launch),
               (.72,p(v=.79,z=.39,lean=(22,4,-9),eyes=.08,jaw=23.,wave=45.)),(1,p(v=.88,z=.012))],
      'land':[(0,p()),(.31,splash),(.64,p(v=.85,z=.08,y=.08,lean=(-17,-5,6),lobe=12.,crown=-8.)),(1,p())],
      'dash':[(0,p()),(.25,wind),(.52,p(v=.74,z=.64,y=-.32,lean=(42,-11,13),jaw=17.,lobe=39.,crown=-24.,wave=58.)),
              (.77,splash),(1,p())],
      'hurt':[(0,p()),(.29,p(v=.64,z=.08,x=.27,y=.24,lean=(-20,-22,23),jaw=22.,eyes=-.42,lobe=25.,crown=29.,wave=-43.)),
              (.69,p(v=.86,z=.13,x=-.12,lean=(13,11,-18),jaw=11.,eyes=.12,lobe=-13.,wave=17.)),(1,p())],
      'death':[(0,p()),(.30,p(v=.66,z=.08,y=.16,lean=(-15,10,-12),jaw=26.,eyes=-.28,lobe=35.,crown=19.)),
               (.64,p(v=.45,lean=(16,15,17),jaw=15.,eyes=-.54,lobe=47.,crown=38.,wave=18.)),(.85,ooze),(1,ooze)],
      'transform':[(0,p()),(.24,wind),(.48,p(v=1.29,z=.28,lean=(-18,4,24),jaw=28.,eyes=.29,lobe=55.,crown=-32.,wave=35.)),
                   (.69,p(v=1.13,z=.20,lean=(20,10,-15),jaw=18.,eyes=.08,lobe=28.,crown=22.,wave=38.)),(1,p())],
      'revive':[(0,ooze),(.30,p(v=.52,z=.044,jaw=21.,eyes=-.35,lobe=18.,crown=34.)),
                (.63,p(v=1.19,z=.27,lean=(-19,-8,6),jaw=16.,eyes=.23,lobe=27.,crown=-18.)),(1,p())],
      'ultimate':[(0,p()),(.22,wind),(.43,p(v=1.31,z=.71,lean=(-21,0,11),jaw=32.,eyes=.25,lobe=53.,crown=-31.,wave=51.)),
                  (.64,splash),(.80,burst),(1,p())],
    }
    return table[clip]


def slime_pose(r,clip,t,stride_scale=1.0):
    phase=2*pi*t;w=sin(phase);m=cos(phase)
    if clip=='idle':q=SLIME_IDLE|p(v=1+.032*m,x=.083*w,y=.021*m,lean=(3*w,3*m,4*w),jaw=2+.7*w,
                                   eyes=-.195*(max(0,sin(phase-.37))**29),lobe=6*w,crown=7*w,wave=11*w)
    elif clip in ('walk','run'):
        run=clip=='run';stance=.36 if run else .48;span=(1.66 if run else 1.57)*stride_scale
        motion,vertical,_=plant(t,span,stance,.68 if run else .44)
        q=SLIME_IDLE|p(v=1-.19*sin(pi*t/stance) if t<stance else 1+.17*sin(pi*(t-stance)/(1-stance)),
                      z=vertical,x=.082*w,y=motion,lean=(17*w,8*m,6*w),jaw=4+3*m,eyes=.05,lobe=-13*w,crown=11*w,wave=22*w)
    else:q=key_pose(slime_curves(clip),t,SLIME_IDLE)
    r.reset();v=q['v'];radii=min(1.56,max(.82,v**(-.41)))
    # Bone Y points to world vertical for Body. Compensate squash toward the
    # ground plane; Body may hop/jostle but the gameplay Root remains still.
    floor=.78*(v-1);lean=q['lean'];wave=q['wave']
    r.local('Body',(lean[0]*.37,lean[1]*.30,lean[2]*.38),(q['x'],q['y'],q['z']+floor),(radii,v,radii))
    r.local('Core',(lean[0]*.46,lean[1]*.54,lean[2]*.49),(0,0,.04*wave/15))
    r.local('Neck',(lean[0]*.2,lean[1]*.38,lean[2]*.34));r.local('Head',(-lean[0]*.16,lean[1]*.12,lean[2]*.23))
    r.local('Puddle',(-lean[0]*.39,-lean[1]*.52,-lean[2]*.43));r.local('Trail',(-8*w+wave*.37,5*w,wave*.62))
    r.local('Jaw',(-q['jaw'],q['lobe']*.08,0));r.local('Crown',(q['crown']+5*w,4*w,-q['crown']*.43),(0,0,q['z']*.18-.018*m))
    for side,s in [('L',1),('R',-1)]:
        e=max(.18,1+q['eyes']);r.local('Eye.'+side,(0,2.4*w,3*s*m),scale=(1,1,e))
        r.local('Lobe.'+side,(-10+w*7+q['lobe']*.41,s*(q['lobe']*.65+6*w),s*(wave*.47+w*6)))
        r.local('Hand.'+side,(-q['lobe']*.58,s*(q['lobe']*.61+9*w),s*(wave*.21+8*m)))
        r.local('Fin.'+side,(q['lobe']*.32,s*(wave*.54+w*7),s*(q['lobe']*.59+5*w)))
        r.local('Bubble.'+side,(-7*w,s*8*m,s*10*w),(0,0,q['z']*.11+.061*m))
