#!/usr/bin/env blender
"""Original standing blue-ice fall, pressure moraine walls and broken meltwater floor.
X and Z below are authoring coordinates in the actual Frostkeep passage. Exported
origins coincide: the four sculptures fit their permanent and removable physics.
No imported source meshes, photography, fonts or texture files are needed.
"""
from pathlib import Path
from math import sin,cos,pi,tau
import argparse,sys,bpy
HERE=Path(__file__).resolve().parent;sys.path.insert(0,str(HERE))
from forge_props import PropForge
from build_bosses import allowed
C={'rack':'384f65','slate':'47627a','shale':'607787','silt':'82919b','heel':'3c687d','blue':'5e9db5','indigo':'497e9a','aqua':'79b5bb','lens':'a2d4d7','white':'d6e5e3','snow':'e6efec','shadow':'94b8c2','core':'6093ac','fracture':'d4fbf0','russet':'a07a57','wood':'6c5956','strap':'947d65'}
PALETTE={k:(v,k=='fracture')for k,v in C.items()}
WEST=[(-4.52,-.72),(-3.55,-1.03),(-2.20,-.94),(-1.87,-.53),(-1.87,.52),(-2.55,.91),(-3.70,.96),(-4.63,.45)]
EAST=[(1.87,-.53),(2.65,-.84),(3.82,-.53),(4.03,.22),(3.16,.94),(2.20,.85),(1.87,.52)]
# Convert horizontal game coordinates X,Z to Blender X,Y; Blender Z is height.
def pt(x,z,h):return (x,-z,h)
def quad(f,points,key):f.poly([pt(*p) for p in points],key,'Stone')
def line(f,points,w,key,n=4):f.curve([pt(*p)for p in points],w,key,n)
def bank(f,outline,side):
 cx=sum(x for x,z in outline)/len(outline);cz=sum(z for x,z in outline)/len(outline);n=len(outline)
 # Folded bands are sideways rather than stacked spike props. The high inner
 # shoulder remains standing when the hanging sheet is broken.
 rings=[]
 values=[(1.0,0),(.995,.34),(.960,.62),(.925,.78),(.88,.96),(.84,1.0)]
 for m,(scale,hf)in enumerate(values):
  row=[]
  for i,(x,z) in enumerate(outline):
   t=(x-min(a for a,b in outline))/(max(a for a,b in outline)-min(a for a,b in outline));inside=t if side<0 else 1-t;height=1.20+.80*inside+.13*(i%3)
   row.append((cx+(x-cx)*scale,cz+(z-cz)*scale,height*hf))
  rings.append(row)
 for i in range(n):
  j=(i+1)%n
  for layer,colors in enumerate([('rack','slate','shale'),('indigo','blue','heel'),('shadow','silt','lens'),('blue','aqua','core'),('snow','white','shadow')]):
   p=[rings[layer][i],rings[layer][j],rings[layer+1][j],rings[layer+1][i]];quad(f,p,colors[(i+side)%3]);
  quad(f,[rings[-1][i],rings[-1][j],(cx,cz,2.0)],'white' if i%3 else 'snow')
 # Narrow strata are actual relief. Blue lenses emerge from the dark lateral cut.
 for i in range(n):
  j=(i+1)%n;a,b=outline[i],outline[j];p=((a[0]*2+b[0])/3,(a[1]*2+b[1])/3,.42);q=((a[0]+b[0]*2)/3,(a[1]+b[1]*2)/3,.49)
  line(f,[p,q],[.029,.018],('lens','aqua'),4)
 # Glacial erratics and a restrained old survey cairn are part of the ice bank,
 # not invisible posts in the playable route. The top rocks carry obvious weight.
 peak_x=(-2.76 if side<0 else 2.66);peak_z=(-.06 if side<0 else .03)
 for j,(xx,zz,h,r)in enumerate([(0,0,.29,.45),(.055,-.015,.22,.33),(-.012,.025,.17,.22)]):
  h0=[1.70,1.94,2.11][j];xy=[(peak_x+xx+cos(tau*k/6+.22*j)*r, -peak_z-zz+sin(tau*k/6+.22*j)*r*.69)for k in range(6)];f.prism(xy,h0,h0+h,['shale','slate','silt'][j],'white'if j==2 else 'shadow',bevel=.13)

def wall(f):
 xs=[-1.95,-1.28,-.73,-.24,.32,.94,1.44,1.95];front=[-.47,-.61,-.50,-.62,-.52,-.57,-.44,-.45];back=[.44,.52,.56,.47,.58,.45,.54,.42];tops=[2.19,2.51,2.83,2.61,2.90,2.59,2.36,2.19]
 for i in range(7):
  for facing,zs in enumerate([front,back]):
   a,b=xs[i],xs[i+1];za,zb=zs[i],zs[i+1];lo0,lo1=.44+.10*(i%2),.44+.10*((i+1)%2);mid0,mid1=1.35+.17*((i*3)%4),1.35+.17*(((i+1)*3)%4)
   for bo0,bo1,hi0,hi1,key in [(0,0,lo0,lo1,['heel','indigo','core'][i%3]),(lo0,lo1,mid0,mid1,['blue','indigo','aqua'][i%3]),(mid0,mid1,tops[i]-.16,tops[i+1]-.16,['lens','blue','aqua'][(i+facing)%3]),(tops[i]-.16,tops[i+1]-.16,tops[i],tops[i+1],['white','snow','shadow'][i%3])]:
    quad(f,[(a,za,bo0),(b,zb,bo1),(b,zb,hi1),(a,za,hi0)],key)
  quad(f,[(xs[i],front[i],tops[i]),(xs[i+1],front[i+1],tops[i+1]),(xs[i+1],back[i+1],tops[i+1]),(xs[i],back[i],tops[i])],'snow'if i%3 else 'white')
 for i in (0,-1):quad(f,[(xs[i],front[i],0),(xs[i],back[i],0),(xs[i],back[i],tops[i]),(xs[i],front[i],tops[i])],'indigo')
 def between(x,values):
  k=next((k for k in range(len(xs)-1) if xs[k]<=x<=xs[k+1]),len(xs)-2);u=max(0,min(1,(x-xs[k])/(xs[k+1]-xs[k])));return values[k]*(1-u)+values[k+1]*u
 # Attach every crack vertex to the real, changing wall depth. Subdivide at
 # the face joints so a diagonal cannot become a detached lightning-shaped rod.
 for sign,zs in [(-1,front),(1,back)]:
  def stroke(nodes,widths,colour):
   spans=[];weights=[]
   for k in range(len(nodes)-1):
    ax,ay=nodes[k];bx,by=nodes[k+1];cuts=[0]+sorted((x-ax)/(bx-ax)for x in xs if min(ax,bx)<x<max(ax,bx))
    for t in cuts:
     x=ax+(bx-ax)*t;y=ay+(by-ay)*t;spans.append((x,between(x,zs)+sign*.012,y));weights.append(widths[k]*(1-t)+widths[k+1]*t)
   x,y=nodes[-1];spans.append((x,between(x,zs)+sign*.012,y));weights.append(widths[-1]);line(f,spans,weights,colour,5)
  for pts,w in [([(-.24,2.63),(-.52,2.10),(-.29,1.82),(-.69,1.19),(-.47,.85),(-.78,.29)],[.023,.039,.037,.039,.022,.010]),([(-.28,1.82),(.17,1.70),(.53,2.01)],[.031,.020,.008]),([(-.69,1.19),(-1.18,1.05),(-1.40,.74)],[.030,.018,.008]),([(-.50,2.12),(-.84,2.21),(-1.04,2.10)],[.022,.013,.005])]:stroke(pts,w,'fracture')
  # Braided glacier flutes: opaque lenses pressed onto the two faces, widening
  # at the cornice and dissolving where the original waterfall met the sill.
  for k,(x,r,zbottom,drift) in enumerate([(-1.67,.118,.63,-.045),(-1.38,.092,1.12,-.06),(-1.11,.145,.84,.022),(-.88,.070,1.64,.044),(.44,.070,.73,-.032),(.71,.150,1.00,-.05),(1.00,.100,.59,.050),(1.31,.155,.86,-.054),(1.63,.085,1.09,.030)]):
   h=between(x,tops)-.055;depth=between(x,zs);ys=-depth
   f.torso([(zbottom,x+drift,ys,.015,.008),(zbottom+.12,x+drift,ys,r*.41,.036),((zbottom+h)*.56,x+.028,ys,r*.66,.075),(h-.35,x-.035,ys,r,.102),(h-.09,x,ys,r*.91,.073),(h,x+.01,ys,r*.68,.043)],6,('blue','lens','aqua','core'),'Stone',.3*k,cap='white')
  for k,x in enumerate([-1.57,-1.34,-.99,.09,.43,.68,1.17,1.56]):
   h=between(x,tops)-.065;depth=between(x,zs)+sign*.045;length=.24+.075*((k*3+sign)%6);w=.052+.014*(k%3)
   f.torso([(h-length,x-.01,-depth,.012,.008),(h-.14,x+.008,-depth,w*.80,w*.69),(h,x,-depth,w*1.25,w*.95)],5,('blue','lens','aqua'),'Stone',.41*k,cap='white')

def rubble(f):
 # Open passage remains genuinely walkable: all remnants are thinner than a boot.
 for i,(x,z,w,d,a) in enumerate([(-1.69,-.47,.45,.32,-.4),(-1.5,.51,.41,.27,.39),(-.91,-.77,.32,.21,.6),(-1.12,.11,.25,.19,.3),(-.41,.63,.24,.15,-.3),(.28,-.60,.19,.18,.4),(.93,.65,.36,.25,-.6),(1.46,-.12,.35,.2,.3),(1.65,.46,.39,.2,-.6),(.07,.18,.22,.20,.27)]):
  # Angular flakes lie in fans from the ruptured baffle rather than forming
  # uniform stepping stones. Nothing remains tall or obstructs the shortcut.
  aa=a*1.45;dx,dy=cos(aa),sin(aa);tx,ty=-dy,dx
  l=w*1.38;b=d*.64;vertices=[(-1.05,-.36),(-.61,.71),(.19,.62),(1.0,.03),(.05,-.59)]
  xy=[(x+dx*l*u+tx*b*v,-z+dy*l*u+ty*b*v)for u,v in vertices];f.prism(xy,0,.033+.022*(i%3),('core','indigo','blue'),'lens'if i%3 else 'white',bevel=.11)
  if i%2==0:
   for j in range(3):
    ax=x+(j-1)*.18;az=z-.18-.07*j
    tri=[(ax-.093,-az-.044),(ax+.14,-az+.012),(ax-.026,-az+.092)];f.prism(tri,.001,.025+.016*(j%2),'indigo','shadow',bevel=.2)

def run():
 p=argparse.ArgumentParser();p.add_argument('--output',type=Path,default=HERE.parent.parent/'assets/models/arena/frostkeep');o=p.parse_args(sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []);o.output.mkdir(parents=True,exist_ok=True)
 for key,build in {'icefall_plug':wall,'moraine_west':lambda f:bank(f,WEST,-1),'moraine_east':lambda f:bank(f,EAST,1),'broken_bluefall':rubble}.items():
  bpy.ops.wm.read_factory_settings(use_empty=True);tones=dict(PALETTE)
  if key=='icefall_plug':
   # In the real Compatibility player view the north face shares the same
   # shadow value as dark bosses. Raise only the ice midtones, not gameplay
   # telegraphs, white cornices, fracture highlights or permanent moraine rock.
   for name,hue in {'heel':'5c8092','indigo':'6d98aa','blue':'7db6c2','core':'7aabb9','aqua':'91c4c9'}.items():tones[name]=(hue,False)
  f=PropForge(tones);build(f);obj=f.asset_mesh(key,('bedded ice and snow','hairline ice fracture'),'c8f3e8');obj['role']='Original glacial pressure cut; immutable static sculpture, authored in local passage coordinates.';op=bpy.ops.export_scene.gltf;assert 'FINISHED'in op(**allowed(op,dict(filepath=str(o.output/(key+'.glb')),export_format='GLB',export_yup=True,export_animations=False,export_skins=False,export_materials='EXPORT',export_vertex_color='ACTIVE',export_normals=True,export_attributes=False,export_texcoords=False,export_extras=True,export_cameras=False,export_lights=False)));obj.data.calc_loop_triangles();print('FROST CUT',key,len(obj.data.loop_triangles),'triangles',flush=True)
if __name__=='__main__':run()
