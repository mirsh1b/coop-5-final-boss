#!/usr/bin/env blender
"""Original moss terraces, wind-trained trees and sluice stones. Blender Z-up, +Z game-facing."""
from pathlib import Path
from math import cos,sin,pi
import argparse,sys,bpy
ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT))
from forge_props import PropForge
from build_bosses import allowed
P={k:(v,False) for k,v in {'stone':'71838b','pale':'a5b1a8','seam':'536675','slate':'627183','foot':'444f62','shadow':'394659',
 'moss':'78906d','leaf':'64896f','crown':'91ab78','jade':'477d76','flood':'66a99e','sun':'bdab75','cedar':'655b56','bark':'7b695b','root':'9a8569','bud':'c6ab83','rain':'83b7b0'}.items()}

def rings(f,x,y,layers,palette,n=8,rotation=0):
 return f.torso([(z,x+dx,y+dy,rx,ry) for z,dx,dy,rx,ry in layers],n,palette,'Stone',rotation,cap='seam',tri=False)

def shelf(f):
 # Unequal angular radii make terraces read as suspended outcrops rather than cones.
 n=13
 shape=[1,.94,1.05,.86,1.06,1.01,.92,1.07,.91,1.05,.86,1.03,.96]
 bands=[(.0,.11,.08,.23,-.16),(.93,.38,.31,.16,-.05),(1.57,.52,.45,.05,.05),(2.62,.73,.60,.12,-.14),
 (3.02,.76,.62,.06,-.13),(3.36,.71,.67,.05,-.10),(4.15,1.0,.95,0,0),(4.42,1.01,.98,0,0),(4.61,.94,.93,0,0)]
 layers=[]
 for z,rx,ry,dx,dy in bands:
  layers.append([((dx+cos(2*pi*i/n)*rx*shape[i]*4.70,dy+sin(2*pi*i/n)*ry*shape[i]*3.24,z+(.12 if z>.01 else 0)*sin(2*pi*i/n*3)), 'Stone') for i in range(n)])
 ids=[[f.vert(pt,bone) for pt,bone in layer] for layer in layers]
 for k in range(len(bands)-1):
  for i in range(n):
   j=(i+1)%n; pal=['foot','seam','slate','stone','seam','stone','moss','leaf']
   key=('pale' if k==5 and i%3==0 else pal[k]);f.face((ids[k][i],ids[k][j],ids[k+1][j],ids[k+1][i]),key)
 f.face(ids[-1],'crown');f.face(ids[0][::-1],'foot')
 # Stone keels hang under the shelf; no cylinders with a generic mountain silhouette.
 for i in range(5):
  a=2*pi*i/5;x=cos(a)*2.1;y=sin(a)*1.5
  rings(f,x,y,[(.72,0,0,.06,.05),(1.68,.12,.02,.43,.33),(3.69,.13,.10,.53,.42)],('seam','stone','slate'),5,a)

def tree(f):
 # Swept layered canopy, a forked visible trunk, and asymmetrical fan roots.
 rings(f,0,0,[(0,0,0,.49,.43),(.51,-.08,.04,.45,.36),(1.61,.08,.02,.31,.28),(2.65,.41,.13,.29,.26),(3.42,.77,.13,.20,.18)],('bark','cedar','root'),8)
 for i in range(5):
  a=i*2*pi/5;x=cos(a);y=sin(a);f.curve([(x*.21,y*.23,.47),(x*.59,y*.53,.18),(x*.82,y*.72,.06)],[.18,.15,.035],('bark','root'),5)
 for dx,dy,z,rx,ry in [(-.55,-.20,2.4,1.17,.92),(.21,.76,3.04,1.38,1.01),(1.29,-.38,3.39,1.64,1.04),(1.93,.31,4.0,1.32,.82)]:
  f.curve([(.22,.03,1.85),(dx*.66,dy*.48,z-.25),(dx,dy,z+.13)],[.20,.12,.08],('bark','cedar'),6)
  rings(f,dx,dy,[(z-.13,0,0,rx*.36,ry*.41),(z+.15,0,0,rx,ry),(z+.48,.19,.04,rx*.89,ry*.82),(z+.81,.35,.08,.27,.25)],('leaf','moss','crown','jade'),8,.22)

def waygate(f):
 # Wind-worn gateway with actual open space; a broken asymmetric arch is easy to orient by.
 for side,h in [(-1,4.03),(1,5.51)]:
  x=side*2.35
  rings(f,x,0,[(0,0,0,.66,.68),(.44,0,0,.79,.69),(.64,0,0,.68,.59),(h-.46,-side*.27,.02,.56,.52),(h,-side*.35,.02,.64,.58)],('stone','seam','pale','slate'),7,.29)
  for j in range(2): f.disc(x-side*.15,.0,1.15+j*1.10,1.24+j*1.10,.66,.60,('moss','jade'),7,rot=.29)
 f.curve([(1.99,0,5.30),(1.29,.04,5.75),(.52,.03,5.94),(-.21,.04,5.63)],[.56,.53,.46,.24],('stone','moss','pale'),6)
 f.curve([(-2.01,0,3.88),(-1.47,.05,4.48),(-1.04,.02,4.69)],[.52,.40,.18],('slate','stone','moss'),6)
 f.gem((1.28,-.43,5.53),(.20,.12,.24),('jade','rain','flood'),5)

def gate_stone(f):
 # The flat-band insets distinguish the breakable sluice from the trunk debris.
 rings(f,0,0,[(0,0,0,.74,.72),(.23,0,0,.79,.73),(.46,.036,0,.63,.61),(.99,.06,.01,.58,.52),
 (1.11,.07,.02,.68,.58),(2.29,.11,.03,.53,.46),(2.48,.20,.04,.64,.51),(2.80,.24,.05,.52,.44),(2.94,.39,.07,.10,.09)],('stone','slate','pale','moss'),7,.2)
 for z,r in [(.37,.68),(1.01,.63),(2.40,.56)]:f.disc(.08,0,z,z+.08,r,r*.87,('jade','rain','flood'),7,rot=.2)
 f.wedgegem((.096,-.46,1.73),(.20,.29),.032,'rain','jade','Stone')

def root_screen(f):
 f.curve([(-1.28,0,.14),(-.93,.03,.44),(-.36,.03,.67),(.31,-.045,.72),(.88,-.03,.47),(1.25,0,.17)],
         [.18,.41,.49,.48,.38,.20],('cedar','root','bark'),7)
 for x,z,sign in [(-.81,.59,-1),(-.15,.85,1),(.67,.61,1)]:
  f.curve([(x,0,z),(x+sign*.17,.02,z+.37),(x+sign*.35,.02,z+.56)],[.19,.13,.035],('bark','root'),5)
 for n in range(3): f.disc((n-1)*.52,.04,.72 if n==1 else .58,1.0 if n==1 else .84,.36,.25,('moss','crown','leaf'),7,rot=.43*n)

def spring_rock(f):
 rings(f,0,0,[(0,0,0,.58,.47),(.20,0,0,.66,.54),(.71,-.07,0,.51,.45),(1.13,.02,.04,.27,.29),(1.28,.05,.08,.08,.07)],('slate','stone','pale','moss'),7,.13)
 f.curve([(-.40,-.20,.23),(-.33,-.36,.67),(-.14,-.27,.97)],[.043,.05,.035],'flood',4)

def fragments(f):
 for i in range(6):
  a=i*pi/3; x=cos(a)*(.34+.04*(i%3)); y=sin(a)*.37
  rings(f,x,y,[(.0,0,0,.13,.09),(.1,.013,.01,.22,.19),(.17+(i%3)*.035,.04,0,.07,.08)],(('stone','moss','seam') if i%2 else ('slate','pale','seam')),5,a)

ASSETS={'hanging_islet':shelf,'wind_tree':tree,'broken_waygate':waygate,'sluice_stone':gate_stone,'root_screen':root_screen,'spring_rock':spring_rock,'moss_shards':fragments}

def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--output',type=Path,default=ROOT.parent.parent/'assets/models/arena/sky_terrace');opts=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
 opts.output.mkdir(parents=True,exist_ok=True)
 for key,build in ASSETS.items():
  bpy.ops.wm.read_factory_settings(use_empty=True);f=PropForge(P);build(f);o=f.asset_mesh(key,('weathered stone and roots','water glass'));o['role']='Original hanging garden art; gameplay supplies all physical rules.'
  op=bpy.ops.export_scene.gltf
  assert 'FINISHED' in op(**allowed(op,dict(filepath=str(opts.output/(key+'.glb')),export_format='GLB',export_yup=True,export_animations=False,export_skins=False,export_materials='EXPORT',export_vertex_color='ACTIVE',export_normals=True,export_attributes=False,export_texcoords=False,export_extras=True,export_cameras=False,export_lights=False)))
  o.data.calc_loop_triangles();print(f'TERRACE {key}: {len(o.data.loop_triangles)} triangles',flush=True)
if __name__=='__main__':main()
