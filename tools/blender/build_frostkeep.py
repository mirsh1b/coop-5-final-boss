#!/usr/bin/env blender
"""Original Frostkeep landmark production and isolated studio renders."""
from pathlib import Path
import argparse,json,sys
import bpy

HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path:sys.path.insert(0,str(HERE))
from build_bosses import allowed,look,setup_studio
from forge_props import PropForge
from frostkeep_props import ASSETS,SWATCHES

FRAMING={
    'crystal_arch':(6.9,2.66),
    'ice_monolith':(4.29,1.62),
    'wind_bell':(2.48,1.03),
}

def build(key,args):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    f=PropForge(SWATCHES)
    ASSETS[key](f)
    obj=f.asset_mesh(key)
    obj['role']='non-colliding original environment landmark'
    s=bpy.context.scene
    s.unit_settings.system='METRIC'
    s.unit_settings.scale_length=1.0
    args.output.mkdir(parents=True,exist_ok=True)
    out=args.output/(key+'.glb')
    op=bpy.ops.export_scene.gltf
    settings=allowed(op,dict(filepath=str(out),export_format='GLB',export_yup=True,
          export_animations=False,export_skins=False,export_materials='EXPORT',
          export_normals=True,export_vertex_color='ACTIVE',export_attributes=False,
          export_texcoords=False,export_extras=True,export_cameras=False,export_lights=False))
    assert 'FINISHED' in op(**settings)
    obj.data.calc_loop_triangles()
    print('FORGE-PLACE '+json.dumps({'id':key,'bytes':out.stat().st_size,
        'triangles':len(obj.data.loop_triangles),'materials':len(obj.data.materials)}),flush=True)
    if args.source:
        args.source.mkdir(parents=True,exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(args.source/(key+'.blend')),compress=True)
    if args.preview:
        setup_studio(args.preview,key,False,args.samples)
        s.render.threads=2
        s.render.resolution_x=540;s.render.resolution_y=605
        scale,z=FRAMING[key]
        s.camera.data.ortho_scale=scale
        lamp=bpy.data.objects['Green or copper kick']
        lamp.data.color=(.28,.68,1.)
        lamp.data.energy=900
        s.camera.location=(5.,-12.6,5.4 if key!='wind_bell' else 3.5)
        look(s.camera,(0,0,z))
        s.render.filepath=str(args.preview/(key+'.png'))
        bpy.ops.render.render(write_still=True)


def cli():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--props',default=','.join(ASSETS))
    p.add_argument('--output',type=Path,default=HERE.parent.parent/'assets/models/arena/frostkeep')
    p.add_argument('--source',type=Path)
    p.add_argument('--preview',type=Path)
    p.add_argument('--samples',type=int,default=20)
    args=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    for key in args.props.split(','):
        if key not in ASSETS:p.error('unknown Frostkeep prop '+key)
        build(key,args)

if __name__=='__main__':
    cli()
