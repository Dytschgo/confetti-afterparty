extends SceneTree

const Fixture := preload("res://verify/focused/fixture.gd")
const Arc := preload("res://game/scale/seal_arc.gd")
const Paper := preload("res://game/buried/packed_pile_view.gd")
var t := Fixture.new("seal-aim")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_cases.call_deferred()

func _cases() -> void:
	for low in [false,true]:
		var arc := Arc.new()
		root.add_child(arc)
		arc.setup(low)
		var piece := arc.get_node("SealFiligree") as MeshInstance3D
		var material := piece.material_override as ShaderMaterial
		t.check(piece.mesh.get_surface_count()==1 and not piece.visible,"one idle surface")
		t.check(material.get_shader_parameter("reduced")==low,"preset wired to shader")
		_art(piece.mesh,low)
		_guard(material.shader.code)
		for tier in [1,3]:
			_fire(arc,piece,material,tier)
		arc.free()
	t.finish(self)

func _fire(arc: Arc, piece: MeshInstance3D, material: ShaderMaterial, tier: int) -> void:
	# Sweep the socket through the centre at impact, then turn away.
	var source := Vector3(-0.7,0.45,-3.0)
	arc.fire(source,Vector3(-0.35,0,-1),tier)
	t.check(arc.active() and piece.visible and material.get_shader_parameter("source_point")==source,"fresh launch for seal %d"%tier)
	var tracked := true
	for tick in range(1,59):
		var mouth := Vector3((tick-35)*0.01,0,-1)
		arc.advance(1.0/60.0,mouth)
		tracked = tracked and arc.endpoint==mouth and material.get_shader_parameter("intake_point")==mouth
		if tick in [24,35,40,48,57]:
			var age := float(material.get_shader_parameter("age"))
			t.check(material.get_shader_parameter("tier")==tier and arc.active() and piece.visible
				and is_equal_approx(age,tick/60.0) and (age>=float(material.get_shader_parameter("arrival")))==(tick>=35),
				"seal %d at frame %d uses the correct pre/post impact phase"%[tier,tick])
	t.check(tracked and not piece.visible and not arc.active(),"socket tracked to retirement without lingering ink")

# Compare actual vertex dyes, before shader animation and blending. Require
# contrasting edges against every Tour colour, including a white glint.
func _inks(samples: PackedColorArray, kind: String) -> void:
	var dark := 1.0
	var bright := 0.0
	for ink in samples:
		var value := ink.srgb_to_linear().get_luminance()
		dark = minf(dark,value)
		bright = maxf(bright,value)
	t.check(dark<0.04 and bright>0.48,kind+" has both outline and highlight")
	var worst := INF
	var dyes := PackedColorArray(Paper.COLORS)
	dyes.append(Color.WHITE)
	for dye in dyes:
		var value := dye.srgb_to_linear().get_luminance()
		worst = minf(worst,maxf((bright+0.05)/(value+0.05),(value+0.05)/(dark+0.05)))
	t.check(worst>=3.0,kind+" keeps at least one contrasting ink on each paper colour")
	print("SEAL ",kind," worst ink contrast ",worst)

func _art(mesh: Mesh, low: bool) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var bridge := 0
	var halo := 0
	var outer := 0
	for v in uv:
		match roundi(v.x):
			4: halo += 1
			5: outer += 1
			7: bridge += 1
	t.check(halo>0 and (outer>0)==(not low) and (bridge>0)==(not low),"one base ring and preset-specific brasswork")
	for j in 3:
		var facets := PackedColorArray()
		var crown := PackedColorArray()
		var rim := Vector2.ZERO
		var gem := Vector2.ZERO
		var dark_back := 0
		for i in uv.size():
			var group := roundi(uv[i].x)
			if group==6 and roundi(uv[i].y)==j-1:
				crown.append(colors[i])
			if not is_equal_approx(uv[i].y,j*0.5):
				continue
			var p := points[i]
			if group==3:
				facets.append(colors[i])
				# The gem rotates around Y, the darker backing does not.
				gem = gem.max(Vector2(Vector2(p.x,p.z).length(),absf(p.y)))
			elif group==8:
				facets.append(colors[i])
				rim = rim.max(Vector2(absf(p.x),absf(p.y)))
				if colors[i].srgb_to_linear().get_luminance()<0.04:
					dark_back += 1
		t.check(dark_back>=6 and gem.x>0 and gem.y>0 and rim.x>gem.x*1.1 and rim.y>gem.y*1.1,
			"stationary dark diamond extends beyond turning gem %d"%j)
		_inks(facets,"gem %d"%j)
		_inks(crown,"key tooth %d"%j)

func _guard(shader: String) -> void:
	# A Dummy renderer cannot evaluate fragments. Pin the actual shader
	# conditions rather than testing an unrelated CPU copy of the mask.
	var code := shader.replace(" ","").replace("\t","").replace("\n","").replace("\r","")
	t.check(code.contains("UV.y>0.75&&tier<2") and code.contains("UV.y>0.25&&UV.y<0.75&&tier<3")
		and code.contains("if(tier<3){ink.a=0.0;"),"first seal shows one stone, final seal admits all three and the crown")
	t.check(code.contains("abs(FRAGCOORD.xy-VIEWPORT_SIZE*0.5)") and code.contains("floatgap=smoothstep(15.0,19.0,max(delta.x,delta.y))")
		and code.contains("ALPHA=ink.a*gap;"),"30 px centre stays transparent throughout flight and impact with feathered perimeter")
