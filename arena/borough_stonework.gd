extends "res://arena/terrace_mesh_batch.gd"
## Single-batch low-contrast surfaces. No mesh/shape per paving stone and no
## physical lips underneath combat effects, exits or workshop pedestals.
const Opening := preload("res://arena/borough_opening.gd")
const ROAD := [Color("677d87"),Color("6d818a"),Color("6a7e89"),Color("6c7f87")]
const WALK := [Color("8a848d"),Color("89858d"),Color("8c868d"),Color("88838c")]
const BOOK := [Color("857b79"),Color("887f7c"),Color("8c817b"),Color("8a7f7b")]
const MARKET := [Color("72898c"),Color("748a88"),Color("778c8d"),Color("74888b")]
const ZONE_PAINT: Array = [ROAD,BOOK,MARKET]
const INLAY := Color("a5947a")
var sites: Array[Vector3] = []
var cables: Array = []

func _ready() -> void:
	_pave()
	_wayfinding()
	_commit("PlazaAndPaving", false)
	_quays()
	_commit("EdgeAndTollArches", true)

func _pave() -> void:
	# Use the same linear vertex-color material for the undercoat and paving.
	# A mismatch with the physical cylinder's albedo made the seams glare white
	# in the real Compatibility renderer, competing with fine combat telegraphs.
	var base := Vector3.UP * .005
	for i in 80:
		var a := float(i)*TAU/80.0
		var b := float(i+1)*TAU/80.0
		_tri(base,base+Vector3(sin(a),0,cos(a))*32.57,base+Vector3(sin(b),0,cos(b))*32.57,Vector3.UP,Color("7d7982"))
	for iz in range(-23, 24):
		for ix in range(-16, 17):
			var z := iz * 1.43
			var x := ix * 2.15 + (.97 if posmod(iz, 2) else 0.0)
			if Vector2(absf(x)+1.08, absf(z)+.74).length() > 32.39: continue
			var route := Opening.pavement_key(Vector2(x,z))
			var key := posmod(ix*5+iz*7+ix*iz, 4)
			var ink: Color = ZONE_PAINT[route][key] if route>=0 else WALK[key]
			var center := Vector3(x, .012, z)
			var half := Vector2(1.039, .681)
			var clipped := .17 + .045 * posmod(ix+iz, 3)
			var outline := [Vector2(-half.x+clipped,-half.y), Vector2(half.x-.095,-half.y),
				Vector2(half.x,-half.y+.11),Vector2(half.x,half.y-.08),Vector2(half.x-.09,half.y),
				Vector2(-half.x+.075,half.y),Vector2(-half.x,half.y-.078),Vector2(-half.x,-half.y+clipped)]
			for k in outline.size():
				var a: Vector2 = outline[k]
				var b: Vector2 = outline[(k+1)%outline.size()]
				_tri(center, center+Vector3(a.x,0,a.y), center+Vector3(b.x,0,b.y), Vector3.UP, ink)
	# A compass rose made of stone wedges, deliberately neither bright nor round
	# like a hostile combat tell. Its blue and warm tips mark different streets.
	var c := Vector3(0, .024, 0)
	for i in 8:
		var a := TAU*float(i)/8.0 + .23
		var axis := Vector3(sin(a),0,cos(a))
		var wing := Vector3(axis.z,0,-axis.x)
		var reach := 4.65 if i%2 == 0 else 2.62
		var tail := c + axis * .56
		_tri(tail + wing*.52, tail, c + axis*reach, Vector3.UP, Color("918c91") if i%2==0 else Color("797b82"))
		_tri(tail, tail - wing*.52, c + axis*reach, Vector3.UP, Color("8a8290") if i%2==0 else Color("8a8b88"))
	for p in sites:
		_rect(p.x, p.z, 1.98, 1.98, .027, Color("696675"))
		_rect(p.x, p.z, 1.73, 1.73, .030, Color("a2968a"))

func _strip(start: Vector3, finish: Vector3, width: float, y: float, ink: Color) -> void:
	var dir := (finish-start).normalized()
	var crosswise := Vector3(dir.z,0,-dir.x) * width * .5
	var raise := Vector3.UP * y
	_quad(start-crosswise+raise,finish-crosswise+raise,finish+crosswise+raise,start+crosswise+raise,Vector3.UP,ink)

func _wayfinding() -> void:
	for pair: Array in cables:
		var a: Vector3 = pair[0]
		var b: Vector3 = pair[1]
		var along := (b-a).normalized()
		var side := Vector3(along.z,0,-along.x)
		# Quiet two-line brass conduits visually pair a lamp with its distant shutter.
		for sign_value: int in [-1,1]:
			_strip(a+side*.13*sign_value,b+side*.13*sign_value,.079,.040,INLAY)
		for n in 3:
			var mid := a.lerp(b, .29 + .20*n)
			_strip(mid - side*.27 - along*.21, mid + along*.14, .12,.043, Color("9ba99a"))
			_strip(mid + side*.27 - along*.21, mid + along*.14, .12,.043, Color("9ba99a"))

func _quays() -> void:
	# Every collision boundary has a visible masonry or rail threshold, including
	# the eight marker arches. All railings and scenery stay on the exterior.
	for i in 64:
		var a := (float(i)+.5)*TAU/64.0
		var dir := Vector3(sin(a),0,cos(a))
		var yaw := Basis(Vector3.UP,a)
		var foot := dir * 32.58
		_brick(foot+Vector3.UP*.23, yaw, Vector3(3.21,.46,.74), Color("656575"), Color("918986"))
		_brick(foot+Vector3.UP*.69, yaw, Vector3(3.20,.12,.17), Color("79766f"), Color("a99678"))
		_brick(foot+Vector3.UP*.93, yaw, Vector3(3.21,.115,.20), Color("79766f"), Color("ad9875"))
		for shift: float in [-.94,.94]:
			_brick(foot+yaw.x*shift+Vector3.UP*.65, yaw, Vector3(.105,.61,.12), Color("696775"), Color("897f79"))
	for lane in 8:
		var a := float(lane)*TAU/8.0
		var dir := Vector3(sin(a),0,cos(a))
		var yaw := Basis(Vector3.UP,a)
		var foot := dir * 32.67
		for side: int in [-1,1]:
			var base := foot + yaw.x * float(side) * 2.55
			_brick(base + Vector3.UP*.58,yaw,Vector3(.68,1.16,.68),Color("757080"),Color("a2978b"))
			_brick(base + Vector3.UP*2.83,yaw,Vector3(.31,4.35,.34),Color("676a6e"),Color("af9772"))
			var crossbeam := yaw * Basis(Vector3.BACK,float(side)*-.79)
			_brick(base - yaw.x*side*.41 + Vector3.UP*4.74,crossbeam,Vector3(.15,1.41,.22),Color("747576"),Color("b19a79"))
		_brick(foot + Vector3.UP*5.32,yaw,Vector3(5.71,.32,.50),Color("777080"),Color("aa987d"))
		_brick(foot + Vector3.UP*5.66,yaw,Vector3(1.94,.98,.30),Color("626875"),Color("95857e"))
