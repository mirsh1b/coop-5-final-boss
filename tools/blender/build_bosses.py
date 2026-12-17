#!/usr/bin/env blender
"""Blender entry point: blender -b -t 2 -P tools/blender/build_bosses.py -- [options]."""
from __future__ import annotations
import argparse
from pathlib import Path
import sys
import json

import bpy
from mathutils import Vector

HERE=Path(__file__).resolve().parent
ROOT=HERE.parent.parent
sys.path.insert(0,str(HERE))
from forge_geometry import Forge,mat,rgb
from forge_rig import Humanoid
from forge_actions import bake,CLIPS
from hero_designs import MAIN,sculpt_palette
from hero_apex import APEX
from alternate_apex import ALTERNATE_APEX
from stone_storm import EXTRA
from creature_designs import CREATURES
APEX.update(ALTERNATE_APEX)
MAIN.update(EXTRA)
MAIN.update({key:model for key,(_rig,model) in CREATURES.items()})


def allowed(op,kwargs):
    props=op.get_rna_type().properties
    return {k:v for k,v in kwargs.items() if k in props}


def export_actor(key,form,args):
    evolved=form != 'base'
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene;scene.render.fps=30
    scene.unit_settings.system='METRIC';scene.unit_settings.scale_length=1.0
    hum=CREATURES[key][0]() if key in CREATURES else Humanoid(key);rig=hum.build(key.title())
    f=Forge(sculpt_palette())
    if form=='apex':APEX[key](f,hum)
    else:MAIN[key](f,hum,evolved)
    ob=f.mesh(key.title()+' / forged skin',rig)
    rig['actor_id']=key;rig['evolution']={'base':0,'evolved':1,'apex':2}[form]
    hum.anchors()
    names=args.clips.split(',') if args.clips else None
    actions=bake(hum,names)
    # glTF local forward +Z after the built-in Blender -Y -> glTF +Z conversion.
    args.output.mkdir(parents=True,exist_ok=True)
    base=key+{'base':'','evolved':'_evo','apex':'_apex'}[form]
    path=args.output/(base+'.glb')
    rig.animation_data.action=actions[0]
    scene.frame_start=1;scene.frame_end=max(round(a.frame_range.y) for a in actions);scene.frame_set(1)
    bpy.context.view_layer.update()
    op=bpy.ops.export_scene.gltf
    choices=dict(filepath=str(path),export_format='GLB',export_yup=True,export_animations=True,
       export_animation_mode='ACTIONS',export_anim_single_armature=True,export_force_sampling=True,export_frame_step=2,
       export_optimize_animation_size=True,export_all_influences=False,export_skins=True,
       export_def_bones=False,export_extras=True,export_cameras=False,export_lights=False,
       export_texcoords=False,export_normals=True,export_tangents=False,export_attributes=False,
       export_leaf_bone=False,export_morph=False,export_reset_pose_bones=True,export_materials='EXPORT')
    settings=allowed(op,choices)
    assert 'export_animation_mode' in settings,'Blender 4.3 or newer glTF exporter required'
    result=op(**settings);assert 'FINISHED' in result,result
    manifest={'id':key,'form':form,'bone_count':len(rig.data.bones),
              'vertices':len(ob.data.vertices),'faces':len(ob.data.polygons),'clips':[a.name for a in actions],
              'glb_bytes':path.stat().st_size,'ready_local_game':True}
    print('FORGE '+json.dumps(manifest),flush=True)
    if args.source:
        args.source.mkdir(parents=True,exist_ok=True)
        rig.animation_data.action=actions[0];scene.frame_set(1)
        bpy.ops.wm.save_as_mainfile(filepath=str(args.source/(base+'.blend')),compress=True)
    if args.preview:
        setup_studio(args.preview,key,evolved,args.samples)
        frames=args.frames.split(',') if args.frames else ['idle:9:front','walk:7:back','attack_1:12:front']
        for row in frames:
            name,n,angle=row.split(':');a=next((a for a in actions if a.name==name),None)
            if not a:continue
            rig.animation_data.action=a;scene.frame_set(int(n))
            studio_view(angle,key,evolved,form=='apex')
            scene.render.filepath=str(args.preview/(base+'-'+name+'-'+n+'-'+angle+'.png'))
            bpy.ops.render.render(write_still=True)
    return manifest


def look(ob,target):ob.rotation_euler=(Vector(target)-ob.location).to_track_quat('-Z','Y').to_euler()


def setup_studio(out,key,evolved,samples):
    out.mkdir(parents=True,exist_ok=True)
    s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=samples
    s.cycles.use_denoising=False;s.render.threads_mode='FIXED';s.render.threads=3
    s.render.resolution_x=810;s.render.resolution_y=925;s.render.resolution_percentage=100
    s.render.image_settings.file_format='PNG';s.view_settings.view_transform='AgX'
    s.world=bpy.data.worlds.new('Forge studio');s.world.use_nodes=True
    bg=s.world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(.045,.056,.084,1);bg.inputs['Strength'].default_value=.45
    bpy.ops.mesh.primitive_plane_add(size=30,location=(0,0,-.16));floor=bpy.context.object;floor.name='Preview backdrop'
    floor.data.materials.append(mat('Studio floor','1a2439',.18,.81))
    bpy.ops.mesh.primitive_cylinder_add(vertices=16,radius=3.05,depth=.18,location=(0,.17,-.09));stage=bpy.context.object
    stage.name='Preview turntable';stage.data.materials.append(mat('Stage dark stone','384158',.26,.76))
    bevel=stage.modifiers.new('Preview softened edges','BEVEL');bevel.width=.05;bevel.segments=2
    shade('Warm broad key',(3.5,-7,9.4),(0,0,2.7),1350,6.0,(1,.84,.72))
    shade('Cool velvet fill',(-5.6,-2.5,5.6),(0,0,2.4),950,7.0,(.49,.62,1))
    shade('Hard upper rim',(2.8,5.2,7.9),(0,0,3.0),2300,4.2,(.73,.86,1))
    shade('Green or copper kick',(-5.2,4.0,3.7),(0,0,1.8),620,5.,(.57,1,.65) if key=='mortis' else (1,.57,.3))
    c=bpy.data.cameras.new('Preview camera');ob=bpy.data.objects.new('Preview camera',c);s.collection.objects.link(ob)
    s.camera=ob;c.type='ORTHO'


def shade(name,position,target,power,diameter,color):
    la=bpy.data.lights.new(name,'AREA');la.energy=power;la.shape='DISK';la.size=diameter;la.color=color
    o=bpy.data.objects.new(name,la);bpy.context.scene.collection.objects.link(o);o.location=position;look(o,target)


def studio_view(angle,key,evolved,apex=False):
    s=bpy.context.scene;c=s.camera
    if angle=='front':c.location=(6.9,-13.8,7.3)
    elif angle=='back':c.location=(-6.9,13.8,7.5)
    else:c.location=(12.0,-2.8,5.6)
    target=(0,.02,2.67 if not evolved else 2.79)
    c.data.ortho_scale=8.45 if not evolved else 9.75
    if apex:
        c.data.ortho_scale=10.15;target=(0,.05,3.0)
    if key=='drakar':
        c.data.ortho_scale=13.0 if apex else (11.6 if not evolved else 12.0);target=(0,.42,2.37 if apex else 2.25)
    if key=='glups':
        c.data.ortho_scale=8.8 if apex else (7.8 if not evolved else 8.3);target=(0,.04,2.37 if apex else 2.27)
    look(c,target)


def cli():
    tail=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--actors',default='vulkan,mortis')
    p.add_argument('--forms',choices=('base','evolved','both','apex','all'),default='both')
    p.add_argument('--clips',help='optional comma list; default all named actions')
    p.add_argument('--output',type=Path,default=ROOT/'assets/actors')
    p.add_argument('--source',type=Path,help='save an optional editable Blender project outside git')
    p.add_argument('--preview',type=Path,help='render internal studio PNGs outside the shared project')
    p.add_argument('--samples',type=int,default=20)
    p.add_argument('--frames',help='comma-delimited clip:frame:angle list; angle front/back/side')
    args=p.parse_args(tail)
    for key in args.actors.split(','):
        if key not in MAIN:p.error('unknown actor '+key)
        forms={'both':('base','evolved'),'all':('base','evolved','apex')}.get(args.forms,(args.forms,))
        for form in forms:
            if form=='apex' and key not in APEX:
                continue
            export_actor(key,form,args)

if __name__=='__main__':cli()
