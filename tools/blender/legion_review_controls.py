"""Artist-only viewport controls. Install strictly AFTER exporting the game GLB."""
from math import radians
import bpy
from mathutils import Quaternion,Vector
from court_marshals import KEY as COURT,LABELS as KITS
from sky_vanguard import HERO as SKY

def _property(rig,key,limit,hint):
    rig[key]=1
    rig.id_properties_ui(key).update(min=1,max=limit,soft_min=1,soft_max=limit,default=1,description=hint)

def _driver(bone,channel,key,axis,expression,rig):
    d=bone.driver_add(channel,axis).driver;d.type='SCRIPTED'
    v=d.variables.new();v.name='mode';v.type='SINGLE_PROP'
    v.targets[0].id=rig;v.targets[0].data_path=f'["{key}"]'
    # Simple expressions only, no Python namespace, imported addon or autorun.
    d.expression=expression

def install(rig,actions,key):
    if key not in (COURT,SKY):return
    prefix='Kit.' if key==COURT else 'Vane.'
    # The raw export deliberately retains neutral keys on the optional kit
    # joints. Only in this editable/preview copy replace them with a selector.
    for action in actions:
        for curve in list(action.fcurves):
            if curve.data_path.startswith('pose.bones["'+prefix):action.fcurves.remove(curve)
    if key==COURT:
        prop='review_slot'
        _property(rig,prop,4,'1 Tower; 2 Censer; 3 Prism; 4 Standard. Does not change the body action.')
        for slot,label in enumerate(KITS,1):
            bone=rig.pose.bones['Kit.'+label]
            for i in range(3):_driver(bone,'scale',prop,i,f'1.0 if mode=={slot} else 0.001',rig)
        text='Select the armature, then Object Properties > Custom Properties > review_slot.\n1 = tower shield, 2 = suspended censer, 3 = three-point prism, 4 = split standard.\nUse the Action Editor for the four neutral stances, four slot casts or the hostile standard command.\n'
    else:
        prop='review_phase'
        _property(rig,prop,3,'1 folded; 2 single panel; 3 both panels. Does not change the body action.')
        for side,angles in (('L',(0,-49,-65)),('R',(0,5,65))):
            joint='Vane.'+side;bone=rig.pose.bones[joint]
            axis=rig.data.bones[joint].matrix_local.to_quaternion().inverted()@Vector((0,-1,0))
            qs=[Quaternion(axis,radians(deg)).normalized() for deg in angles]
            for i in range(4):
                values=[f'{q[i]:.12g}' for q in qs]
                _driver(bone,'rotation_quaternion',prop,i,
                       f'{values[0]} if mode<1.5 else ({values[1]} if mode<2.5 else {values[2]})',rig)
        text='Select the armature, then Object Properties > Custom Properties > review_phase.\n1 = folded, 2 = single panel, 3 = both panels.\nPair with cast / cast_crosswind / cast_downbeat in the Action Editor.\n'
    note=bpy.data.texts.new('ARTIST NOTES - stage and slot controls')
    note.write(text+'\nThese inspection controls are editable Blender data only. The game uses its host/replica phase or slot. No mesh has a gameplay callback.\n')
    # These are portable artist files: no local file-browser bookmark or
    # renderer output path. Open on the face/materials, not an empty grid.
    bpy.context.scene.render.filepath='//renders/'
    rig.show_in_front=False;rig.data.display_type='STICK'
    framed_at=Vector((0.,0.,1.43 if key==SKY else 1.29))
    view_rotation=Vector((-3.2,8.,-2.4)).to_track_quat('-Z','Y')
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                if space.type=='FILE_BROWSER' and space.params:
                    space.params.directory=b'//'
                elif space.type=='VIEW_3D' and space.region_3d:
                    space.region_3d.view_perspective='ORTHO'
                    space.region_3d.view_location=framed_at
                    space.region_3d.view_rotation=view_rotation
                    space.region_3d.view_distance=5.8 if key==SKY else 5.2
                    space.shading.type='SOLID';space.shading.color_type='VERTEX'
    bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);bpy.context.view_layer.objects.active=rig
    bpy.context.view_layer.update()
    return prop

def select(rig,prop,val,frame):
    if prop:
        rig[prop]=int(val)
        rig.update_tag()
        bpy.context.scene.frame_set(frame)
        bpy.context.view_layer.update()
