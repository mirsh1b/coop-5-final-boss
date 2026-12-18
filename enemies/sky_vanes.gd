extends RefCounted
## Applies two *existing, weighted* back-panel joints after the owner's pose.
## No separate meshes, particles, event replay, colliders or gameplay timers.
const SPREAD := [Vector2(0,0), Vector2(49,5), Vector2(65,65)]
const LABELS := [&"Vane.L",&"Vane.R"]
var _skeleton: Skeleton3D
var _bones := PackedInt32Array()
var _rest: Array[Quaternion] = []
var _axes := PackedVector3Array()
var _spread := Vector2.ZERO
var _phase := 0

func bind(rig: Node) -> void:
	var nodes := rig.find_children("*","Skeleton3D",true,false)
	if nodes.size()!=1:
		return
	_skeleton = nodes[0] as Skeleton3D
	for label: StringName in LABELS:
		var j := _skeleton.find_bone(label)
		if j<0:
			_bones.clear()
			return
		_bones.append(j)
		_rest.append(_skeleton.get_bone_rest(j).basis.orthonormalized().get_rotation_quaternion())
		var global_rest := _skeleton.get_bone_global_rest(j).basis.orthonormalized()
		_axes.append((global_rest.inverse()*Vector3.BACK).normalized())

func sample(stage: int, delta: float) -> void:
	if _bones.size()!=2 or not is_instance_valid(_skeleton):
		return
	var current := clampi(stage,1,3)
	var target: Vector2 = SPREAD[current-1]
	if _phase==0 or (_phase!=current and delta<=0.0):
		# A fresh or corrected remote snapshot already belongs to this phase.
		_spread = target
	elif delta>0.0:
		_spread.x = move_toward(_spread.x,target.x,delta*180.0)
		_spread.y = move_toward(_spread.y,target.y,delta*180.0)
	_phase = current
	for i in 2:
		var angle := -_spread.x if i==0 else _spread.y
		var goal := (_rest[i]*Quaternion(_axes[i],deg_to_rad(angle))).normalized()
		# Do not dirty the skeleton once the plates have reached their stop.
		if not _skeleton.get_bone_pose_rotation(_bones[i]).is_equal_approx(goal):
			_skeleton.set_bone_pose_rotation(_bones[i],goal)
