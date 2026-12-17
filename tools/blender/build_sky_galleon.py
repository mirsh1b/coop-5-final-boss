#!/usr/bin/env blender
"""Build the original ornamental silhouette for the wave-25 sky cameo."""
from pathlib import Path
import argparse
import json
import sys
import bpy

HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path:sys.path.insert(0,str(HERE))
from build_bosses import allowed,look,setup_studio
from forge_props import PropForge
from sky_galleon import SWATCHES,build

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--output',type=Path,default=HERE.parent.parent/'assets/models/arena/citadel')
p.add_argument('--source',type=Path)
p.add_argument('--preview',type=Path)
a=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
bpy.ops.wm.read_factory_settings(use_empty=True)
f=PropForge(SWATCHES)
build(f)
art=f.asset_mesh('sky_galleon',('storybook hardwood and linen','foil and lanterns'),'e9dbd2')
art['role']='silent original sky scenery; no collision or gameplay'
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
scene.unit_settings.scale_length=1.0
a.output.mkdir(parents=True,exist_ok=True)
out=a.output/'sky_galleon.glb'
op=bpy.ops.export_scene.gltf
assert 'FINISHED' in op(**allowed(op,dict(filepath=str(out),export_format='GLB',export_yup=True,
    export_animations=False,export_skins=False,export_materials='EXPORT',export_normals=True,
    export_vertex_color='ACTIVE',export_attributes=False,export_texcoords=False,
    export_extras=True,export_cameras=False,export_lights=False)))
art.data.calc_loop_triangles()
print('SKY-GALLEON '+json.dumps({'triangles':len(art.data.loop_triangles),'size':out.stat().st_size,
    'surfaces':len(art.data.materials)}),flush=True)
if a.source:
    a.source.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(a.source/'sky_galleon.blend'),compress=True)
if a.preview:
    setup_studio(a.preview,'sky_galleon',False,18)
    scene.render.threads=2
    scene.render.resolution_x=580
    scene.render.resolution_y=448
    scene.camera.data.ortho_scale=6.05
    for name in ('Preview backdrop','Preview turntable'):
        bpy.data.objects[name].hide_render=True
    for key,cam in [('deck',(7.,-12.,4.75)),('underway',(-8.1,-10.8,-2.71))]:
        scene.camera.location=cam
        look(scene.camera,(0,0,1.1))
        scene.render.filepath=str(a.preview/(key+'.png'))
        bpy.ops.render.render(write_still=True)
