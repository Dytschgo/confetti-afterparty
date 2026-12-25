extends RefCounted
## Outer scenery is real parallax geometry. The sky, lagoon and movable
## assemblies share the host clock. No random state or process callbacks.
const C = preload("res://game/scale/maps/foundry/cast.gd")
const SKY = preload("res://game/scale/maps/foundry/sunset.gdshader")
const WATER = preload("res://game/scale/maps/foundry/lagoon.gdshader")
const GONDOLA = preload("res://assets/props/rebuild/foundry_gondola.glb")
const PALAZZI = preload("res://assets/props/rebuild/foundry_palazzo_kit.glb")
const CAMPANILE = preload("res://assets/props/rebuild/foundry_campanile.glb")
const VOLCANO = preload("res://assets/props/rebuild/foundry_volcano.glb")
const VIADUCT = preload("res://assets/props/rebuild/foundry_viaduct.glb")
const CLIFFS = preload("res://assets/props/rebuild/foundry_lava_cliffs.glb")
const BRIDGE = preload("res://assets/props/rebuild/foundry_footbridge.glb")
const LAVA = preload("res://game/scale/maps/foundry/lava_flow.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const SEA := -1.78
const CRATER := Vector3(38.2,19.6,-44.7)
const TOWER_A := Vector3(15.96,8.92,-26.30)
const TOWER_B := Vector3(37.04,13.18,23.69)
const ASH := Color("433555")
const VIOLET := Color("68507a")
const VINO := Color("963846")
const OCHRE := Color("db6043")
const SAND := Color("eda267")
const BLUE := Color("37628a")
const MARBLE := Color("ffe1b8")
const STUCCO := [SAND,Color("dc9375"),MARBLE,Color("e3775a"),Color("e9b57e")]
var _sky := ShaderMaterial.new()
var _water := ShaderMaterial.new()
var _boats: Array[MeshInstance3D] = []
var _cabins: Array[MeshInstance3D] = []
var _palazzo_kit: Dictionary
var _campanile_mesh: Mesh
var _tinted := {}
var _flows: Array[ShaderMaterial] = []
# Heat of each molten finish authored in hero_collection07_fixes.py.
const HEAT := {"Molten lava":1.0,"White hot lava core":1.45,"Ember seam":.7}
# Funicular town plateau, x0, x1, z0, z1; the sculpted shore keeps it flat.
const TOWN := Rect2(35.4,16.8,10.0,13.0)
const BERTHS := [Vector3(-28.47,SEA,12.37),Vector3(-30.76,SEA,7.34),
	Vector3(-22.08,SEA,2.374),Vector3(-17.49,SEA,19.858)]

func build(parent: Node3D, m: C) -> void:
	_sky.shader = SKY
	_water.shader = WATER
	_sky.set_shader_parameter(&"detailed",not m.low)
	_water.set_shader_parameter(&"detailed",not m.low)
	var shell := SphereMesh.new()
	shell.radius = 111.0
	shell.height = 222.0
	shell.radial_segments = 48
	shell.rings = 24
	var sky := MeshInstance3D.new()
	sky.name = "LastLight"
	sky.mesh = shell
	sky.material_override = _sky
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sky)
	m.panel(Y*SEA,Z*91,X*91,C.GLASS)
	m.install(parent,"CanalAndCaldera",_water)
	_ridges(m)
	_cone(m)
	m.distant(parent,"Caldera")
	_place(parent,"CraggyVolcano",C.meshes(VOLCANO)["CraggyVolcano"],Transform3D(Basis.IDENTITY,CRATER))
	_palazzo_kit = C.meshes(PALAZZI)
	_campanile_mesh = C.meshes(CAMPANILE)["Campanile"]
	_lava_shore(parent,m)
	_place(parent,"StoneViaduct",C.meshes(VIADUCT)["StoneViaduct"],
		Transform3D(Basis.IDENTITY,Vector3(-1.52,0,-27.36)))
	_tramway(m)
	m.distant(parent,"CableHarbour")
	_lagoon(parent,m)
	m.distant(parent,"LagoonPalazzi")
	m.cast(C.meshes(BRIDGE)["CanalFootbridge"],Transform3D(Basis(Y,PI*.5),Vector3(-36.78,0,11.43)))
	m.install(parent,"CanalFootbridge")
	var hull: Mesh = C.meshes(GONDOLA)["Gondola"]
	for j in BERTHS.size():
		var boat := _place(parent,"Gondola%d" % j,hull,Transform3D(Basis.IDENTITY,BERTHS[j]))
		_tint(boat,"Hull accent",[C.GREEN,C.BLUE,C.RED,C.TEAL][j])
		boat.rotation.y = [.109,-.294,1.443,1.675][j]
		_boats.append(boat)
	for j in 3:
		_carriage(m,j)
		_cabins.append(m.distant(parent,"CableCar%d" % j))

func _place(parent: Node3D, title: String, mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.transform = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

# Recolour one named casting surface. Equal colours share one material, so
# the renderer can still batch every building of the same stucco.
func _tint(part: MeshInstance3D, surface: String, dye: Color) -> void:
	for i in part.mesh.get_surface_count():
		var source := part.mesh.surface_get_material(i) as StandardMaterial3D
		if source == null or source.resource_name != surface:
			continue
		var key := surface+dye.to_html(false)
		if not _tinted.has(key):
			var paint := source.duplicate() as StandardMaterial3D
			paint.albedo_color = Color(dye,1.0)
			paint.emission = Color(dye,1.0)
			paint.emission_energy_multiplier = .16
			_tinted[key] = paint
		part.set_surface_override_material(i,_tinted[key])

func _palazzo(parent: Node3D, at: Transform3D, floors: int, wall: Color) -> void:
	var title: String = ["PalazzoTerrace","PalazzoLoggia","PalazzoBalconies"][clampi(floors-2,0,2)]
	var part := _place(parent,"Palazzo",_palazzo_kit[title],at)
	_tint(part,"Stucco",wall)
	_tint(part,"Stucco shadow",wall.darkened(.36))

func advance(seconds: float) -> void:
	_sky.set_shader_parameter(&"seconds",seconds)
	_water.set_shader_parameter(&"seconds",seconds)
	for flow in _flows:
		flow.set_shader_parameter(&"seconds",seconds)
	for i in _boats.size():
		var phase := seconds*.76+2.61*i
		_boats[i].position = BERTHS[i]+Y*(.04*sin(phase))
		_boats[i].rotation.z = .034*cos(phase)
	for i in _cabins.size():
		# Each cabin stays on its own section of the span. No end-of-line
		# pop, and no angular jump when direction reverses at either stop.
		var u := .174+.317*i+.129*sin(seconds*.134+i*.27)
		_cabins[i].position = _cable(u)
		_cabins[i].rotation.y = .3973

const HAZE := Color("b98cae")
func _ridges(m: C) -> void:
	var count := 64 if m.low else 104
	for k in 3:
		var ring := 86.0-k*11.0
		var start := Vector3.ZERO
		var prev := Vector3.ZERO
		for i in count+1:
			var a := TAU*i/count
			var radial := Vector3(cos(a),0,sin(a))
			var height := 11.5-k*3.01+4.34*sin(a*7+k)+2.08*cos(a*19-k)+1.97*cos(63.0*a)
			var tip := radial*(ring+3.308*cos(16*a+k))+Y*maxf(height,1.14)
			if i==0:
				start = tip
			else:
				if i==count:
					tip = start
				var dye := Color("a45d91").lerp(Color("393456"),k*.41)
				var west := Color("a890b5").lerp(Color("586690"),k*.36)
				dye = dye.lerp(west,smoothstep(.12,.81,-radial.x))
				# Foothills in three steps, hazier toward the water. One pair of
				# triangles from crest to sea looked bare beside the kilns.
				var above := [prev,tip]
				for row in 3:
					var down: float = [.66,.33,0.0][row]
					var below := []
					for side in 2:
						var crest: Vector3 = [prev,tip][side]
						var b: float = TAU*(i-1+side if i-1+side<count else 0)/count
						var rough := 1.0-(.022*(row+1)+.018*sin(b*31.0+row*2.1+k)+.012*sin(b*83.0+row*4.7)) if row<2 else .93
						var level := lerpf(SEA-1,crest.y,down*(1.0+.22*sin(b*43.0+row*3.3+k)))
						below.append(Vector3(crest.x*rough,level,crest.z*rough))
					var shade: Color = dye.lerp(HAZE,.14+.17*row)
					m.tri(above[0],above[1],below[0],shade)
					m.tri(below[0],above[1],below[1],shade.darkened(.035+.02*((i+row)%2)))
					above = below
			prev = tip

func _cone(m: C) -> void:
	# A billowing column of many small puffs, warm at the lip and mauve aloft.
	for j in 34:
		var rise := j/33.0
		var spine := CRATER+Y*(.45+rise*10.4)+X*(rise*rise*6.4)+Z*(1.1*sin(j*.41))
		var dye := Color("ff8a4a").lerp(Color("a86284"),smoothstep(.0,.34,rise)).lerp(
			Color("8d78a8"),smoothstep(.45,1.0,rise))
		var swell := .62+1.95*rise
		for k in (2 if m.low else 5):
			var a := j*2.39+k*TAU/5.0
			var out := Vector3(cos(a),.42*sin(a*1.7),sin(a))*swell*(.5 if k else .1)
			m.ball(spine+out,Vector3.ONE*swell*(.62+.16*sin(j*3.1+k*2.2)),
				dye.lightened(.05*maxf(0.0,out.y)),11,7)
	m.glow(CRATER+Y*1.72+Z*2.2,Vector3(6.39,0,5.26),Y*9.71,C.HOT,.47)
	m.glow(CRATER+Z*2.63,Vector3(3.91,0,3.19),Y*3.54,C.AMBER,.53)

func _lava_shore(parent: Node3D, m: C) -> void:
	# Sculpted basalt cliffs drop in stepped strata into the eastern channel.
	# The saddle stays low under the caldera and the funicular town sits on
	# a level plateau at the south end of the cable, above the gantry's top
	# crossbar. Every hilltop palazzo below has its own flat seat in the GLB.
	var shore := C.meshes(CLIFFS)
	_place(parent,"BasaltCliffs",shore["BasaltCliffs"],Transform3D.IDENTITY)
	var falls := _place(parent,"LavaCascades",shore["LavaCascades"],Transform3D.IDENTITY)
	for i in falls.mesh.get_surface_count():
		var source := falls.mesh.surface_get_material(i)
		var flow := ShaderMaterial.new()
		flow.shader = LAVA
		flow.set_shader_parameter(&"heat",HEAT.get(source.resource_name if source else "",1.0))
		flow.set_shader_parameter(&"detailed",not m.low)
		falls.set_surface_override_material(i,flow)
		_flows.append(flow)
	for i in range(0,33,3):
		var z := -28.0+1.689*i
		var at := Vector3(35.14+2.54*sin(i*.426),0,z)
		var peak := 3.21+smoothstep(7.0,22.0,z)*7.4+2.29*sin(i*1.75)+1.184*cos(3.24*i)
		# The two seats inside the town plateau would overlap its palazzi.
		if z>6 and z<TOWN.position.y:
			var top := at+Y*(peak+1.862)+X*3.42
			_palazzo(parent,Transform3D(Basis(Y,-PI*.5)*Basis.from_scale(Vector3(.72,.9,.88)),top),
				2,STUCCO[i%5].darkened(.18))
	# Each braided fall lights the spray over its pool at the waterline.
	for fall: Vector3 in [Vector3(30.6,5.65,-10.0),Vector3(34.2,3.3,5.0)]:
		m.glow(Vector3(fall.x,(SEA+fall.y)*.5,fall.z),Z*2.6,Y*(fall.y-SEA)*.62,C.HOT,.44)
	m.frame = Transform3D(Basis(Y,-PI*.5),Vector3(40.4,11.18,23.3))
	for side: int in [-1,1]:
		_palazzo(parent,m.frame*Transform3D(Basis.from_scale(Vector3(1.07,1.0,1.85)),X*side*2.93),
			2,Color("d0756a"))
	m.rod(Y*4.52,Y*7.3,2.211,Color("ac5775"),12)
	m.ball(Y*7.24,Vector3(2.26,1.883,2.26),BLUE,16,8)
	m.rod(Y*9.06,Y*10.6,.169,C.AMBER,7,.021)
	m.frame = Transform3D.IDENTITY

func _cable(t: float) -> Vector3:
	return TOWER_A.lerp(TOWER_B,t)-Y*(13.43*t*(1.0-t))

func _tramway(m: C) -> void:
	for tower: Vector3 in [TOWER_A,TOWER_B]:
		for side: int in [-1,1]:
			var p := Vector3(tower.x+side*1.15,SEA-.573,tower.z)
			m.rod(p,tower+X*.572*side,.199,ASH,8,.115)
		m.box(tower,Vector3(3.249,.292,.45),VINO)
		m.box(tower+Y*.173,Vector3(3.378,.082,.46),SAND)
		m.ball(tower+Y*.492,Vector3.ONE*.174,C.AMBER,8,5)
	for j in 24:
		var a := _cable(j/24.0)
		var b := _cable((j+1)/24.0)
		m.rod(a,b,.049,C.INK,6,-1,false)
		m.rod(a+Y*.181,b+Y*.181,.027,ASH,5,-1,false)
		if j%3==0:
			m.rod(a,a+Y*.181,.026,VINO,5)

func _carriage(m: C, index: int) -> void:
	var paint: Color = [VINO,BLUE,OCHRE][index]
	m.box(Vector3(0,-1.314,0),Vector3(1.108,.945,1.58),paint)
	m.box(Vector3(0,-1.187,0),Vector3(1.14,.447,1.602),C.AMBER)
	for x: float in [-.571,.571]:
		for z: float in [-.81,-.28,.28,.81]:
			m.box(Vector3(x,-1.193,z),Vector3(.074,.479,.056),ASH)
		m.rod(Vector3(x,-.805,0),Vector3(0,-.119,0),.041,C.INK,6)
	m.box(Vector3(0,-.877,0),Vector3(1.261,.143,1.781),ASH)
	m.box(Vector3(0,-1.743,0),Vector3(1.19,.123,1.672),SAND)
	m.disc(-Y*.095,.143,.261,ASH,10,X)

func _lagoon(parent: Node3D, m: C) -> void:
	# Warm stucco islands, open quays and a campanile across the water.
	for i in 12:
		var z := -21.825+5.67*i
		var x := -38.92+1.735*cos(i*3.114)
		if absf(z-11.43)<7.8:
			x -= 10.75
		var root := Vector3(x,-.64,z)
		m.frame = Transform3D(Basis(Y,PI*.5),root)
		m.box(Vector3(0,-1.256,.379),Vector3(5.827,2.53,8.861),Color("7f5b69"))
		m.box(Vector3(0,.047,.379),Vector3(5.829,.136,8.937),MARBLE)
		_palazzo(parent,m.frame,2+i%3,STUCCO[i%5])
		if i==4 or i==8:
			var tower := m.frame
			tower.origin -= X*3.177
			_place(parent,"Campanile",_campanile_mesh,
				tower*Transform3D(Basis.from_scale(Vector3(1,(11.004+.463*i)/13.8,1)),Vector3.ZERO))
	for j in 6:
		m.frame = Transform3D(Basis(Y,PI),Vector3(-30.64+j*5.541,-.447,29.434+.89*sin(5.69*j)))
		m.box(Vector3(0,-1.1,.404),Vector3(5.65,2.17,7.311),ASH)
		_palazzo(parent,m.frame*Transform3D(Basis.from_scale(Vector3(.987,1,.937)),Vector3.ZERO),
			2+j%2,STUCCO[(j+2)%5])
	m.frame = Transform3D.IDENTITY
	for i in 8:
		var p := Vector3(-27.186+sin(i*2.72)*.116,SEA,4.204+i*2.331)
		m.rod(p-Y*.71,p+Y*1.59,.097,VINO,8)
		for j in 4:
			m.disc(p+Y*(.453+.307*j),.102,.144,MARBLE,8)
		m.rod(p+Y*1.58,p+Y*1.863,.107,SAND,8,.018)
