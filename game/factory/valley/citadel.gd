extends Node3D
## The gorge reveal uses the arena's own animated mask, sleeves and clockwork.
const Rig = preload("res://game/factory/boss/proprietor_rig.gd")
const Layout = preload("res://game/factory/valley/layout.gd")
const Shop = preload("res://game/factory/valley/workshop.gd")
const FACTORY = preload("res://game/factory/valley/assets/valley_grand_factory.glb")
const GATE = preload("res://game/factory/valley/assets/valley_sun_gate.glb")
const Paper = preload("res://game/factory/valley/mill.gd")
var _keeps: Array[Node3D] = []
var _gate: Node3D
var _locks: Array[StandardMaterial3D] = []
var _seal: Node3D
var _vault: Node3D
var _boss: Rig
var _bolts: Array[Shop] = []
var _calm := false
var _low := false
var _flare := OmniLight3D.new()


func build(library: Array[Mesh], low: bool, calm: bool) -> void:
	name = "GrandSunCitadel"
	position = Layout.CITADEL
	scale = Vector3.ONE*Layout.CITADEL_SIZE
	_calm = calm
	_low = low
	var model := FACTORY.instantiate() as Node3D
	add_child(model)
	for part in ["WestKeep","EastKeep"]:
		_keeps.append(model.find_child(part,true,false) as Node3D)
	_seal = model.find_child("DawnSeal",true,false) as Node3D
	_vault = model.find_child("EclipseVault",true,false) as Node3D
	_gate = GATE.instantiate() as Node3D
	add_child(_gate)
	_gate.position = Vector3(0,32,8.6)
	for part in _gate.find_children("*","GeometryInstance3D",true,false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 4:
		# Left to right as the workshops stand: mill, clock works, press, sky works.
		var glass := StandardMaterial3D.new()
		glass.roughness = 0.2
		glass.emission_enabled = true
		glass.emission = Paper.PAPER[i]
		(_gate.find_child("Lock%d"%i,true,false) as MeshInstance3D).material_override = glass
		_locks.append(glass)
		light_lock(i,0.0)
	add_child(_flare)
	_flare.position = Vector3(0,34,23)
	_flare.light_color = Color("bd85ff")
	_flare.omni_range = 65
	_flare.light_energy = 0
	for i in 7:
		var bolt := Shop.new()
		add_child(bolt)
		var p := Vector3(0,32,17)
		var direction := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/7.0+0.3)
		for j in 11:
			var q := p+direction*5+Vector3(sin(j*2.4+i),cos(j*3.2-i),0.36)*3
			var v := q-p
			var angles := Vector3(0,-atan2(v.z,v.x),atan2(v.y,Vector2(v.x,v.z).length()))
			bolt.part(Shop.LAMP,(p+q)*0.5,Vector3(v.length()+1,1.24,0.83),Color("932bff"),angles)
			bolt.part(Shop.LAMP,(p+q)*0.5+Vector3.BACK*0.39,Vector3(v.length()+0.7,0.48,0.35),Color("ffeaff"),angles)
			p = q
		bolt.bake(library)
		bolt.hide()
		_bolts.append(bolt)


## One lock of the gate for each finished workshop, in the colour of its paper.
func light_lock(i: int, amount: float) -> void:
	_locks[i].albedo_color = Color("2b2433").lerp(Paper.PAPER[i],amount)
	_locks[i].emission_energy_multiplier = 0.03+amount*(1.9+2.2*sin(PI*amount))


func awaken(t: float, dt: float, eye: Vector3) -> void:
	if not _boss:
		_boss = Rig.new()
		_boss.low_graphics = _low
		_boss.reduced_motion = _calm
		_boss.look_target = eye
		add_child(_boss)
		_boss.begin_transition()
	var split := smoothstep(0.04,0.62,t)
	var rise := smoothstep(0.17,0.93,t)
	for i in 2:
		var side := i*2-1
		_keeps[i].position = Vector3(side*(14+21*split),7+8*split,-6*split)
		_keeps[i].rotation.z = -side*split*0.57
	_seal.rotation.z = split*(0.33 if _calm else 1.42)
	_seal.scale = Vector3.ONE*maxf(0.001,1.0-smoothstep(0.16,0.5,t))
	_seal.position.y = 32+13*rise
	_gate.scale = _seal.scale
	_gate.rotation.z = -0.4*_seal.rotation.z
	_vault.position.y = 5*split-18*rise
	_flare.light_energy = sin(PI*t)*(2.0 if _calm else 9.0)
	for i in _bolts.size():
		var bolt := _bolts[i]
		bolt.visible = t > 0.04+i*0.021 and t < 0.75+i*0.032
		bolt.scale = Vector3.ONE*(0.86+0.3*split)
		bolt.rotation.z = 0.0 if _calm else 0.059*sin(t*36+i)
	_boss.visible = t > 0.17
	_boss.position = Vector3(0,16+8*rise,12+26*rise)
	_boss.scale = Vector3.ONE*(1.2+3.45*rise)
	_boss.look_target = eye
	_boss.step(dt)
