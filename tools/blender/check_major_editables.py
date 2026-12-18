"""Reopen the delivered artist files from scratch, without script autorun."""
import bpy,sys,json
from pathlib import Path
from math import degrees
from mathutils import Quaternion
base=Path(sys.argv[sys.argv.index('--')+1]);evidence={}
for kind in ['dragon_slayer','general']:
 path=base/(kind+'.blend');bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=True)
 rig=next(o for o in bpy.data.objects if o.type=='ARMATURE')
 assert len([o for o in bpy.data.objects if o.type=='MESH'])==1
 assert len(bpy.data.actions)==(11 if kind=='dragon_slayer' else 14)
 assert bpy.data.texts.get('ARTIST NOTES - stage and slot controls')
 assert not bpy.utils.blend_paths(absolute=True,packed=True,local=False)
 assert all(scene.render.filepath.startswith('//') for scene in bpy.data.scenes)
 assert all(space.params.directory==b'//' for screen in bpy.data.screens for area in screen.areas
            for space in area.spaces if space.type=='FILE_BROWSER' and space.params)

 output={}
 if kind=='general':
  for k in range(1,5):
   rig['review_slot']=k;rig.update_tag()
   vals={}
   for t in (1,9,24,32):
    bpy.context.scene.frame_set(t);bpy.context.view_layer.update()
    scales=[round(float(rig.pose.bones['Kit.'+name].scale.x),4) for name in ['Tower','Furnace','Prism','Standard']]
    assert scales==[1.0 if j+1==k else .001 for j in range(4)],(k,t,scales)
    vals[t]=scales
   output[k]=vals
 else:
  for k,expected in [(1,[0,0]),(2,[49,5]),(3,[65,65])]:
   rig['review_phase']=k;rig.update_tag();vals={}
   for t in (1,9,24,32):
    bpy.context.scene.frame_set(t);bpy.context.view_layer.update()
    angles=[round(degrees(Quaternion().rotation_difference(rig.pose.bones['Vane.'+side].rotation_quaternion).angle),2) for side in ['L','R']]
    assert all(abs(n-g)<.03 for n,g in zip(angles,expected)),(k,t,angles)
    vals[t]=angles
   output[k]=vals
 evidence[kind]={'bytes':path.stat().st_size,'actual_editable_actions':len(bpy.data.actions),'working_local_driver_channels':len(rig.animation_data.drivers),'selector_samples':output}
print('EDITABLE-SOURCE-PASS '+json.dumps(evidence,sort_keys=True))
