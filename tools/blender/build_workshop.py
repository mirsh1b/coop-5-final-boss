#!/usr/bin/env blender
"""Author original Citadel architecture without features, shaders or physics."""
from pathlib import Path
import argparse,json,sys
import bpy

HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path:sys.path.insert(0,str(HERE))
from build_bosses import allowed,look,setup_studio
from forge_props import PropForge
from workshop_props import ASSETS,EMISSION,SWATCHES

def build(key,args):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    f=PropForge(SWATCHES)
    ASSETS[key](f)
    prop=f.asset_mesh(key,('Citadel stone and enamel','restrained local glow'),EMISSION[key])
    prop['role']='non-colliding workshop architecture with floor-aligned pivot'
    scene=bpy.context.scene
    scene.unit_settings.system='METRIC'
    scene.unit_settings.scale_length=1.0
    args.output.mkdir(parents=True,exist_ok=True)
    out=args.output/(key+'.glb')
    op=bpy.ops.export_scene.gltf
    settings=allowed(op,dict(filepath=str(out),export_format='GLB',export_yup=True,
        export_animations=False,export_skins=False,export_materials='EXPORT',export_normals=True,
        export_vertex_color='ACTIVE',export_attributes=False,export_texcoords=False,
        export_extras=True,export_cameras=False,export_lights=False))
    assert 'FINISHED' in op(**settings)
    prop.data.calc_loop_triangles()
    print('FORGE-WORKSHOP '+json.dumps({'id':key,'triangles':len(prop.data.loop_triangles),
          'materials':len(prop.data.materials),'bytes':out.stat().st_size}),flush=True)
    if args.source:
        args.source.mkdir(parents=True,exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(args.source/(key+'.blend')),compress=True)
    if args.preview:
        setup_studio(args.preview,key,False,args.samples)
        scene.render.threads=2
        scene.render.resolution_x=465;scene.render.resolution_y=490
        scene.camera.data.ortho_scale=3.60
        scene.camera.location=(4.2,-9.3,5.65)
        look(scene.camera,(0,0,1.14))
        scene.render.filepath=str(args.preview/(key+'.png'))
        bpy.ops.render.render(write_still=True)

def cli():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--props',default=','.join(ASSETS))
    p.add_argument('--output',type=Path,default=HERE.parent.parent/'assets/models/workshop')
    p.add_argument('--source',type=Path)
    p.add_argument('--preview',type=Path)
    p.add_argument('--samples',type=int,default=18)
    args=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    for key in args.props.split(','):
        if key not in ASSETS:p.error('unknown workshop prop '+key)
        build(key,args)
if __name__=='__main__':cli()
