extends Node3D
## Transfer the seal's engraving to the intake. A single static surface
## carries the filaments, faceted diamonds and broken nozzle halo.
const ARRIVAL := 0.58
const DURATION := 0.96
const FX := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, skip_vertex_transform;
uniform vec3 source_point;
uniform vec3 intake_point;
uniform float age;
uniform float arrival;
uniform float duration;
uniform int tier;
uniform bool reduced;
varying vec4 ink;
varying float rim;

void vertex() {
	vec3 origin = (VIEW_MATRIX * vec4(source_point,1.0)).xyz;
	vec3 mouth = (VIEW_MATRIX * vec4(intake_point,1.0)).xyz;
	float rank = float(tier-1);
	float strength = reduced ? 0.64 : 1.0;
	ink = COLOR;
	rim = 0.0;
	if (UV.x > 3.5 && UV.x < 7.5) {
		// A hollow elliptical collar tracks the actual socket even when
		// the player turns during the handoff. No central light card.
		float u = clamp((age-arrival)/(duration-arrival),0.0,1.0);
		float angle = VERTEX.x+strength*UV.y*smoothstep(0.0,1.0,u);
		float flare = smoothstep(0.0,0.28,u)*(1.0-smoothstep(0.38,1.0,u));
		float size = (0.091+0.013*rank+0.042*flare)*max(0.0,-mouth.z);
		vec2 offset;
		if (UV.x > 5.5) {
			// Centre pin rises first. The outer teeth follow and seat
			// against the enamel bridge while the brass race rotates.
			offset = VERTEX.xy*size;
			if (tier<3) {
				ink.a = 0.0;
			} else if (!reduced) {
				float beat = u-abs(UV.y)*0.08;
				float seat = smoothstep(0.0,0.18,beat);
				float recoil = seat*(1.0-smoothstep(0.18,0.35,beat));
				float base = 0.82-0.05*abs(UV.y);
				offset.y = size*mix(base,VERTEX.y,0.36+0.64*seat+0.14*recoil);
				ink.a *= smoothstep(0.0,0.09,beat);
				// Only catch the cut glass. Preserve the dark enamel outline.
				if (COLOR.g>0.90) {
					ink.rgb = mix(ink.rgb,vec3(1.0),0.61*recoil);
				}
			}
		} else {
			offset = vec2(cos(angle),0.62*sin(angle))*size*VERTEX.y;
			rim = VERTEX.z;
			if (UV.x > 4.5 && tier<2) { ink.a = 0.0; }
			if (reduced && tier==2) { ink.rgb = vec3(1.0,0.82,0.42); }
		}
		VERTEX = mouth+vec3(offset,0.015);
		ink.a *= smoothstep(0.0,0.12,u)*(1.0-smoothstep(0.52,1.0,u));
	} else {
		// UV.y runs from the leading tip to the last trailing ornament.
		float t = clamp((age-0.21*UV.y)/arrival,0.0,1.0);
		float progress = t*(0.46+0.54*t);
		float bow = 4.0*progress*(1.0-progress);
		float length_scale = clamp(length(mouth-origin)*0.22,0.10,0.78);
		float hand = 2.0*smoothstep(-0.42,0.42,origin.x-mouth.x)-1.0;
		vec3 at = mix(origin,mouth,progress);
		at.xy += vec2(0.51*hand,0.88-0.56*progress)*bow*length_scale;
		float turn = (progress*9.8-1.15)*strength;
		// Do not draw a streak through the lens on a quick turn.
		float depth = clamp(-at.z,0.0,3.4);
		ink.a *= smoothstep(0.12,0.36,depth);
		float spread = depth*(0.028+0.005*rank)*bow;
		if (UV.x < 2.5) {
			// Opposing cyan and gold wires wrap a warm central strand.
			float wire = UV.x-1.0;
			at += wire*spread*vec3(0.47*cos(turn),sin(turn),cos(turn));
			// Cross section stored in YZ, oriented across each strand.
			at.xy += VERTEX.yz*depth*0.010*(0.60+0.40*bow);
			rim = (VERTEX.y+VERTEX.z)*0.88;
		} else {
			// One stone per earned seal, with the middle stone joining
			// last. Preserve the wire's complete travel at every tier.
			if ((UV.y>0.75 && tier<2) || (UV.y>0.25 && UV.y<0.75 && tier<3)) {
				ink.a = 0.0;
			}
			float spin = turn*1.6+UV.y*5.0;
			vec3 gem = VERTEX;
			if (UV.x<7.5) {
				gem.xz = mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)))*gem.xz;
			}
			at += gem*depth*(0.021+0.001*rank);
		}
		VERTEX = at;
		ink.a *= smoothstep(0.0,0.065,t)*(1.0-smoothstep(0.91,1.0,t));
	}
}
void fragment() {
	vec3 enamel = mix(ink.rgb,vec3(0.091,0.039,0.112),smoothstep(0.48,0.72,abs(rim)));
	ALBEDO = OUTPUT_IS_SRGB ? enamel : pow(enamel,vec3(2.2));
	// Keep the reticle unobstructed if a turn sweeps the trailing
	// ornaments across the centre during the handoff.
	vec2 delta = abs(FRAGCOORD.xy-VIEWPORT_SIZE*0.5);
	float gap = smoothstep(15.0,19.0,max(delta.x,delta.y));
	ALPHA = ink.a*gap;
}
"""

var endpoint := Vector3.ZERO
var _age := DURATION
var _piece := MeshInstance3D.new()
var _material := ShaderMaterial.new()

func setup(low: bool) -> void:
	var shader := Shader.new()
	shader.code = FX
	# Like the void iris, the symbols overlay the first-person model.
	# Its 0.23 scale otherwise occludes the virtual flight endpoint.
	_material.render_priority = 2
	_material.shader = shader
	_material.set_shader_parameter("reduced",low)
	_material.set_shader_parameter("arrival",ARRIVAL)
	_material.set_shader_parameter("duration",DURATION)
	_piece.name = "SealFiligree"
	_piece.mesh = _build(low)
	_piece.material_override = _material
	_piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_piece.hide()
	add_child(_piece)

func fire(source: Vector3, nozzle: Vector3, tier: int) -> void:
	_age = 0.0
	_material.set_shader_parameter("source_point",source)
	_material.set_shader_parameter("tier",clampi(tier,1,3))
	_piece.show()
	advance(0.0,nozzle)

func active() -> bool:
	return _age<DURATION

func advance(delta: float, nozzle: Vector3) -> void:
	if not active():
		return
	_age = minf(DURATION,_age+delta)
	endpoint = nozzle
	_material.set_shader_parameter("age",_age)
	_material.set_shader_parameter("intake_point",endpoint)
	if not active():
		_piece.hide()

func _build(low: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two intersecting strips keep each strand visible through tight
	# turns. A single gold wire remains in Low.
	var steps := 14 if low else 30
	var colors := [Color("53ffe2"),Color("ffe297"),Color("fff5c8")]
	for wire in range(1 if low else 0,2 if low else 3):
		st.set_color(colors[wire])
		for normal in [Vector3.UP,Vector3.BACK]:
			for j in steps:
				for k in [0,1,2,0,2,3]:
					var along := float(j+int(k==1 or k==2))/steps
					st.set_uv(Vector2(wire,along))
					st.add_vertex(normal*(1.0 if k>=2 else -1.0))
	# Back each spinning gem with a stationary, wider diamond. Even an
	# edge-on facet stays countable over the brightest bank of paper.
	var gems := 3
	var bezel := [Vector3.UP*1.99,Vector3.RIGHT*1.36,Vector3.DOWN*1.99,Vector3.LEFT*1.36]
	for j in gems:
		st.set_uv(Vector2(8.0,float(j)/(gems-1)))
		st.set_color(Color("1a0c23"))
		for k in [0,1,2,0,2,3]:
			st.add_vertex(bezel[k])
		st.set_uv(Vector2(3.0,float(j)/(gems-1)))
		for side in 4:
			var a := Vector3.RIGHT.rotated(Vector3.UP,side*PI*0.5)
			var b := Vector3.RIGHT.rotated(Vector3.UP,(side+1)*PI*0.5)
			for sign_y in [-1.0,1.0]:
				var facet: bool = (side%2==0)==(sign_y>0)
				if j==1:
					st.set_color(Color("49fce1") if facet else Color("098d98"))
				else:
					st.set_color(Color("ffde82") if facet else Color("c66a30"))
				st.add_vertex(a)
				st.add_vertex(b)
				st.set_color(Color("fffae4"))
				st.add_vertex(Vector3.UP*sign_y*1.6)
	for ring in (1 if low else 2):
		st.set_color(Color("61ffe8") if ring==0 else Color("ffdc84"))
		st.set_uv(Vector2(4.0+ring,0.77 if ring==0 else -0.52))
		var segments := 4 if low else 8
		for sector in segments:
			for j in 6:
				for k in [0,1,2,0,2,3]:
					var part := float(j+int(k==1 or k==2))/6.0
					var angle := TAU*(sector+part*0.82)/segments
					var edge := 1.0 if k>=2 else -1.0
					st.add_vertex(Vector3(angle,1.0+ring*0.34+edge*0.108,edge))
	_crown(st,low)
	var mesh := st.commit()
	# The shader moves the template along a path anywhere inside the hall.
	mesh.custom_aabb = AABB(Vector3(-14,-2,-12),Vector3(28,10,24))
	return mesh

func _crown(st: SurfaceTool, low: bool) -> void:
	# Planar inlays, from the dark bezel out to the light-catching cut.
	# The side teeth splay along the curve of the elliptical race.
	if not low:
		# Gilded bridges keep the tips anchored over the gaps between
		# rotating arcs. Their inlaid edge echoes the key's cut teeth.
		st.set_uv(Vector2(7,0))
		for hand in [-1.0,1.0]:
			for layer in 2:
				var depth := 0.090 if layer==0 else 0.038
				st.set_color(Color("1a0c23") if layer==0 else Color("ffcc63"))
				for k in [0,1,2,0,2,3]:
					var outer: bool = k==1 or k==2
					var x: float = hand*(0.466 if outer else 0.0)
					var y := (0.87 if outer else 1.055)+(depth if k>=2 else -depth)
					st.add_vertex(Vector3(x,y,0.0))
	for i in range(-1,2):
		st.set_uv(Vector2(6,i))
		var base := Vector2(0.42*i,(0.60 if low else 0.82)-0.05*absf(i))
		var angle := -0.29*i
		var length := 0.55 if i==0 else 0.38
		var right := Vector2.RIGHT.rotated(angle)
		var up := Vector2(0,1).rotated(angle)
		var top := base+up*length
		for layer in 2:
			var half_width := 0.092 if layer==0 else 0.051
			var offset := right*half_width
			st.set_color(Color("1a0c23") if layer==0 else Color("ffd475"))
			for p in [base-offset,base+offset,top+offset,base-offset,top+offset,top-offset]:
				st.add_vertex(Vector3(p.x,p.y,0.0))
		var cuts := 2 if low else 3
		var widths := [0.202,0.149,0.082]
		var corners := [up*1.26,right,-up*1.26,-right]
		for layer in cuts:
			var cut: float = widths[layer]
			st.set_color([Color("1a0c23"),Color("ffcc63"),Color("32ffe1")][layer])
			for k in [0,1,2,0,2,3]:
				var p: Vector2 = top+corners[k]*cut
				st.add_vertex(Vector3(p.x,p.y,0.0))
