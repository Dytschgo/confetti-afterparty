extends RefCounted
## Brass ribs enclose a dry walk. The only crossings above the public
## walk are overhead trusses, clear of a 4 m bank and a standing player.
const Batch = preload("res://game/scale/maps/tidal/brasswork.gd")
const Consoles = preload("res://game/scale/maps/tidal/consoles.gd")
const Surface = preload("res://game/campaign/room_surface.gd")
const Crossing = preload("res://game/scale/maps/tidal/crossing.gd")
# Blender sculpts (scripts/blender/hero_tidal_reef.py): the riveted vault
# ribs, purlins and end-wall fans, and the reef kit for the two wells.
const RIBS := preload("res://assets/props/rebuild/tidal_dome_ribs.glb")
const CORAL := preload("res://assets/props/rebuild/tidal_coral_kit.glb")
# Opal globe lamps and the gallery over the north door
# (scripts/blender/polish_tidal.py).
const LAMPS := preload("res://assets/props/rebuild/tidal_globe_lamp.glb")
const GALLERY := preload("res://assets/props/rebuild/tidal_gallery_bridge.glb")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const OIL := Color("112440")
const BLUE := Color("154065")
const TEAL := Color("14747f")
const BRASS := Color("efaa50")
const GILT := Color("ffdc8c")
const PEARL := Color("fff0d3")
const LIGHT := Color("fff5cb")
const SEA := Color("66e9f6")
const WINDOW := Color("34acd3")
const GLOW := Color("ffd9b0")
const SPRING := 7.92
const SPAN := 12.96
# Spring-line entablature and the soffit band that closes the gap between
# the chamfered window heads and the rectangular vault (Pic 29).
const VAULT_X := 12.325
const VAULT_Z := 10.835
const SOFFIT := 7.74
# Under the north gallery the glazing stops at a transom, so the gallery
# slab and both stair flights pass over it instead of through the glass.
const GALLERY_X := 4.45
const TRANSOM := 5.75
var _low := false
var _steel := Batch.new()
var _gold := Batch.new()
var _lamp := Batch.new()
var _glass := Batch.new()
var _host: Node3D
var _reef: Dictionary = {}
var _corals := 0
var _upright: Array[Transform3D] = []
var _bracket: Array[Transform3D] = []

func assemble(host: Node3D, area: Surface, low: bool, targets: Array[Vector3],
		hub: Vector2, radius: float) -> void:
	_low = low
	_host = host
	_reef_kit()
	_perimeter(area.outline)
	_roof()
	_spring_ring(area.outline)
	for end: int in [-1,1]:
		_end_wall(end)
		_bay(end)
	for i in range(1,area.islands.size()):
		_well(area.islands[i],i)
	_mosaic(Vector3(0,0,4.95))
	_walks(hub,radius)
	var fittings := Consoles.new()
	fittings.install(host,_steel,_gold,_lamp,_glass,targets,low)
	_steel.install(host,"EnamelAndFlutedPiers",Batch.finish(0.17,0.38))
	_gold.install(host,"RivetedBrass",Batch.finish(0.46,0.24))
	_lamp.install(host,"OpalLamps",Batch.finish(0,0.4,false))
	_glass.install(host,"ObservationGlass",Batch.acrylic(0.15))
	_hang_lamps()
	if not low:
		# Warm gilt fill against the cool cyan sea, high on both promenades.
		for side: int in [-1,1]:
			var warm := OmniLight3D.new()
			warm.name = "GiltFill%s" % ("West" if side<0 else "East")
			warm.position = Vector3(side*8.4,5.7,-0.6)
			warm.light_color = Color("ffc27a")
			warm.light_energy = 0.85
			warm.omni_range = 9.0
			warm.omni_attenuation = 1.0
			warm.light_specular = 0.55
			host.add_child(warm)

func _point(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x,y,p.y)

## A globe on a newel or post. Its foot is 1.58 radii below the centre.
func _globe(at: Vector3, size: float) -> void:
	_upright.append(Transform3D(Basis.from_scale(Vector3.ONE*size),at))

## A globe on a swan-neck bracket, clear of the wall or pier it hangs from.
func _wall_globe(wall: Vector3, inward: Vector3, size: float) -> void:
	_bracket.append(Transform3D(Basis(Y.cross(inward),Y,inward)*size,wall+inward*1.4*size))

func _hang_lamps() -> void:
	var kit := LAMPS.instantiate()
	for kind: String in ["GlobeUpright","GlobeBracket"]:
		var poses := _upright if kind=="GlobeUpright" else _bracket
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = (kit.find_child(kind+("Low" if _low else ""),true,false) as MeshInstance3D).mesh
		batch.instance_count = poses.size()
		for i in poses.size():
			batch.set_instance_transform(i,poses[i])
		var lamps := MultiMeshInstance3D.new()
		lamps.name = kind+"Lamps"
		lamps.multimesh = batch
		lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_host.add_child(lamps)
	kit.free()

func _balustrade(a: Vector3, b: Vector3, scale: float, lantern: bool) -> void:
	var lift := Y*scale
	var span := b-a
	var length := span.length()
	var long := length>2.28
	_steel.beam(a+lift*0.095,b+lift*0.095,0.13,0.19,BLUE)
	_gold.post(a+lift*0.20,b+lift*0.20,0.029,BRASS,6)
	_gold.post(a+lift*0.94,b+lift*0.94,0.051,BRASS)
	_gold.post(a+lift*0.995,b+lift*0.995,0.014,GILT,5)
	var n := maxi(1,ceili(length/1.52))
	for j in n:
		var root := a+span*(float(j)/n)
		var sill := root+lift*0.18
		_steel.post(root,root+lift,0.053,OIL,8)
		_gold.post(root+lift*0.12,root+lift*0.29,0.087,BRASS,8,0.052)
		_gold.post(root+lift*0.83,root+lift,0.055,GILT,8,0.082,true)
		if lantern and j==0:
			_globe(root+lift+Y*0.13,0.095)
		var half := span/(2.0*n)
		if not _low or long:
			_gold.hoop(sill+half,half,lift*0.70,0.017,BRASS,9,4,0.0,PI)
			if not _low:
				_gold.post(sill+half,sill+half+lift*0.68,0.012,GILT,5)

func _perimeter(path: PackedVector2Array) -> void:
	for i in path.size():
		var a := _point(path[i-1])
		var b := _point(path[i])
		var mid := (a+b)*0.5
		var north_door := mid.z < -9.95 and absf(mid.x)<2.32
		var south_door := is_equal_approx(mid.z,10.0)
		# Threshold rebates seat the complete depth of both casings,
		# the cleanup counter and the north travel leaf.
		if north_door or south_door:
			var apron := Z*signf(mid.z)*0.97
			_steel.quad(a,b,b+apron,a+apron,BLUE)
			_gold.beam(a+Y*0.004,b+Y*0.004,0.048,0.007,BRASS)
			continue
		_steel.quad(a-Y*1.8,b-Y*1.8,b,a,OIL)
		var gate := Crossing.at_edge(path[i-1],path[i])
		if not gate:
			_balustrade(a,b,1.0,i%2==0)
		# The window descends to the handrail and turns with the bays.
		var top_a := Vector3(a.x,SPRING,a.z)
		var top_b := Vector3(b.x,SPRING,b.z)
		if mid.z < -8.9 and minf(absf(a.x),absf(b.x)) < GALLERY_X:
			_gallery_glass(a,b)
		elif gate:
			# The sea gate fills the bay up to its lintel.
			_glass.quad(a+Y*2.72,b+Y*2.72,top_b,top_a,WINDOW)
		else:
			_glass.quad(a,b,top_b,top_a,WINDOW)
		_steel.beam(top_a,top_b,0.24,0.37,OIL)
		_gold.post(top_a-Y*0.20,top_b-Y*0.20,0.066,BRASS)
		_gold.post(top_a+Y*0.19,top_b+Y*0.19,0.045,GILT)
		if absf(b.x)<4.5 or (absf(b.x)>11.0 and absf(b.z)<3.5):
			# No pier here: a gilt knuckle still binds the two head beams.
			_gold.post(top_b-Y*0.26,top_b+Y*0.26,0.17,BRASS,10,0.17,true)
			continue
		_steel.post(b,top_b,0.112,BLUE)
		_gold.post(b+Y,top_b,0.054,BRASS)
		for y: float in [1.0,6.85,7.42]:
			_gold.post(b+Y*y,b+Y*(y+0.12),0.168,BRASS,10,0.136,true)
		if absf(b.x)>11.1:
			var inner := -X*signf(b.x)
			_wall_globe(b+Y*3.07+inner*0.108,inner,0.15)
		# The arches of the window bays pass the piers beside them at this height.
		if absf(b.x) < 11.0 or absf(b.z) > 7.6:
			_sconce(b+Y*5.35,Vector3(-b.x,0,-b.z).normalized())

func _gallery_glass(a: Vector3, b: Vector3) -> void:
	var stops: Array[float] = [0.0,1.0]
	for edge_x: float in [-GALLERY_X,GALLERY_X]:
		if (a.x-edge_x)*(b.x-edge_x) < 0.0:
			stops.append((edge_x-a.x)/(b.x-a.x))
	stops.sort()
	for k in range(1,stops.size()):
		var p := a.lerp(b,stops[k-1])
		var q := a.lerp(b,stops[k])
		if absf((p.x+q.x)*0.5) >= GALLERY_X:
			_glass.quad(p,q,q+Y*SPRING,p+Y*SPRING,WINDOW)
			continue
		_glass.quad(p,q,q+Y*(TRANSOM-0.1),p+Y*(TRANSOM-0.1),WINDOW)
		_steel.beam(p+Y*TRANSOM,q+Y*TRANSOM,0.24,0.2,OIL)
		_gold.post(p+Y*(TRANSOM+0.11),q+Y*(TRANSOM+0.11),0.03,GILT)
		# Where full-height glass meets the open bay, a mullion closes it.
		for end: Vector3 in [p,q]:
			if is_equal_approx(absf(end.x),GALLERY_X):
				_steel.post(end+Y*(TRANSOM-0.1),end+Y*SPRING,0.09,BLUE,8)
				_gold.post(end+Y*(TRANSOM+0.1),end+Y*(TRANSOM+0.22),0.13,BRASS,8,0.11,true)

# The vault springs from an entablature at x = +/-SPAN that receives every
# rib foot. A soffit band at the window heads runs out to it and to the end
# beams, so no pier, head beam or rib ends in open air at a corner.
func _spring_ring(path: PackedVector2Array) -> void:
	for side: int in [-1,1]:
		var a := Vector3(side*12.675,7.77,-11.15)
		var b := Vector3(side*12.675,7.77,11.15)
		_steel.beam(a,b,0.70,0.42,OIL)
		var inner := Vector3(-side*0.36,0,0)
		_gold.post(a+inner-Y*0.2,b+inner-Y*0.2,0.04,BRASS)
		_gold.post(a+inner+Y*0.2,b+inner+Y*0.2,0.03,GILT)
	var outer := PackedVector3Array()
	for p in path:
		var reach := minf(VAULT_X/maxf(absf(p.x),0.001),VAULT_Z/maxf(absf(p.y),0.001))
		outer.append(Vector3(p.x,0,p.y)*maxf(reach,1.0)+Y*SOFFIT)
	for i in path.size():
		var a := _point(path[i-1],SOFFIT)
		var b := _point(path[i],SOFFIT)
		var oa := outer[i-1]
		var ob := outer[i]
		_soffit(a,b,ob)
		_soffit(a,ob,oa)
		# Fill the corner where the band turns from a side onto an end wall.
		if (absf(oa.x) >= VAULT_X-0.001) != (absf(ob.x) >= VAULT_X-0.001):
			_soffit(oa,ob,Vector3(signf(oa.x+ob.x)*VAULT_X,SOFFIT,signf(oa.z+ob.z)*VAULT_Z))

func _soffit(a: Vector3, b: Vector3, c: Vector3) -> void:
	_steel.triangle(a,b,c,OIL)
	_steel.triangle(a,c,b,OIL)

# Gilt scallop backplate on the pier, holding a glowing warm pearl.
func _sconce(at: Vector3, inward: Vector3) -> void:
	var side := inward.cross(Y).normalized()
	var root := at+inward*0.13
	_gold.post(at,root+inward*0.06-Y*0.05,0.032,BRASS,6)
	for j in 5:
		var a := PI*(j+0.5)/5.0
		_gold.post(root,root+(side*cos(a)+Y*sin(a))*0.25,0.016,GILT,5)
	_gold.hoop(root,side*0.27,Y*0.27,0.018,BRASS,10 if _low else 14,4,0.0,PI)
	_lamp.pearl(root+inward*0.15+Y*0.06,Vector3.ONE*0.085,GLOW,8 if _low else 12,5)

func _roof_point(angle: float, z: float) -> Vector3:
	return Vector3(SPAN*cos(angle),SPRING+4.85*sin(angle),z)

func _roof() -> void:
	# A broad ribbed barrel vault, with a clear view of the sky so
	# the surface light and the moving fish remain visible on approach.
	for i in 24:
		var lo := PI*i/24
		var hi := PI*(i+1)/24
		var a := _roof_point(lo,-11)
		var b := _roof_point(lo,11)
		_glass.quad(a,b,_roof_point(hi,11),_roof_point(hi,-11),SEA)
	for end: int in [-1,1]:
		var center := Vector3(0,SPRING,11*end)
		for i in 24:
			var rim := _roof_point(PI*i/24,11*end)
			var next := _roof_point(PI*(i+1)/24,11*end)
			_glass.triangle(center,rim,next,WINDOW)
	# Seven riveted box-section ribs with lamp strips, fan gussets and
	# pearl keystones, T-section purlins and both end-wall sunbursts.
	var vault := RIBS.instantiate() as Node3D
	vault.name = "VaultRibs"
	_host.add_child(vault)
	_quiet(vault)

func _bay(side: int) -> void:
	# A wraparound whale window opposite an iron liner viewport. Leave
	# the middle six metres mullion-free at standing height on both sides.
	var center := Vector3(side*12.89,1.11,0)
	for k in 3:
		var frame := center-X*(0.12*k*side)
		_steel.hoop(frame,Z*(6.88-0.17*k),Y*(6.52-0.15*k),0.118,BLUE if k==0 else OIL,36,8,0.0,PI)
		_gold.hoop(frame,Z*(6.77-0.17*k),Y*(6.40-0.15*k),0.046,GILT if k==2 else BRASS,36,6,0.0,PI)
	for j in 15:
		var angle := PI*(j+0.5)/15.0
		var stud := center+Z*(6.71*cos(angle))+Y*(6.37*sin(angle))
		_gold.post(stud,stud-X*(0.32*side),0.086,BRASS,8,0.092,true)
	for z: float in [-5.60,4.60]:
		var sill := X*12.42*side+Z*z
		_steel.beam(sill-Z*1.26+Y*0.35,sill+Z*1.26+Y*0.35,0.58,0.70,BLUE)
		_gold.beam(sill-Z*1.26+Y*0.72,sill+Z*1.26+Y*0.72,0.58,0.05,BRASS)
	for z: float in [-6.7,6.7]:
		var foundation := center+Z*z
		_steel.beam(foundation-Y*0.90,foundation-X*side*0.72-Y*0.90,0.39,0.42,OIL)
		_steel.post(foundation-Y,foundation+Y*1.037,0.19,BLUE,10,0.19,true)
		_gold.post(foundation+Y*0.95,foundation+Y*1.045,0.215,BRASS,14,0.2,true)
		# On an arm of its own, clear of the arch that springs from this foot.
		_wall_globe(foundation+Y*0.62-X*side*0.42,-X*side,0.15)

func _end_wall(side: int) -> void:
	var z := 10.99*side
	var front := -Z*side
	var center := Vector3(0,0,z)
	_steel.beam(center+X*12.90+Y*7.85,center-X*12.90+Y*7.85,0.31,0.56,OIL)
	for y: float in [7.57,8.10]:
		_gold.post(center-X*12.9+Y*y,center+X*12.9+Y*y,0.077,BRASS)
	# Scalloped transoms, clear of every route title and sliding leaf.
	var openings: Array[float] = [0.0]
	if side>0:
		openings.assign([-7.43,0.0,7.43])
	for x in openings:
		var base := center+X*x+front*0.035
		for sign_x: int in [-1,1]:
			var foot := base+X*sign_x*2.05
			_steel.post(foot,foot+Y*4.16,0.17,OIL,10,0.14)
			_gold.post(foot+front*0.147,foot+Y*4.13+front*0.147,0.045,BRASS)
			_wall_globe(foot+front*0.19+Y*3.51,front,0.16)
		var eye := base+Y*4.13
		_steel.hoop(eye,X*2.04,Y*2.64,0.174,OIL,24,8,0.0,PI)
		_gold.hoop(eye+front*0.11,X*2.05,Y*2.64,0.091,BRASS,24,6,0.0,PI)
		_shell(eye+front*0.17,1.83,1.97)
		_steel.beam(eye-X*2.06,eye+X*2.06,0.25,0.17,BLUE)
		_gold.post(eye-X*2.11+front*0.14,eye+X*2.11+front*0.14,0.055,BRASS)
	# The gallery over the gate: a bowed slab at 6.23 m, 8.8 m wide, above
	# the near schools. Its stair openings (|x| 2.70-3.95) meet the
	# mezzanine's flights at z -10.12 and its back clears the door arch.
	if side>0:
		return
	var gallery := GALLERY.instantiate() as Node3D
	gallery.name = "DoorGallery"
	_host.add_child(gallery)
	_quiet(gallery)
	# One lamp on each newel, either side of both openings and at the ends.
	for x: float in [-4.30,-3.95,-2.70,2.70,3.95,4.30]:
		_globe(Vector3(x,7.45+1.58*0.085,-10.18),0.085)

func _shell(base: Vector3, width: float, height: float) -> void:
	for petal in 11:
		var a := PI*(0.076+0.848*petal/11.0)
		var b := PI*(0.076+0.848*(petal+1)/11.0)
		var p := base+X*width*cos(a)+Y*height*sin(a)
		var q := base+X*width*cos(b)+Y*height*sin(b)
		var apex := (p+q)*0.5+Y*0.1
		var t := Color("ffb190") if petal%2 else Color("f6dfce")
		_lamp.triangle(base,p,apex,t)
		_lamp.triangle(base,apex,q,t.lightened(0.20))
		_gold.post(base,p,0.036,BRASS,6)
		_gold.post(p,apex,0.04,GILT,6)
		_gold.post(apex,q,0.04,GILT,6)

func _well(path: PackedVector2Array, index: int) -> void:
	for i in path.size():
		var a := _point(path[i-1])
		var b := _point(path[i])
		_balustrade(a,b,0.94,i%3==0)
		_steel.quad(a-Y*1.17,b-Y*1.17,b,a,TEAL)
		_lamp.post(a-Y*0.13,b-Y*0.13,0.029,SEA,5)
		_glass.quad(a,b,b+Y*0.89,a+Y*0.89,WINDOW)
	# An actual flooded opening, never a raised prop on a paper column.
	# Sculpted reef rock and coral sit on the well floor, below the deck.
	var plants := [Vector2(-7.31,-2),Vector2(-6.95,-0.53),Vector2(-6.01,1.06),Vector2(-4.65,2.20)]
	if index==2:
		plants = [Vector2(7.55,2.16),Vector2(7.02,-0.38),Vector2(6.15,-2.08),Vector2(4.52,-3.72)]
	var kinds: Array[String] = ["Staghorn","SeaFan","Anemone","Brain","TubeSponge","TableCoral"]
	for i in plants.size():
		var base := _point(plants[i],-1.52)
		var turn := index*1.7+i*2.3
		_coral("ReefRock",Transform3D(Basis(Y,turn).scaled(Vector3(0.62,0.7,0.55)),base+Y*0.12))
		for j in 2:
			var piece := kinds[(i*2+j+index)%kinds.size()]
			var at := base+Y*0.2+Vector3(cos(turn+j*2.6),0,sin(turn+j*2.6))*0.16
			var size := 1.15 if piece in ["Staghorn","SeaFan"] else 0.85
			_coral(piece,Transform3D(Basis(Y,turn+j).scaled(Vector3.ONE*size),at))

func _mosaic(origin: Vector3) -> void:
	# The mother-of-pearl nautilus appears as the front drift recedes.
	# Its metal divisions stay beneath the thickness of a paper quad.
	# The last whorl tapers to a point and its pearl shades into the deck
	# blue, so the shell lip dissolves instead of ending on a square cut.
	var deck := Color("2c5878")
	for k in 42:
		var a := TAU*k/28.0
		var b := TAU*(k+1)/28.0
		var h := 0.20+0.035*k
		var q := h+0.035
		var u := X*cos(a)+Z*sin(a)
		var v := X*cos(b)+Z*sin(b)
		var p := origin+Y*0.0028
		var inner := maxf(0.07,h-0.54)
		var start := h-(h-inner)*(1.0-_taper(k))
		var stop := q-(q-inner-0.035)*(1.0-_taper(k+1))
		var tone: Color = [Color("f6d8c6"),Color("7aced6"),Color("bb9add"),Color("a4e1e1")][k%4]
		tone = tone.lerp(deck,0.7*_taper(k))
		_steel.quad(p+u*start,p+v*stop,p+v*q,p+u*h,tone)
		if h-start>0.02:
			_gold.beam(p+u*start+Y*0.001,p+u*h+Y*0.001,0.020,0.003,BRASS)
		_gold.beam(p+u*h+Y*0.001,p+v*q+Y*0.001,0.033,0.003,GILT)
	_gold.post(origin,origin+Y*0.004,0.14,GILT,18,0.14,true)

static func _taper(wedge: int) -> float:
	return clampf((wedge-33)/9.0,0.0,1.0)

func _walks(hub: Vector2, radius: float) -> void:
	# Flush traces follow the two interior arcs. Their outer ends stop
	# before the complementary coral wells, with a walk around each tip.
	for side: int in [-1,1]:
		for offset: float in [0.0,0.12]:
			var prior := Vector3.ZERO
			for i in 41:
				var t := i/40.0
				var a := -1.32+t*2.82
				var r := radius+0.68+offset+t*1.10
				var at := _point(hub,0.003)+Vector3(cos(a)*side*r,0,sin(a)*r)
				if i>0:
					_gold.beam(prior,at,0.034 if offset==0.0 else 0.012,0.003,BRASS)
				prior = at

func _quiet(prop: Node) -> void:
	for mesh in prop.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _reef_kit() -> void:
	var kit := CORAL.instantiate()
	for part in kit.find_children("*","MeshInstance3D",true,false):
		var mesh := part as MeshInstance3D
		_reef[String(mesh.name)] = mesh.mesh
	kit.free()

func _coral(piece: String, pose: Transform3D) -> void:
	var mesh: Mesh = _reef.get(piece+("Low" if _low else ""),_reef.get(piece))
	if mesh == null:
		return
	var coral := MeshInstance3D.new()
	_corals += 1
	coral.name = "WellReef%d" % _corals
	coral.mesh = mesh
	coral.transform = pose
	coral.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_host.add_child(coral)
