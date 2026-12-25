extends RefCounted
## Enamel, gilt and luminous glass share opaque vertex-coloured batches.
## The alpha byte is a finish index here, never surface transparency.
const INK := Color("103342")
const DEEP := Color("0b414a")
const JADE := Color("126064")
const MALACHITE := Color("298483")
const BRONZE := Color("ae672e80")
const GOLD := Color("edaf5480")
const EDGE := Color("ffda8880")
const IVORY := Color("ffeac7")
const STONE := Color("d5c7ae")
const LAMP := Color("fff2bc11")
const HONEY := Color("ffc16811")
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
# In this frame a turned object's positive Y cap faces +Z.
const FACE := Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
const FINISH := """
shader_type spatial;
render_mode cull_disabled;
#include "res://game/scale/maps/winter/thaw.gdshaderinc"
// Flowers fold into buds until their corner of the garden is warm. The small
// ones in the paving are not there at all before that.
uniform float bud = 0.0;
uniform float sprout = 0.0;
varying vec3 room_point;
void vertex() {
	if (frozen && bud + sprout > 0.0) {
		vec3 root = (MODEL_MATRIX * vec4(0.0,0.0,0.0,1.0)).xyz;
		float own = fract(sin(dot(root.xz, vec2(41.3, 289.1))) * 4375.85);
		float open = smoothstep(0.60 + 0.22 * own, 0.78 + 0.22 * own, thaw_at(root.xz));
		open += 0.22 * sin(open * 3.14159);
		vec2 fold = VERTEX.xy * mix(1.0, mix(0.30, 1.0, open), bud);
		VERTEX.z += bud * (1.0 - open) * length(VERTEX.xy) * 0.62;
		VERTEX.xy = fold;
		VERTEX *= mix(1.0, open, sprout);
	}
	room_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// A blended colour can overshoot below zero at an antialiased edge.
	vec3 dye = clamp(COLOR.rgb, 0.0, 1.0);
	vec3 tint = OUTPUT_IS_SRGB ? dye : pow(dye, vec3(2.2));
	float lit = 1.0 - step(0.24, COLOR.a);
	float metal = (1.0 - lit) * (1.0 - step(0.76, COLOR.a));
	ALBEDO = tint * (1.0 - 0.84 * lit);
	EMISSION = tint * (0.065 + 0.115 * metal + 0.92 * lit);
	METALLIC = 0.035 + 0.53 * metal;
	ROUGHNESS = 0.56 - 0.285 * metal - 0.18 * lit;
	if (frozen) {
		vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		if (dot(room_point.xz, room_point.xz) > 27.5 * 27.5) {
			// Outside: the snow line climbs the slopes and grass follows it.
			float pale = step(0.52, dye.r) * step(0.52, dye.b);
			float line = mix(-7.0, 11.0, season) + 3.0 * frost_grain(room_point.xz * 0.23);
			float grass = pale * smoothstep(line + 1.6, line - 1.6, room_point.y);
			vec3 field = mix(vec3(0.115, 0.27, 0.075), vec3(0.32, 0.44, 0.12), frost_grain(room_point.xz * 0.61));
			ALBEDO = mix(ALBEDO, field * (0.55 + 0.6 * dye.g), grass);
			EMISSION = mix(EMISSION, field * 0.05, grass);
		} else {
			float cold = 1.0 - thaw_at(room_point.xz);
			// Only what faces up gathers grains. A post gets an even rime.
			float grain = mix(0.5, frost_grain(room_point.xz * 7.0), smoothstep(0.25, 0.75, up.y));
			float cap = smoothstep(0.24, 0.66, up.y + (grain - 0.5) * 0.42);
			float left = smoothstep(0.08, 0.42, cold * 1.25 - grain * 0.45) * (1.0 - lit);
			vec3 snow = mix(vec3(0.62, 0.74, 0.92), vec3(0.90, 0.94, 1.0), cap);
			float cover = left * mix(0.17, 0.95, cap);
			ALBEDO = mix(ALBEDO, snow, cover);
			EMISSION = mix(EMISSION, snow * 0.10, cover);
			METALLIC *= 1.0 - cover;
			ROUGHNESS = mix(ROUGHNESS, 0.82, cover);
		}
	}
}
"""
const WATER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://game/scale/maps/winter/thaw.gdshaderinc"
uniform float seconds = 0.0;
uniform bool still = false;
varying vec3 room_point;
void vertex() {
	room_point = VERTEX;
}
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(a), hash(a + vec2(1.0, 0.0)), f.x),
		mix(hash(a + vec2(0.0, 1.0)), hash(a + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += noise(p) * amp;
		p = rot * p * 2.07 + vec2(11.3, 7.9);
		amp *= 0.5;
	}
	return v;
}
void fragment() {
	float t = still ? 0.0 : seconds;
	vec3 tint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float falls = 1.0 - step(0.7, COLOR.a);
	vec2 q = vec2(room_point.x + room_point.z * falls * 0.68, mix(room_point.z, room_point.y, falls));
	vec2 warp = vec2(
		fbm(q * 0.14 + vec2(t * 0.05, -t * 0.04)),
		fbm(q * 0.17 + vec2(-t * 0.04, t * 0.06) + vec2(5.2, 1.7))
	);
	float swell = fbm(q * vec2(0.32, 0.58) + warp * 1.4 + vec2(t * 0.12, t * 0.08));
	float choppy = fbm(q * vec2(0.95, 1.65) - warp * 0.9 + vec2(-t * 0.18, t * 0.24));
	float fine = noise(q * vec2(2.6, 4.2) + warp * 2.2 + vec2(t * 0.28, -t * 0.35));
	float shimmer = swell * 0.45 + choppy * 0.35 + fine * 0.20;
	float detail_fade = 1.0 - smoothstep(0.08, 0.45, length(fwidth(q)));
	float glint = smoothstep(0.62, 0.86, shimmer) * detail_fade;
	float fall_streak = noise(vec2(q.x * 5.5, q.y * 2.4 + t * 3.2)) * 0.6
		+ noise(vec2(q.x * 13.0, q.y * 5.0 + t * 5.2)) * 0.4;
	float foam = mix(glint * 0.55, smoothstep(0.55, 0.85, fall_streak), falls);
	float fresnel = pow(max(0.0, 1.0 - abs(dot(NORMAL, VIEW))), 3.0);
	float wave = (shimmer - 0.5) * detail_fade;
	ALBEDO = tint * (0.76 + 0.22 * wave);
	EMISSION = tint * (0.18 + 0.14 * swell + 0.22 * falls)
		+ vec3(0.72, 0.84, 1.0) * (0.24 * foam + 0.34 * fresnel);
	ROUGHNESS = mix(0.14, 0.28, clamp(0.5 - wave, 0.0, 1.0));
	METALLIC = 0.24;
	if (frozen) {
		// Ice: milky, still, with pale cracks. The lake goes with the valley.
		float cold = dot(q, q) > 27.5 * 27.5 || room_point.y < -1.0 ? 1.0 - season : 1.0 - smoothstep(0.55, 1.0, thaw_at(room_point.xz));
		float crack = 1.0 - smoothstep(0.0, 0.055, abs(fbm(q * 0.42 + 3.7) - 0.47));
		vec3 ice = mix(vec3(0.42, 0.62, 0.80), vec3(0.78, 0.89, 0.97), fbm(q * 0.31)) + vec3(0.18) * crack * detail_fade;
		ALBEDO = mix(ALBEDO, ice * 0.80, cold);
		EMISSION = mix(EMISSION, ice * 0.10 + vec3(0.30, 0.42, 0.55) * 0.35 * fresnel, cold);
		ROUGHNESS = mix(ROUGHNESS, 0.36, cold);
		METALLIC *= 1.0 - cold;
	}
}
"""

var low: bool
var finish: ShaderMaterial
var _tool := SurfaceTool.new()
## Edges that carry icicles in winter, two points each.
var eaves := PackedVector3Array()

func _init(simple: bool, material: ShaderMaterial = null) -> void:
	low = simple
	finish = material if material else paint(FINISH)
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

static func paint(code: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = code
	return material

static func water_finish(still: bool) -> ShaderMaterial:
	var material := paint(WATER)
	material.set_shader_parameter("still",still)
	return material

static func v(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x,y,p.y)

static func radial(angle: float) -> Vector3:
	return Vector3(cos(angle),0,sin(angle))

# A local Y axis along the stem. Keep a stable frame near the pole.
static func along(direction: Vector3) -> Basis:
	var y := direction.normalized()
	var x := y.cross(Z if absf(y.z)<0.95 else X).normalized()
	return Basis(x,y,x.cross(y))

func take_mesh() -> ArrayMesh:
	var mesh := _tool.commit()
	_tool.clear()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return mesh

func attach(parent: Node3D, title: String, material: Material = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = take_mesh()
	part.material_override = material if material else finish
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

static func kit_meshes(asset: PackedScene, prefix: String, count: int) -> Array[Mesh]:
	var model := asset.instantiate()
	var meshes: Array[Mesh] = []
	for i in count:
		var part := model.find_child(prefix + str(i),true,false) as MeshInstance3D
		meshes.append(part.mesh)
	model.free()
	return meshes

static func mount(parent: Node3D, asset: PackedScene, title: String, pose: Transform3D) -> void:
	var model := asset.instantiate() as Node3D
	model.name = title
	model.transform = pose
	parent.add_child(model)
	for child in model.find_children("*","MeshInstance3D",true,false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Write the normal from the right-handed input, then emit clockwise for Godot.
func tri(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	_tool.set_normal((b-a).cross(c-a).normalized())
	_tool.set_color(tint)
	_tool.add_vertex(a)
	_tool.add_vertex(c)
	_tool.add_vertex(b)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_tool.set_normal((c-a).cross(d-b).normalized())
	_tool.set_color(tint)
	_tool.add_vertex(a)
	_tool.add_vertex(c)
	_tool.add_vertex(b)
	_tool.add_vertex(a)
	_tool.add_vertex(d)
	_tool.add_vertex(c)

func panel(at: Vector3, x: Vector3, y: Vector3, tint: Color) -> void:
	quad(at-x-y,at+x-y,at+x+y,at-x+y,tint)

func box(at: Vector3, size: Vector3, tint: Color, axes := Basis.IDENTITY) -> void:
	var x := axes.x*size.x*0.5
	var y := axes.y*size.y*0.5
	var z := axes.z*size.z*0.5
	panel(at+x,y,z,tint)
	panel(at-x,z,y,tint)
	panel(at+y,z,x,tint)
	panel(at-y,x,z,tint)
	panel(at+z,x,y,tint)
	panel(at-z,y,x,tint)

func beam(a: Vector3, b: Vector3, width: float, tint: Color, height := 0.0) -> void:
	var axis := a.direction_to(b)
	var frame := Basis.looking_at(axis,X if absf(axis.y)>0.995 else UP)
	box((a+b)*0.5,Vector3(width,height if height>0.0 else width,a.distance_to(b)+0.004),tint,frame)

# Revolve a profile of (radius, elevation) pairs. The steps between the
# profile points can have different finishes without requiring new surfaces.
func turn(at: Vector3, profile: Array, dyes: Array, count: int, axes := Basis.IDENTITY) -> void:
	var a := axes.x
	for i in count:
		var theta := TAU*(i+1)/count
		var b := axes.x*cos(theta)+axes.z*sin(theta)
		for j in dyes.size():
			var lo: Vector2 = profile[j]
			var hi: Vector2 = profile[j+1]
			var p := at+axes.y*lo.y
			var q := at+axes.y*hi.y
			if lo.x==0.0:
				tri(p,q+a*hi.x,q+b*hi.x,dyes[j])
			elif hi.x==0.0:
				tri(p+a*lo.x,q,p+b*lo.x,dyes[j])
			else:
				quad(p+a*lo.x,q+a*hi.x,q+b*hi.x,p+b*lo.x,dyes[j])
		a = b

func cylinder(at: Vector3, radius: float, height: float, tint: Color, count := 10, axes := Basis.IDENTITY) -> void:
	var h := height*0.5
	turn(at,[Vector2(0,-h),Vector2(radius,-h),Vector2(radius,h),Vector2(0,h)],[tint,tint,tint],count,axes)

func stem(a: Vector3, b: Vector3, r: float, tip: float, tint: Color, count := 6) -> void:
	turn(a,[Vector2(r,0),Vector2(tip,a.distance_to(b))],[tint],count,along(b-a))

func orb(at: Vector3, size: Vector3, tint: Color, axes := Basis.IDENTITY, n := 8) -> void:
	var frame := Basis(axes.x*size.x,axes.y*size.y,axes.z*size.z)
	turn(at,[Vector2(0,-1),Vector2(0.76,-0.68),Vector2(1,0),Vector2(0.76,0.68),Vector2(0,1)],
		[tint,tint,tint,tint],n,frame)

func band(at: Vector3, radius: float, width: float, tint: Color, n := 48, axes := Basis.IDENTITY) -> void:
	turn(at,[Vector2(radius+0.5*width,0),Vector2(radius-0.5*width,0)],[tint],n,axes)

func compass(at: Vector3, radius: float) -> void:
	var steps := 40 if low else 72
	band(at,radius,0.035,GOLD,steps)
	band(at,radius*0.92,0.014,BRONZE,steps)
	for i in 8:
		var d := radial(i*PI/4.0)
		var foot := at+d*radius*0.19
		var tip := at+d*radius*(0.98 if i%2==0 else 0.65)
		var wing := d.cross(UP)*radius*0.076
		tri(at,foot+wing,tip,JADE)
		tri(at,tip,foot-wing,EDGE if i%2==0 else GOLD)
		var bead := at+d*radius+UP*0.001
		band(bead,radius*0.042,radius*0.023,GOLD,10)
