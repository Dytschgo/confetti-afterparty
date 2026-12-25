extends Node3D
## Roll-up furnace partitions. Each entire bay, including the stationary
## housing and the inset lamps, is one opaque surface. No physics bodies.
const Forge := preload("res://game/scale/forge.gd")
const Plan := preload("res://game/campaign/hall_plan.gd")
const LIFT_SECONDS := 1.05
const HEAD := 5.20
const IRON := Color("241f2e")
const PLUM := Color("493141")
const SHADE := Color("322734")
const COPPER := Color("ac5136")
const BRONZE := Color("753935")
const BRASS := Color("e69451")
const EDGE := Color("ffd696")
const AMBER := Color("ff8a30")
const GLASS := Color("ffe6a0")
const SHUTTER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float lift;
uniform float throat;
uniform bool reduced;
varying vec3 enamel;
void vertex() {
	// UV.x marks moving geometry. Feed the slats into the winding box
	// instead of scaling the artwork or passing through the truss lamps.
	float travel = smoothstep(0.0,1.0,lift);
	if (UV.x > 0.5) {
		VERTEX.y = min(throat+0.06,VERTEX.y+travel*(throat+0.06));
	}
	enamel = COLOR.rgb;
	if (UV.y > 0.5) {
		float hot = smoothstep(0.0,0.18,lift);
		vec3 ready = vec3(0.32,1.0,0.84);
		enamel = mix(enamel,ready,hot);
		if (!reduced) {
			// One unlocking sweep, starting at the centre of the lintel.
			float ray = abs(abs(VERTEX.x)-lift*21.0+1.2);
			enamel = mix(enamel,vec3(1.0),0.72*(1.0-smoothstep(0.1,1.2,ray)));
		}
	}
}
void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? enamel : pow(enamel,vec3(2.2));
}
"""

var _goal := 0
var _lift: Array[float] = [0.0,0.0]
var _materials: Array[ShaderMaterial] = []
var _mesh: SurfaceTool
var _moving := false

func setup(mask: int, low: bool) -> void:
	var shader := Shader.new()
	shader.code = SHUTTER
	_goal = mask & 3
	for index in 2:
		_lift[index] = 1.0 if _goal & (1<<index) else 0.0
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("lift",_lift[index])
		material.set_shader_parameter("throat",HEAD)
		material.set_shader_parameter("reduced",low)
		_materials.append(material)
		var gate := MeshInstance3D.new()
		gate.name = "EastPress" if index==0 else "WestPress"
		gate.position.z = Plan.SHUTTERS[index]
		gate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh = SurfaceTool.new()
		_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		_build(Forge.SITES[index].x,low)
		gate.mesh = _mesh.commit()
		gate.material_override = material
		add_child(gate)
	_mesh = null

func sync(mask: int) -> void:
	_goal |= mask & 3

func is_open(index: int) -> bool:
	return _lift[index]>=1.0

func advance(delta: float) -> void:
	for index in 2:
		if (_goal & (1<<index))==0 or is_open(index):
			continue
		var progress := _lift[index]+delta/LIFT_SECONDS
		_lift[index] = 1.0 if progress>=0.999999 else progress
		_materials[index].set_shader_parameter("lift",_lift[index])

func _build(seal_x: float, low: bool) -> void:
	_moving = false
	# Underside of the closest truss lamps is 5.78 m. Hard stop at 5.68.
	_block(Vector3(0,HEAD+0.24,0),Vector3(24.8,0.48,0.48),IRON)
	for side in [-1.0,1.0]:
		var post: float = side*12.12
		_block(Vector3(post,2.60,0),Vector3(0.48,5.20,0.39),SHADE)
		_block(Vector3(post,2.60,0),Vector3(0.28,5.20,0.43),COPPER)
		for height in [0.18,2.6,5.02]:
			_block(Vector3(post,height,0),Vector3(0.42,0.24,0.46),BRONZE)
		# The landing side sees the same finished cornice after opening.
		var z: float = side*0.245
		_line(Vector2(-12.28,5.61),Vector2(12.28,5.61),0.055,z,BRASS)
		_line(Vector2(-12.28,5.29),Vector2(12.28,5.29),0.036,z,COPPER)
		for k in range(-6,6):
			var x := k*2.0+1.0
			_line(Vector2(x-0.88,5.44),Vector2(x+0.88,5.44),0.16,z,BRONZE)
			_line(Vector2(x-0.76,5.44),Vector2(x+0.76,5.44),0.051,z+side*0.008,AMBER,true)
	_moving = true
	_block(Vector3(0,2.60,0),Vector3(24.0,5.20,0.105),IRON)
	_block(Vector3(0,0.093,0),Vector3(23.75,0.18,0.29),COPPER)
	_line(Vector2(-11.8,0.12),Vector2(11.8,0.12),0.045,0.149,EDGE)
	for k in range(-6,6):
		var x := k*2.0+1.0
		_block(Vector3(x,2.68,0.071),Vector3(1.93,4.90,0.045),PLUM if k%2 else SHADE)
		for sign_x in [-1.0,1.0]:
			var rim: float = x+sign_x*0.88
			_line(Vector2(rim,0.27),Vector2(rim,5.10),0.043,0.098,BRONZE)
			# Stepped copper sunburst fins flank each recessed centre.
			for j in 3:
				var foot: float = rim-sign_x*(0.09+j*0.105)
				var extent := 0.37+j*0.23
				_line(Vector2(foot,0.30),Vector2(foot,0.30+extent),0.075,0.099,COPPER)
				_line(Vector2(foot,5.09-extent),Vector2(foot,5.09),0.075,0.099,COPPER)
		if not low:
			for j in 7:
				var h := 1.23+j*0.35
				_line(Vector2(x-0.81,h),Vector2(x+0.81,h),0.025,0.098,IRON)
				_line(Vector2(x-0.81,h+0.024),Vector2(x+0.81,h+0.024),0.018,0.098,BRONZE)
	# A high line reads over the windrows. The lower line stays in view
	# as the player clears the apron and walks right up to the shutter.
	for y in [1.61,4.08]:
		_block(Vector3(0,y,0.115),Vector3(23.73,0.46,0.048),IRON)
		for dy in [-0.18,0.18]:
			_line(Vector2(-11.84,y+dy),Vector2(11.84,y+dy),0.038,0.143,BRASS)
		for j in range(-11,12):
			var x := float(j)
			if absf(x-seal_x)<1.12:
				continue
			var direction := signf(seal_x-x)
			for step in 2:
				var tip := Vector2(x+direction*(0.01+step*0.21),y)
				for dy in [-0.116,0.116]:
					_line(tip+Vector2(-direction*0.139,dy),tip,0.062,0.146,AMBER if step==0 else GLASS,true)
		var at := Vector2(seal_x,y)
		_diamond(at,0.79,0.152,BRONZE)
		_diamond(at,0.72,0.156,BRASS)
		_diamond(at,0.64,0.161,IRON)
		_diamond(at,0.46,0.166,GLASS,true)
		_diamond(at,0.34,0.171,COPPER)
		_diamond(at,0.18,0.176,AMBER,true)

func _diamond(at: Vector2, size: float, z: float, dye: Color, lit := false) -> void:
	_quad(Vector3(at.x-size,at.y,z),Vector3(at.x,at.y+size,z),
		Vector3(at.x+size,at.y,z),Vector3(at.x,at.y-size,z),dye,lit)

func _line(a: Vector2, b: Vector2, width: float, z: float, dye: Color, lit := false) -> void:
	var n := (b-a).normalized().orthogonal()*width*0.5
	_quad(Vector3(a.x-n.x,a.y-n.y,z),Vector3(a.x+n.x,a.y+n.y,z),
		Vector3(b.x+n.x,b.y+n.y,z),Vector3(b.x-n.x,b.y-n.y,z),dye,lit)

func _block(center: Vector3, size: Vector3, dye: Color) -> void:
	var x := Vector3.RIGHT*size.x*0.5
	var y := Vector3.UP*size.y*0.5
	var z := Vector3.BACK*size.z*0.5
	for side in [-1.0,1.0]:
		var a: Vector3 = center+side*x
		var b: Vector3 = center+side*y
		var c: Vector3 = center+side*z
		_quad(a-y-z,a+y-z,a+y+z,a-y+z,dye.darkened(0.20))
		_quad(b-x-z,b+x-z,b+x+z,b-x+z,dye.lightened(0.13) if side>0 else dye.darkened(0.32))
		_quad(c-x-y,c-x+y,c+x+y,c+x-y,dye)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,dye: Color,lit := false) -> void:
	_mesh.set_uv(Vector2(float(_moving),float(lit)))
	_mesh.set_color(dye)
	for point in [a,b,c,a,c,d]:
		_mesh.add_vertex(point)
