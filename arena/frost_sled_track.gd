extends "res://arena/terrace_mesh_batch.gd"
## Recessed-looking sled runners in the ice, not enemy markers or hazards.
## Both permanent outside routes are visible even when the central ice is whole.
const DOUBLE_SCRATCH: Array[Vector2] = [Vector2(.055,.37),Vector2(.59,.87)]
const SINGLE_SCRATCH: Array[Vector2] = [Vector2(.26,.64)]
const WEST := [Vector2(.1,-5.7),Vector2(-1.8,-4.7),Vector2(-3.8,-3.6),Vector2(-5.4,-2.0),Vector2(-5.92,-.22),Vector2(-5.54,1.66),Vector2(-4.1,3.10),Vector2(-2.12,3.92),Vector2(.15,5.25)]
const EAST := [Vector2(.1,-5.7),Vector2(2.0,-4.35),Vector2(3.94,-3.05),Vector2(4.96,-1.63),Vector2(5.36,.1),Vector2(4.92,1.78),Vector2(3.44,3.02),Vector2(1.84,4.02),Vector2(.15,5.25)]
# An irregular meltwater tongue crosses the ridge. It must not resemble a
# closed ring beneath the red enemy line or a blue support-zone boundary.
const BASIN := [Vector2(-4.92,-1.30),Vector2(-3.32,-1.98),Vector2(-1.92,-1.83),Vector2(-1.43,-3.59),Vector2(-.83,-5.13),Vector2(.23,-6.17),Vector2(1.17,-4.48),Vector2(2.04,-2.51),Vector2(3.21,-1.89),Vector2(4.21,-1.12),Vector2(4.63,.24),Vector2(3.95,1.14),Vector2(2.98,1.41),Vector2(1.54,2.04),Vector2(1.13,4.29),Vector2(.08,5.88),Vector2(-.87,4.78),Vector2(-1.31,2.99),Vector2(-2.20,1.80),Vector2(-3.66,1.53),Vector2(-4.89,1.14)]
func _ready() -> void:
	_basin()
	var pass_through: Array=[Vector2(.1,-5.7),Vector2(-.1,-3.30),Vector2(-.17,-1.28),Vector2(.04,-.54),Vector2(.03,.54),Vector2(-.16,1.40),Vector2(.02,3.11),Vector2(.15,5.25)]
	for route: Array in [WEST,EAST,pass_through]:
		_runners(route)
	_commit("EtchedSledgeRunners",false)

func _floor_point(p: Vector2, height: float) -> Vector3: return Vector3(p.x,height,p.y)

func _basin() -> void:
	# One opaque draw together with the runners. The outer line is irregular
	# wind-polished firn, a readable local ground treatment, not a circular warning.
	var ice: Array[Color]=[Color("728c9d"),Color("758f9d"),Color("788f9d"),Color("738a98")]
	var rim: Array[Color]=[Color("8295a1"),Color("899ba5"),Color("7d929e")]
	for i in BASIN.size():
		var a:Vector2=BASIN[i]
		var b:Vector2=BASIN[(i+1)%BASIN.size()]
		var m:Vector2=a*(.82+.028*float(i%3))
		var n:Vector2=b*(.82+.028*float((i+1)%3))
		# Exposed windward streaks stop at the corners; no perimeter outline.
		var margin:Color = rim[i%3] if i in [3,4,8,13,16,19] else ice[posmod(i*7,4)]
		_quad(_floor_point(a,.036),_floor_point(b,.036),_floor_point(n,.039),_floor_point(m,.039),Vector3.UP,margin)
		_tri(_floor_point(m,.039),_floor_point(n,.039),Vector3(.24,.040,-.18),Vector3.UP,ice[posmod(i*7,4)])

func _runners(points: Array) -> void:
	var dirs: Array[Vector2]=[]
	for i in points.size():
		var low: Vector2=points[maxi(i-1,0)]
		var high: Vector2=points[mini(i+1,points.size()-1)]
		var tangent:=(high-low).normalized()
		dirs.append(Vector2(-tangent.y,tangent.x))
	for i in range(points.size()-1):
		var a:Vector2=points[i]
		var b:Vector2=points[i+1]
		for edge: int in [-1,1]:
			# Wheels scratch intermittent, staggered lines through blown snow. The
			# two bypasses read as paths, never a pair of solid concentric hoops.
			var phase:=posmod(i+edge,3)
			var intervals:Array[Vector2]=DOUBLE_SCRATCH if phase!=1 else SINGLE_SCRATCH
			for interval:Vector2 in intervals:
				var an:Vector2=dirs[i].lerp(dirs[i+1],interval.x).normalized()
				var bn:Vector2=dirs[i].lerp(dirs[i+1],interval.y).normalized()
				var va:Vector2=a.lerp(b,interval.x)+an*(float(edge)*.41)
				var vb:Vector2=a.lerp(b,interval.y)+bn*(float(edge)*.41)
				_paint_strip(va,vb,an,bn,.035,Color("768d9a"))
				if phase==0: _paint_strip(va+an*.046,vb+bn*.046,an,bn,.014,Color("9aabb2"))

func _paint_strip(a: Vector2,b: Vector2,an: Vector2,bn: Vector2,half: float,colour: Color) -> void:
	var p:=a-an*half
	var q:=a+an*half
	var u:=b+bn*half
	var v:=b-bn*half
	_quad(Vector3(p.x,.051,p.y),Vector3(q.x,.051,q.y),Vector3(u.x,.051,u.y),Vector3(v.x,.051,v.y),Vector3.UP,colour)
