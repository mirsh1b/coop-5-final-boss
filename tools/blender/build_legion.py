#!/usr/bin/env blender
"""Build the original Citadel legion GLBs; see README for the Godot checks."""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import sys

import bpy

HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path: sys.path.insert(0,str(HERE))
from build_bosses import allowed, look, setup_studio
from legion_review_controls import install as install_review, select as review_mode
from forge_geometry import Forge
from court_marshals import KEY as COURT, CLIPS as KIT_CLIPS, READIES as KIT_IDLE
from sky_vanguard import HERO as SKY
from celestial_duet import DUET
from field_specialists import SPECIALISTS
from field_adepts import FIELD_ADEPTS, bake_two_surfaces
from legion_designs import Legionnaire, PROFILES, forge_actor, palette
from legion_motion import bake_legion, nominal_gaits


def build(key,args):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=bpy.context.scene;s.render.fps=30
    s.unit_settings.system='METRIC';s.unit_settings.scale_length=1.0
    h=Legionnaire(key)
    rig=h.build(key.title())
    f=Forge(palette(key));forge_actor(f,h,key)
    ob=f.mesh(key.title()+' / original legion costume',rig)
    if key in (*FIELD_ADEPTS, *SPECIALISTS, *DUET, SKY, COURT):
        bake_two_surfaces(ob)
    actions=bake_legion(h)
    args.output.mkdir(parents=True,exist_ok=True)
    path=args.output/(key+'.glb')
    rig.animation_data.action=actions[0]
    s.frame_start=1;s.frame_end=max(round(a.frame_range.y) for a in actions);s.frame_set(1)
    bpy.context.view_layer.update()
    op=bpy.ops.export_scene.gltf
    options=dict(filepath=str(path),export_format='GLB',export_yup=True,export_animations=True,
       export_animation_mode='ACTIONS',export_anim_single_armature=True,export_force_sampling=True,export_frame_step=2,
       export_optimize_animation_size=True,export_all_influences=False,export_skins=True,
       export_def_bones=False,export_extras=True,export_cameras=False,export_lights=False,
       export_texcoords=False,export_normals=True,export_tangents=False,export_attributes=False,
       export_leaf_bone=False,export_morph=False,export_reset_pose_bones=True,export_materials='EXPORT')
    result=op(**allowed(op,options))
    assert 'FINISHED' in result,result
    ob.data.calc_loop_triangles()
    print('FORGE-LEGION '+json.dumps({'kind':key,'bytes':path.stat().st_size,'joints':len(rig.data.bones),
      'triangles':len(ob.data.loop_triangles),'actions':[a.name for a in actions],
      'speed':nominal_gaits(key),'contact':next(a['visible_contact_seconds'] for a in actions if a.name=='cast')}),flush=True)
    control=install_review(rig,actions,key) if args.source or args.preview else None
    if args.source:
        args.source.mkdir(parents=True,exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(args.source/(key+'.blend')),compress=True)
    if args.preview:
        setup_studio(args.preview,key,False,args.samples)
        s.render.resolution_x=380;s.render.resolution_y=446
        camera=s.camera;camera.data.ortho_scale=(2.84 if key in (*DUET,*SPECIALISTS) else 2.52)*h.size
        samples=[('idle',15),('cast',round(PROFILES[key][2]*30)+1)]
        if key in DUET: samples.extend([('kneel',24),('death',36)])
        if key==COURT:
            samples=[(clip,17) for clip in KIT_IDLE]+[(clip,n) for clip in KIT_CLIPS for n in (26,33,39)]
            camera.data.ortho_scale=2.68*h.size
        if key==SKY:
            samples=[('idle',15)]+[(clip,n) for clip in ('cast','cast_crosswind','cast_downbeat') for n in (30,40,47)]
            camera.data.ortho_scale=2.86*h.size
        for name,frame in samples:
            rig.animation_data.action=next(a for a in actions if a.name==name)
            s.frame_set(frame)
            if key==COURT:
                role=KIT_IDLE.index(name) if name in KIT_IDLE else min(KIT_CLIPS.index(name),3)
                review_mode(rig,control,role+1,frame)
            elif key==SKY:
                review_mode(rig,control,{'cast_crosswind':2,'cast_downbeat':3}.get(name,1),frame)
            camera.location=(3.2,-8,3.4)
            look(camera,(0,0,1.01*h.size))
            s.render.filepath=str(args.preview/(key+'-'+name+('-'+str(frame) if key in (COURT,SKY) else '')+'.png'))
            bpy.ops.render.render(write_still=True)


def cli():
    tail=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--enemies',default=','.join(PROFILES))
    p.add_argument('--output',type=Path,default=HERE.parent.parent/'assets/models/enemies')
    p.add_argument('--source',type=Path)
    p.add_argument('--preview',type=Path)
    p.add_argument('--samples',type=int,default=22)
    args=p.parse_args(tail)
    for key in args.enemies.split(','):
        if key not in PROFILES: p.error('unknown legion model '+key)
        build(key,args)

if __name__=='__main__':
    cli()
