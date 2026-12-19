#!/usr/bin/env blender
"""Two original readable civic signs: no external paths, lettering, texture or effects."""
from __future__ import annotations

import argparse
from math import cos, sin, tau, pi
from pathlib import Path
import sys
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from forge_props import PropForge
from build_bosses import allowed

COLORS = {'wrought':'4e606e', 'blue_iron':'4b6471', 'bright':'b3b0a1', 'gold':'bc9568',
          'gold_face':'d7ae79','velvet':'725e64','gold_trim':'bf9a76','teal':'658988',
          'teal_face':'91b3a5','teal_trim':'859d94','warm_slate':'7d777a','gray_top':'a39c9b',
          'ivory':'dac5a0','wood':'6a6870','dark':'4e5764','rivets':'d4bc92'}
PALETTE = {key:(value,False) for key,value in COLORS.items()}

def footing(f, x, y, z, w, d, h, color, cap=None):
    f.prism([(x-w/2,y-d/2),(x+w/2,y-d/2),(x+w/2,y+d/2),(x-w/2,y+d/2)],z,z+h,color,cap,bevel=.075)

def relief(f, poly, y, depth, color, edge):
    f.relief(poly,y,depth,color,edge)

def stroke(f, xy, y, width, color):
    f.curve([(x,y,z) for x,z in xy], width, color, 5)

def post(f, mode):
    book = mode == 'book'
    metal = 'wrought' if book else 'blue_iron'
    frame = 'gold' if book else 'teal_trim'
    enamel = 'velvet' if book else 'teal'
    brush = 'gold_face' if book else 'teal_face'
    right = .85 if book else .98
    for side in (-1,1):
        x=side*right
        footing(f,x,0,0,.68,.72,.24,'warm_slate','gray_top')
        footing(f,x,0,.18,.48,.52,.33,'wrought',frame)
        footing(f,x,0,.46,.24,.31,2.82,metal)
        footing(f,x,0,2.80,.32,.38,.26,'dark',frame)
        footing(f,x,0,3.23,.37,.45,.28,metal,frame)
        f.gem((x,0,3.59),(.19,.22,.38),(metal,frame,'bright'),6)
    # Bare iron bars do not make a ring-shaped spell warning; each inscription
    # hangs on its real crossbeam and is readable by geometry and value.
    footing(f,0,0,2.58,right*2.00,.24,.13,metal,frame)
    footing(f,0,0,3.48,right*2.08,.24,.16,metal,frame)
    width=1.69 if book else 1.52
    def board(k):
        x=width*.5*k
        return [(-x,2.63),(-x,3.19),(-.78*x,3.42),(-.22*x,3.42),(0,3.60),(.22*x,3.42),(.78*x,3.42),(x,3.19),(x,2.63),(0,2.47)]
    relief(f,board(1.0),-.20,.23,frame,metal)
    inner=[(x*.88,3.03+(z-3.03)*.87) for x,z in board(1.0)]
    relief(f,inner,-.276,.085,enamel,'dark')
    if book:
        # Distinct codex silhouette, embossed gutter and four short lines.
        left=[(-.57,3.24),(-.27,3.23),(-.03,3.08),(-.03,2.77),(-.31,2.89),(-.57,2.89)]
        for sign in (-1,1):
            relief(f,[(x*sign,z) for x,z in left],-.347,.055,brush,frame)
            stroke(f,[(sign*x,z) for x,z in [(-.47,3.13),(-.28,3.12),(-.17,3.052)]],-.39,.022,'ivory')
            stroke(f,[(sign*x,z) for x,z in [(-.47,3.048),(-.27,3.031),(-.17,2.971)]],-.39,.018,'ivory')
        stroke(f,[(0,2.73),(0,3.23)],-.401,.038,'ivory')
    else:
        # The exchange's meridian is drawn as a long rhombus around its pivot,
        # not mistaken for the book or for the glowing color of a friendly aid.
        diamond=[(-.58,3.03),(0,3.34),(.58,3.03),(0,2.72),(-.58,3.03)]
        stroke(f,diamond,-.35,[.058,.061,.061,.061,.058],brush)
        stroke(f,[(-.33,2.90),(.32,3.16)],-.40,.049,'ivory')
        f.gem((0,-.43,3.03),(.13,.04,.13),('ivory',brush,'gold'),6)
    for x in (-width*.30,width*.30):
        f.gem((x,-.320,3.33),(.04,.035,.04),(frame,'rivets','ivory'),5)

def export():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--output',type=Path,default=HERE.parents[1]/'assets/models/arena/astral_borough')
    o=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    o.output.mkdir(parents=True,exist_ok=True)
    for name,style in [('moon_bindery_sign','book'),('meridian_exchange_sign','meridian')]:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        f=PropForge(PALETTE)
        post(f,style)
        mesh=f.asset_mesh(name,('opaque painted civic enamel','unused'), 'b7afa0')
        mesh['role']='Original Astral Borough wayfinding; decorative sign outside the hard perimeter, no collider.'
        op=bpy.ops.export_scene.gltf
        settings=dict(filepath=str(o.output/(name+'.glb')),export_format='GLB',export_yup=True,export_animations=False,
            export_skins=False,export_materials='EXPORT',export_vertex_color='ACTIVE',export_normals=True,
            export_attributes=False,export_texcoords=False,export_extras=True,export_cameras=False,export_lights=False)
        assert 'FINISHED' in op(**allowed(op,settings))
        mesh.data.calc_loop_triangles()
        print('ASTRAL SIGN',name,len(mesh.data.loop_triangles),'triangles',flush=True)

if __name__=='__main__': export()
