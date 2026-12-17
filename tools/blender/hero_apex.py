"""Permanent second form silhouettes, never shown for low-health phase alone."""
from math import cos,pi,sin

from forge_geometry import mix, weight
from hero_designs import build_vulkan, build_mortis, contour, mirror_poly


def vulkan_apex(f,h):
    build_vulkan(f,h,True,apex=True)
    # Hard volcanic panes with visible air gaps: not the first form's membranes.
    for side,s in [('L',1),('R',-1)]:
        W='Wing.'+side;T='WingTip.'+side
        C=weight(W,T,.61)
        b=(s*.61,.53,3.49)
        knee=(s*1.62,.82,4.18)
        hinge=(s*2.30,1.12,4.59)
        spine=(s*2.98,1.12,5.24)
        tip=(s*3.47,1.31,5.72)
        f.tube([(b,.195,.177,W),(knee,.181,.138,W),(hinge,.151,.111,C),
                (spine,.093,.073,T),(tip,.018,.017,T)],
               8,('ash','iron','rust','copper'),W,tri=True)
        feathers=[
            ([(1.36,4.22),(1.80,4.69),(2.16,5.20),(2.37,5.84),(2.67,5.51),
              (2.79,5.83),(2.71,5.01),(2.44,4.56),(1.84,4.11)],.85),
            ([(1.91,4.11),(2.44,4.43),(2.96,4.75),(3.47,5.22),(3.63,4.88),
              (3.45,4.26),(3.18,4.66),(2.81,4.01),(2.33,3.89)],1.01),
            ([(1.39,3.84),(1.92,4.11),(2.28,4.05),(2.64,4.14),(2.90,3.85),
              (2.73,3.10),(2.47,3.56),(2.17,3.47),(1.61,3.60)],1.25),
        ]
        for i,(outline,y) in enumerate(feathers):
            j=[W,C,T][i]
            f.plate(mirror_poly(outline,s),y,.126,('ash','iron','slag','oxblood','copper'),
                    j,.15,.089,'copper',outward=1)
            # The same weighted crystals are visible from gameplay chase view.
            rv=[(s*p[0],y+.159,p[1]) for p in [outline[0],outline[2],outline[3]]]
            contour(f,rv,'ember' if i else 'fire',j,.048 if i==0 else .040)
            rv2=[(s*p[0],y-.10,p[1]) for p in [outline[0],outline[2],outline[3]]]
            contour(f,rv2,'lava',j,.036)
        contour(f,[(s*.69,.744,3.55),(s*1.00,.811,3.79),(s*1.42,.855,3.99)],'fire',W,.055)
        # A second jaw plate and enameled shoulder tusks decorate both view angles.
        f.plate(mirror_poly([(.31,4.21),(.45,4.42),(.51,4.28),(.56,4.06),
                            (.38,3.94),(.24,4.037)],s),-.464,.096,
                ('ash','gold','rust','copper'),'Head',.157,.066,'copper')
        f.tube([((s*1.094,.027,3.89),.189,.162),((s*1.305,.057,4.20),.139,.119),
                ((s*1.555,.109,4.50),.077,.060),((s*1.673,.133,4.594),.024,.020)],
               7,('ash','iron','copper','warm','ember'),'Clavicle.'+side,tri=True)
        f.wedgegem((s*.542,.644,3.443),(.17,.295),.085,('fire','ember','lava'),
                    'copper','Chest')
    # High solid forge crest, unlike the mage's open reliquary halo.
    f.tube([((0,.072,4.74),.245,.214),((0,.079,4.967),.219,.198),
            ((0,.165,5.303),.155,.133),((0,.204,5.711),.023,.034)],
           7,('copper','iron','ash','gold','warm'),'Crown',pi/7,tri=True)
    f.wedgegem((0,-.162,5.174),(.170,.367),.077,('fire','ember','lava'),'copper','Crown')
    f.wedgegem((0,.712,3.748),(.265,.356),.101,('lava','ember','fire'),'gold','Chest')
    f.wedgegem((0,-.957,3.550),(.159,.177),.080,('fire','ember','lava'),'gold','Chest')


def _relic(f,xyz,st,bone,colors):
    x,y,z=xyz;r=st;rz=st*1.79
    tp=(x,y,z+rz);bt=(x,y,z-rz)
    ring=[(x+r*cos(a*pi/2),y+r*sin(a*pi/2),z) for a in range(4)]
    for k in range(4):
        a=ring[k];b=ring[(k+1)%4]
        f.poly([tp,a,b],colors[k%len(colors)],bone)
        f.poly([bt,b,a],colors[(k+1)%len(colors)],bone)


def mortis_apex(f,h):
    build_mortis(f,h,True,apex=True)
    # A broken open aureole with discrete orbiting reliquaries, skin on Crown.
    outline=[(i*pi/8, i) for i in range(16)]
    def point(a,r):
        return (cos(a)*r,.375+sin(a)*.115,5.100+sin(a)*r)
    for a,i in outline:
        if i in (1,6,9,14):
            continue
        b=a+pi/8*.91
        p=(point(a,.755),point(a,.981),point(b,.981),point(b,.755))
        front=[(x,y-.05,z) for x,y,z in p];back=[(x,y+.084,z) for x,y,z in p]
        f.poly(front,('jade','gold','gold')[i%3],'Crown')
        f.poly(back,('ivory','jade','old_gold')[i%3],'Crown')
        for k in range(4):
            l=(k+1)%4
            f.poly([front[k],back[k],back[l],front[l]],'gold' if k%2 else 'mint_dark','Crown')
        if i%2==1:
            _relic(f,point(a+pi/16,1.005),.092,'Crown',('jade','soul','mint','ivory'))
    _relic(f,(0,.32,6.130),.153,'Crown',('ivory','mint','jade','soul'))
    # Suspended mirror escutcheons ride the existing back/side armour joints.
    for side,s in [('L',1),('R',-1)]:
        W='Wing.'+side;T='WingTip.'+side
        j1=weight(W,T,.36)
        p1=(s*.613,.582,3.644);p2=(s*1.17,.765,4.05);p3=(s*1.53,.951,4.51)
        tip=(s*1.72,1.06,4.79)
        f.tube([(p1,.077,.076,W),(p2,.069,.064,W),(p3,.068,.046,j1),(tip,.025,.022,T)],
               7,('obsidian','jade','gold','mint_dark'),W)
        shield=[(1.28,4.145),(1.68,4.53),(2.19,4.37),(2.24,4.12),(1.95,3.56),
                (1.54,3.30),(1.35,3.61)]
        f.plate(mirror_poly(shield,s),1.02,.118,('teal','obsidian','jade','ivory'),T,.19,.09,
                'gold',outward=1)
        f.wedgegem((s*1.783,.930,4.102),(.149,.240),.073,('soul','mint','jade'),'gold',T)
        _relic(f,(s*1.783,1.228,4.071),.113,T,('mint_dark','gold','soul','jade'))
        _relic(f,(s*2.17,1.093,3.58),.081,T,('ivory','jade','mint','soul'))
        _relic(f,(s*.923,.59,4.58),.115,'Crown',('jade','soul','mint','gold'))
        ornate=[(.406,3.799),(.607,4.04),(.829,4.185),(1.17,4.13),(1.22,3.93),
                (1.00,3.76),(.661,3.644)]
        f.plate(mirror_poly(ornate,s),-.227,.115,('obsidian','teal','jade','ivory'),
                'Clavicle.'+side,.19,.08,'gold')
        contour(f,[(s*.48,.492,3.72),(s*.75,.55,3.74),(s*.94,.54,3.62)],'soul','Chest',.045)
        # The dormant spectral hands acquire a vivid independently posed bead.
        b='SpectralHand.'+side
        hand=h.head(b)
        _relic(f,(hand.x,hand.y-.154,hand.z+.157),.097,b,('mint_dark','gold','soul','jade'))
    f.wedgegem((0,.824,3.793),(.160,.220),.080,('mint_dark','soul','mint'),'gold','Chest')


APEX={'vulkan':vulkan_apex,'mortis':mortis_apex}
