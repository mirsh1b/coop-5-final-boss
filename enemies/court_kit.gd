extends RefCounted
## The four implements share one immutable imported mesh but never share poses.
## Their pivots all lie inside the glove; nest unused vertices inside that
## opaque volume without a zero-scale (singular skinning matrix).
const BONES: Array[StringName] = [&"Kit.Tower",&"Kit.Furnace",&"Kit.Prism",&"Kit.Standard"]
const CLIPS: Array[StringName] = [&"cast",&"cast_censer",&"cast_prism",&"cast_standard"]
const READIES: Array[StringName] = [&"idle",&"ready_censer",&"ready_prism",&"ready_standard"]
const NESTED := Vector3(.001,.001,.001)
var _skeleton: Skeleton3D
var _bones := PackedInt32Array()
var _slot := 0

func bind(rig: Node, slot: int) -> void:
	var skeletons := rig.find_children("*","Skeleton3D",true,false)
	if skeletons.size()!=1:
		return
	_skeleton = skeletons[0] as Skeleton3D
	_slot = clampi(slot,1,4)-1
	for label: StringName in BONES:
		var j := _skeleton.find_bone(label)
		if j<0:
			_bones.clear()
			return
		_bones.append(j)
	apply()

func apply() -> void:
	if _bones.size()!=4 or not is_instance_valid(_skeleton):
		return
	for i in 4:
		var target := Vector3.ONE if i==_slot else NESTED
		if not _skeleton.get_bone_pose_scale(_bones[i]).is_equal_approx(target):
			_skeleton.set_bone_pose_scale(_bones[i],target)
