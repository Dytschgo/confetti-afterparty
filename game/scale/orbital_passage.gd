extends Node3D
## A circuit of three observatories. A lift bridge waits below the central
## orrery. Clearing the labs docks the span and brings up the handrails.
const TITLE := "Orrery Annex"
const CLUE := "Clear three star labs"
const REWARD_NAME := "Gravity Lens"
const Trials = preload("res://game/scale/orrery_trials.gd")
const LENS := preload("res://assets/props/rebuild/hotel_gravity_lens.glb")

const INK := Color("171b37")
const FRAME := Color("374566")
const DECK := Color("8595b9")
const MILK := Color("ffefd5")
const GOLD := Color("eda553")
const CYAN := Color("68f4ee")
const CORAL := Color("ff7653")
const IRIS := Color("b3a0ff")
const RING_CENTER := Vector3(0,0,-5.5)
## Closed double doors at the deck edge, behind the arrival point.
const RETURN_DOOR := preload("res://assets/props/room-gate.glb")
const RETURN_AT := Vector3(0,0,1.48)

var _batch: SurfaceTool
var _finish := StandardMaterial3D.new()
var _low := false
const Gallery = preload("res://game/scale/orrery_gallery.gd")
var _meridian: Gallery
var _elapsed := 0.0
var _open := false
var _dock := 0.0
var _descent := 1.0
var _rotor: Node3D
var _bridge: Node3D
var _rails: Node3D
var _gates: Node3D
var _lens: Node3D
var lab_fill: Array[float] = [0.0,0.0,0.0]
var lab_lit := 0
var _targets: Array[float] = [0.0,0.0,0.0]
var _mechanisms: Array[Node3D] = [null,null,null]
var _signals: Array[ShaderMaterial] = [null,null,null]
var _signal_shader := Shader.new()
const SIGNAL := """
shader_type spatial;
render_mode unshaded;
uniform float fraction = 0.0;
void fragment() {
	// Each tick has a constant threshold on both the deck and the dial.
	// The last detent lights the central star, including on saved clears.
	float lit = step(UV.x,fraction);
	vec3 dye = mix(vec3(0.20,0.23,0.35),COLOR.rgb,lit);
	ALBEDO = OUTPUT_IS_SRGB ? dye : pow(dye,vec3(2.2));
}
"""

func areas(unlocked: bool) -> Array[Rect2]:
	# Player centres are inset 0.4 m from the exposed deck edges. Both
	# junctions overlap the transverse galleries by at least 1.1 m.
	var loop: Array[Rect2] = [
		Rect2(-7.35,-1.1,14.7,2.2),Rect2(-7.35,-12.2,2.7,13.3),
		Rect2(-7.35,-12.2,14.7,2.4),Rect2(4.65,-12.2,2.7,13.3)]
	if unlocked:
		loop.append(Rect2(-1.15,-11.1,2.3,11.3))
	return loop

func piles() -> Array[Vector2]:
	return [Vector2(-6,-4.5),Vector2(0,-11),Vector2(6,-4.5)]

func discovery() -> Vector2:
	return Vector2(0,-5.5)

func setup(low: bool, instruments := false) -> void:
	_low = low
	if instruments:
		_meridian = Gallery.new()
		add_child(_meridian)
		_meridian.setup(low)
	_signal_shader.code = SIGNAL
	_finish.vertex_color_use_as_albedo = true
	_finish.vertex_color_is_srgb = true
	_finish.metallic = 0.14
	_finish.roughness = 0.55
	_begin()
	_gallery()
	_labs(instruments)
	_mount("StarLabs")
	_begin()
	# The centre spindle is high enough to clear the Lens and the camera.
	_orb(Vector3.ZERO,0.59,[GOLD,CORAL,GOLD,MILK])
	for i in 3:
		var tilt := Basis(Vector3.RIGHT,0.23+0.18*i)
		var radius := 1.14+i*0.52
		_ring(Vector3.ZERO,radius,0.041,GOLD,tilt)
		var moon := tilt*(Vector3.RIGHT.rotated(Vector3.UP,2.1*i)*radius)
		_orb(moon,0.12+0.042*i,[CYAN,IRIS,MILK])
	_rotor = _mount("ThreeBodyClock")
	_rotor.position = RING_CENTER+Vector3.UP*4.18
	_span()
	# The handheld lens repeats the suspended clock at pocket scale.
	_lens = LENS.instantiate() as Node3D
	_lens.name = "Discovery"
	add_child(_lens)
	_lens.position = RING_CENTER+Vector3.UP
	_lens.hide()
	_light(Vector3(-3.8,3.4,-6.4),CYAN)
	if not low:
		_light(Vector3(3.8,3.4,-5.2),CORAL)
	tick(0.0)

func reveal() -> void:
	if _open:
		return
	_open = true
	_gates.hide()
	_lens.show()
	_descent = 0.0 if is_visible_in_tree() else 1.0
	_lens_pose()
	# The walking surface snaps flush immediately. Only side rails move.
	_bridge.position.y = 0.0

func tick(delta: float) -> void:
	if _meridian:
		_meridian.tick(delta)
	for i in 3:
		if lab_fill[i] != _targets[i]:
			_pose_lab(i,move_toward(lab_fill[i],_targets[i],delta*1.55))
	_elapsed = fposmod(_elapsed+delta,TAU*20.0)
	_rotor.rotation.y = 0.25*_elapsed
	if not _open:
		_bridge.position.y = -1.85+0.18*sin(1.1*_elapsed)
		_rails.position.y = _bridge.position.y-0.9
		return
	_dock = minf(1.0,_dock+delta*1.35)
	_rails.position.y = -0.90*(1.0-smoothstep(0.0,1.0,_dock))
	if is_instance_valid(_lens) and _lens.visible:
		_descent = minf(1.0,_descent+delta/0.94)
		_lens_pose()

func lab_progress(site: int, cleared: float, restored := false) -> void:
	_targets[site] = clampf(cleared,0.0,1.0)
	if restored:
		_pose_lab(site,_targets[site])

func _pose_lab(site: int, fraction: float) -> void:
	lab_fill[site] = fraction
	var bit := 1<<site
	lab_lit = (lab_lit | bit) if fraction==1.0 else (lab_lit & ~bit)
	_signals[site].set_shader_parameter("fraction",fraction)
	var mechanism := _mechanisms[site]
	var u := smoothstep(0.0,1.0,fraction)
	match site:
		0:
			# Roll Saturn's belt into alignment with the bearing marks.
			mechanism.basis = Basis(Vector3.UP,PI/2)*Basis(Vector3.BACK,lerpf(0.58,-0.48,u))*Basis(Vector3.RIGHT,lerpf(0.18,0.72,u))
		1:
			# The moon traverses the bright face until its centre locks.
			mechanism.position = Vector3(-0.90*(1.0-u),2.68+0.14*sin(PI*u),-12.09)
		2:
			# Both stars pivot around the same centre of mass. Low takes
			# the short path to the identical final orientation.
			var sweep := PI*0.62 if _low else PI*0.62+TAU
			mechanism.basis = Basis(Vector3.UP,-PI/2)*Basis(Vector3.BACK,sweep*u)

func _lens_pose() -> void:
	# The lens drops out of the orrery's axis as the bridge docks.
	var drop := smoothstep(0.0,0.75,_descent)
	var settle := smoothstep(0.75,1.0,_descent)
	var tilt := 1.0-smoothstep(0.12,0.90,_descent)
	var intensity := 0.38 if _low else 1.0
	_lens.position.y = 1.0+(1.43-1.55*drop+0.12*settle)*intensity
	_lens.rotation = Vector3(0.20*sin(1.5*_elapsed)+1.28*tilt*intensity,
		1.35*_elapsed,0.23-PI*tilt*intensity)

func _light(at: Vector3, dye: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = 7.6
	lamp.light_color = dye
	lamp.light_energy = 2.3
	lamp.shadow_enabled = false
	add_child(lamp)

func _span() -> void:
	_begin()
	for z in [-1.47,-9.43]:
		_box(Vector3(0,0.40,z),Vector3(3.07,0.8,0.09),INK)
		for i in range(-4,5):
			_box(Vector3(i*0.32,0.48,z),Vector3(0.135,0.38,0.105),CORAL,Basis(Vector3.BACK,0.42))
		_box(Vector3(0,0.825,z),Vector3(3.08,0.05,0.12),GOLD)
	_gates = _mount("DockBarriers")
	_begin()
	_box(Vector3(0,-0.14,-5.45),Vector3(3.1,0.26,7.9),FRAME)
	for i in 10:
		var z := -1.895-i*0.79
		_box(Vector3(0,-0.006,z),Vector3(2.94,0.012,0.766),DECK)
		for side in [-1,1]:
			_box(Vector3(side*1.24,0.003,z),Vector3(0.07,0.006,0.62),CYAN)
	_ring(RING_CENTER+Vector3.UP*0.008,0.81,0.016,GOLD)
	_bridge = _mount("DockingSpan")
	_begin()
	for x in [-1.49,1.49]:
		_guard(Vector3(x,0,-9.4),Vector3(x,0,-1.5),CYAN)
	_rails = _mount("RisingHandrails")

func _gallery() -> void:
	# Four galleries around a deep service well. Black reveals separate
	# the floor panels without painting a second surface over the deck.
	for z in [0.0,-11.0]:
		var depth := 3.0 if z==0.0 else 3.2
		_box(Vector3(0,-0.22,z),Vector3(15.5,0.40,depth),INK)
		for i in 10:
			_box(Vector3((i-4.5)*1.55,-0.01,z),Vector3(1.529,0.02,depth-0.02),DECK)
		for x in [-2.9,2.9]:
			_guard(Vector3(x-1.35,0,-1.46 if z==0 else -9.44),Vector3(x+1.35,0,-1.46 if z==0 else -9.44),GOLD)
		if z==0.0:
			# The return door stands in a gap in this rail.
			_guard(Vector3(-7.7,0,1.45),Vector3(-1.74,0,1.45),GOLD)
			_guard(Vector3(1.74,0,1.45),Vector3(7.7,0,1.45),GOLD)
		else:
			_guard(Vector3(-7.7,0,-12.55),Vector3(7.7,0,-12.55),GOLD)
	for side: int in [-1,1]:
		_box(Vector3(side*6,-0.22,-5.45),Vector3(3.50,0.40,7.9),INK)
		for i in 5:
			_box(Vector3(side*6,-0.01,-2.29-i*1.58),Vector3(3.48,0.02,1.56),DECK)
		_guard(Vector3(side*4.29,0,-1.5),Vector3(side*4.29,0,-9.4),CYAN)
		_guard(Vector3(side*7.7,0,1.45),Vector3(side*7.7,0,-12.55),GOLD)
	for site in piles():
		var pad := Vector3(site.x,0.009,site.y)
		_ring(pad,1.18,0.018,INK)
		for k in 12:
			var turn := Basis(Vector3.UP,k*TAU/12)
			_box(pad+turn*Vector3.RIGHT*1.27,Vector3(0.105,0.014,0.05),GOLD,turn)
	_box(Vector3(0,-4.12,-5.5),Vector3(19,0.2,17),INK)
	for i in 7:
		_ring(Vector3(0,-3.96,-5.5),0.85+i*0.48,0.036,IRIS if i%2 else FRAME)
	_box(Vector3(0,5.60,-5.5),Vector3(0.12,2.65,0.12),GOLD)
	for z in [-10.95,-5.5,-0.05]:
		_box(Vector3(0,6.93,z),Vector3(19,0.21,0.33),FRAME)
		_box(Vector3(0,6.80,z),Vector3(15,0.046,0.11),GOLD)

func _guard(a: Vector3, b: Vector3, ink: Color) -> void:
	var n := ceili(a.distance_to(b)/1.6)
	for i in n+1:
		var point := a.lerp(b,float(i)/n)
		_box(point+Vector3.UP*0.40,Vector3(0.082,0.80,0.082),FRAME)
		_box(point+Vector3.UP*0.08,Vector3(0.13,0.16,0.13),ink)
	_beam(a+Vector3.UP*0.81,b+Vector3.UP*0.81,0.075,ink)
	_beam(a+Vector3.UP*0.39,b+Vector3.UP*0.39,0.035,FRAME)

func _labs(instruments: bool) -> void:
	# The maintenance route labels the exhibits, the playable annex names the games.
	var names := Trials.NAMES if instruments else ["Ice Belt", "Eclipse", "Twins"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 349729
	for face in 4:
		# Every bay is built in its own coordinates, with positive Z
		# pointing inwards from the window towards the player.
		var axes := Basis(Vector3.UP,face*PI/2)
		var panel := RING_CENTER-axes.z*(8.46 if face%2==0 else 9.75)
		var width := 19.56 if face%2==0 else 16.84
		_box(panel+Vector3.UP*1.45,Vector3(width,11.3,0.16),Color("11142f"),axes)
		for i in (54 if _low else 105):
			var point := panel+axes*Vector3(rng.randf_range(-0.49,0.49)*width,rng.randf_range(-3.7,6.8),0.1)
			var size := rng.randf_range(0.012,0.048)
			var colour := MILK if i%3 else CYAN
			_face(point-axes.x*size,point-axes.y*size*1.65,point+axes.x*size,point+axes.y*size*1.65,colour)
		for i in range(-3,4):
			var rib := panel+axes*Vector3(i*width/6.0,1.43,0.19)
			_box(rib,Vector3(0.19,11.1,0.20),FRAME,axes)
			_box(rib+axes.z*0.11,Vector3(0.046,10.6,0.04),GOLD,axes)
			for side in [-1,1]:
				_beam(rib+axes.y*4.25,rib+axes.y*5.35+axes.x*side,0.11,GOLD)
		if face==2:
			var door := RETURN_DOOR.instantiate() as Node3D
			door.name = "ReturnDoor"
			door.position = RETURN_AT
			door.rotation.y = PI
			add_child(door)
			# The name board is seated on the lintel of the frame.
			_box(RETURN_AT+Vector3(0,3.25,-0.08),Vector3(2.9,0.46,0.16),FRAME)
			_box(RETURN_AT+Vector3(0,3.49,-0.08),Vector3(2.98,0.04,0.2),GOLD)
			_label("RETURN   /   PAVILION",RETURN_AT+Vector3(0,3.25,-0.18),axes,MILK).pixel_size = 0.0033
			continue
		var centre := panel+axes*Vector3(0 if face==0 else axes.x.z,2.68 if face==0 else 2.12,1.09)
		# North: a clockwork eclipse. West: a gas giant with a tilted
		# ice belt. East: a binary pair with a thread of borrowed light.
		var dye := CYAN if face==1 else (GOLD if face==0 else IRIS)
		_box(centre+Vector3.UP*1.83,Vector3(3.63,0.62,0.13),INK,axes)
		for y in [1.53,2.13]:
			_box(centre+Vector3.UP*y,Vector3(3.7,0.039,0.15),dye,axes)
		var site := 0 if face==1 else (1 if face==0 else 2)
		var plate := "%02d   %s" % [site+1,names[site].to_upper()]
		_label(plate,centre+Vector3.UP*1.83+axes.z*0.08,axes,dye)
		_ring(centre,1.29,0.056,GOLD,axes*Basis(Vector3.RIGHT,PI/2))
		for i in 16:
			var spoke := axes*Basis(Vector3.BACK,i*TAU/16.0)
			_box(centre+spoke.y*1.16,Vector3(0.052,0.16,0.045),dye,spoke)
		if face==0:
			_orb(centre,0.74,[GOLD,CORAL,MILK,CORAL,GOLD])
		elif face==1:
			_orb(centre,0.63,[FRAME,CYAN,IRIS,MILK,IRIS,CYAN])
		_workstation(site,centre,axes,dye)
		_instrument(site,centre,axes,dye)
	_box(Vector3(0,7.2,-5.5),Vector3(19.5,0.2,16.92),INK)

# The instrument shelf projects from the deck *outside* the guard rail.
# Local X follows the clockwise route; Z points back towards the player.
func _workstation(site: int, centre: Vector3, axes: Basis, dye: Color) -> void:
	var target := piles()[site]
	var pad := Vector3(target.x,0,target.y)
	var socket := pad+axes*Vector3(2.41,0,-2.14 if site==1 else -2.30)
	_box(socket+axes.z*0.18-Vector3.UP*0.09,Vector3(0.91,0.14,0.80),FRAME,axes)
	for side: int in [-1,1]:
		var foot := socket+axes.x*side*0.32
		_beam(foot-axes.z*0.13-Vector3.UP*0.14,foot+axes.z*0.57-Vector3.UP*0.37,0.08,GOLD)
		# Bearing and engraved name plate share two wall straps. Keep the
		# forward face of each behind the rotating planets and signal ticks.
		var pin := centre+axes.x*side*1.19
		_box(pin+axes*Vector3(0,1.19,-0.095),Vector3(0.105,1.32,0.12),FRAME,axes)
		for level: float in [0.51,1.82]:
			var peg := pin+Vector3.UP*level
			_box(peg-axes.z*0.515,Vector3(0.115,0.12,1.0),FRAME,axes)
			_box(peg-axes.z*0.20,Vector3(0.161,0.156,0.07),GOLD,axes)
	# A stepped enamel pier and brass equatorial bearing.
	_lathe(socket,Vector3.UP,[
		Vector2(-0.04,0.38),Vector2(0.07,0.38),Vector2(0.11,0.29),Vector2(0.14,0.29),
		Vector2(0.19,0.20),Vector2(0.86,0.135),Vector2(0.91,0.21),Vector2(0.98,0.21),
		Vector2(1.02,0.13),Vector2(1.02,0.0)],
		[INK,GOLD,dye,GOLD,FRAME,GOLD,INK,GOLD,MILK])
	for side: int in [-1,1]:
		_beam(socket+axes*Vector3(side*0.16,0.14,0.105),socket+axes*Vector3(side*0.11,0.91,0.073),0.036,GOLD)
	var hub := socket+Vector3.UP*1.45
	if site==1:
		_solar_dial(hub,axes)
	else:
		var look := (axes*Vector3(-0.79,0.47,0.39)).normalized()
		var axle := look.cross(Vector3.UP).normalized()
		var width := 0.19 if site==0 else 0.36
		for side: int in [-1,1]:
			var bearing := hub+axle*side*width
			_beam(socket+Vector3.UP*0.98,bearing,0.084,GOLD)
			_beam(bearing,bearing-axle*side*0.12,0.098,FRAME)
		if site==0:
			_glass(hub,look,1.0,dye)
		else:
			for side: int in [-1,1]:
				_glass(hub+axle*0.18*side,look,0.74,IRIS if side<0 else CORAL)
	_index(pad,site)

# A single colour per turned section keeps the bright brass edges legible.
func _lathe(at: Vector3, axis: Vector3, profile: Array, paint: Array) -> void:
	var n := 8 if _low else 12
	var across := axis.cross(Vector3.UP if absf(axis.y)<0.95 else Vector3.RIGHT).normalized()
	for i in n:
		var a := across.rotated(axis,TAU*i/n)
		var b := across.rotated(axis,TAU*(i+1)/n)
		for j in paint.size():
			var p: Vector2 = profile[j]
			var q: Vector2 = profile[j+1]
			var foot := at+axis*p.x
			var tip := at+axis*q.x
			_face(foot+a*p.y,foot+b*p.y,tip+b*q.y,tip+a*q.y,paint[j])

func _glass(at: Vector3, look: Vector3, size: float, dye: Color) -> void:
	# Black eyecup, focusing tube, pearl enamel, flared lens hood, inset glass.
	var profile := [Vector2(-0.59,0),Vector2(-0.59,0.085),Vector2(-0.50,0.085),
		Vector2(-0.50,0.06),Vector2(-0.36,0.06),Vector2(-0.31,0.14),Vector2(-0.23,0.14),
		Vector2(-0.21,0.125),Vector2(0.23,0.15),Vector2(0.23,0.17),Vector2(0.29,0.17),
		Vector2(0.42,0.20),Vector2(0.55,0.20),Vector2(0.55,0.15),Vector2(0.51,0.15),
		Vector2(0.53,0.094),Vector2(0.54,0)]
	for i in profile.size():
		profile[i] *= size
	_lathe(at,look,profile,[FRAME,INK,FRAME,GOLD,FRAME,GOLD,INK,MILK,FRAME,GOLD,dye,GOLD,MILK,INK,dye,FRAME])

func _solar_dial(hub: Vector3, axes: Basis) -> void:
	# Point the astrolabe towards the approaching player. The diagonal
	# alidade crosses an open annulus and registers against a solar disc.
	var dial := axes*Basis(Vector3.UP,-0.49)
	_lathe(hub,dial.z,[Vector2(-0.044,0.35),Vector2(-0.044,0.46),Vector2(0.034,0.46),
		Vector2(0.053,0.44),Vector2(0.053,0.35),Vector2(-0.044,0.35)],[GOLD,FRAME,MILK,GOLD,INK])
	for i in 12:
		var r := dial*Basis(Vector3.BACK,TAU*i/12)
		_box(hub+r*Vector3(0,0.395,0.059),Vector3(0.028,0.072 if i%3==0 else 0.045,0.016),INK,r)
	_box(hub,Vector3(0.79,0.052,0.042),GOLD,dial)
	var arm := dial*Basis(Vector3.BACK,0.59)
	_box(hub+arm.z*0.085,Vector3(0.055,1.05,0.046),MILK,arm)
	_lathe(hub,dial.z,[Vector2(-0.09,0),Vector2(-0.06,0.16),Vector2(0.11,0.16),
		Vector2(0.13,0.13),Vector2(0.13,0)],[CORAL,GOLD,MILK,CORAL])
	for side: int in [-1,1]:
		_box(hub+arm*Vector3(0,side*0.50,0.085),Vector3(0.10,0.095,0.074),CORAL,arm)

func _index(pad: Vector3, site: int) -> void:
	# Inlaid I / II / III. Leave the live star (r <= .72) and every
	# progress detent (r >= 1.0225) unchanged, even on a freshly swept deck.
	var n := 6 if _low else 10
	for pole in 4:
		var corner := Basis(Vector3.UP,pole*PI/2)
		for i in n:
			var a := corner*Vector3.RIGHT.rotated(Vector3.UP,lerpf(0.14,PI/2-0.14,float(i)/n))
			var b := corner*Vector3.RIGHT.rotated(Vector3.UP,lerpf(0.14,PI/2-0.14,float(i+1)/n))
			var floor_at := pad+Vector3.UP*0.003
			_face(floor_at+a*0.853,floor_at+a*0.889,floor_at+b*0.889,floor_at+b*0.853,GOLD)
		var mark := pad+corner.x*0.87
		_inlay(mark+Vector3.UP*0.003,corner,0.085,0.108,INK)
		for i in site+1:
			_inlay(mark+corner*Vector3(0,0.005,(i-site*0.5)*0.057),corner,0.0575,0.0135,GOLD)

func _inlay(at: Vector3, axes: Basis, half_length: float, half_width: float, dye: Color) -> void:
	var u := axes.x*half_length
	var v := axes.z*half_width
	_face(at-u+v,at+u+v,at+u-v,at-u-v,dye)

func _instrument(site: int, centre: Vector3, axes: Basis, dye: Color) -> void:
	var hall := _batch
	_begin()
	match site:
		0:
			for i in 3:
				_ring(Vector3.ZERO,0.80+0.07*i,0.045,MILK if i==1 else CYAN)
		1:
			_ring(Vector3.ZERO,0.53,0.033,MILK,Basis(Vector3.RIGHT,PI/2))
			for i in 24:
				var a := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/24)*0.53
				var b := Vector3.RIGHT.rotated(Vector3.BACK,TAU*(i+1)/24)*0.53
				_face(Vector3.ZERO,a,a.lerp(b,0.5),b,INK)
		2:
			_orb(Vector3(-0.43,0.17,0),0.48,[IRIS,MILK,IRIS])
			_orb(Vector3(0.61,-0.28,0),0.30,[CORAL,GOLD,MILK])
			for i in 5:
				_orb(Vector3(0.04+0.08*i,0.04-0.065*i,0.08),0.029,[CYAN])
	_mechanisms[site] = _mount(["IceBelt","EclipseDisc","TwinStars"][site])
	_mechanisms[site].position = centre
	_begin()
	var p := piles()[site]
	var pad := Vector3(p.x,0.012,p.y)
	for i in 12:
		_batch.set_uv(Vector2((i+1)/12.0,0.0))
		var turn := i*TAU/12
		var dial := axes*Basis(Vector3.BACK,-turn)
		var floor_turn := Basis(Vector3.UP,-turn)
		_box(centre+dial.y*1.385,Vector3(0.46,0.065,0.038),dye,dial)
		_box(pad+floor_turn*Vector3.FORWARD*1.06,Vector3(0.38,0.013,0.075),dye,floor_turn)
	# A compass rose in the swept centre repeats the signal even while
	# the player is looking down into the nozzle.
	_batch.set_uv(Vector2.ONE)
	for i in 8:
		var spoke := Basis(Vector3.UP,i*TAU/8)
		var long_ray := i%2==0
		var tip := pad+spoke.x*(0.72 if long_ray else 0.46)
		var root_point := pad+spoke.x*0.09
		var mid := pad+spoke.x*0.22
		_face(root_point,mid+spoke.z*0.072,tip,mid-spoke.z*0.072,MILK if long_ray else dye)
	var signal_mesh := _mount("LabSignal%d"%site)
	var paint := ShaderMaterial.new()
	paint.shader = _signal_shader
	signal_mesh.material_override = paint
	_signals[site] = paint
	_batch = hall
	_pose_lab(site,0.0)

func _label(text: String, at: Vector3, axes: Basis, colour: Color) -> Label3D:
	var plaque := Label3D.new()
	plaque.position = at
	plaque.basis = axes
	plaque.text = text
	plaque.font_size = 64
	plaque.pixel_size = 0.0043
	plaque.modulate = colour
	plaque.outline_size = 5
	plaque.outline_modulate = INK
	add_child(plaque)
	return plaque

# Static parts of all three galleries share one draw. Each moving assembly
# has its own baked mesh so a tick changes transforms only.
func _begin() -> void:
	_batch = SurfaceTool.new()
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)

func _mount(label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _batch.commit()
	node.material_override = _finish
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_batch = null
	return node

func _face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,ink: Color) -> void:
	var outward := (c-a).cross(d-b).normalized()
	_batch.set_normal(outward)
	_batch.set_color(ink)
	for point: Vector3 in [a,c,b,a,d,c]:
		_batch.add_vertex(point)

func _box(at: Vector3, size: Vector3, ink: Color, axes := Basis.IDENTITY) -> void:
	var x := axes.x*size.x*0.5
	var y := axes.y*size.y*0.5
	var z := axes.z*size.z*0.5
	for side: int in [-1,1]:
		var p := at+side*z
		var u := x*side
		_face(p-u-y,p+u-y,p+u+y,p-u+y,ink)
		p = at+side*x
		u = y*side
		_face(p-u-z,p+u-z,p+u+z,p-u+z,ink)
		p = at+side*y
		u = z*side
		_face(p-u-x,p+u-x,p+u+x,p-u+x,ink)

func _beam(a: Vector3,b: Vector3,width: float,ink: Color) -> void:
	var offset := b-a
	var up := Vector3.RIGHT if absf(offset.normalized().y)>0.95 else Vector3.UP
	_box((a+b)*0.5,Vector3(width,width,offset.length()+width*0.08),ink,Basis.looking_at(offset,up))

func _ring(at: Vector3,radius: float,width: float,ink: Color,axes := Basis.IDENTITY) -> void:
	var n := 24 if _low else 40
	for i in n:
		var a := TAU*i/n
		var b := TAU*(i+1)/n
		_beam(at+axes*Vector3(cos(a),0,sin(a))*radius,at+axes*Vector3(cos(b),0,sin(b))*radius,width,ink)

func _orb(at: Vector3,radius: float,dyes: Array) -> void:
	var n := 12 if _low else 20
	var rows := 8 if _low else 12
	for row in rows:
		var a := PI*(float(row)/rows-0.5)
		var b := PI*(float(row+1)/rows-0.5)
		var tint: Color = dyes[row*dyes.size()/rows]
		for i in n:
			var s := Vector3.RIGHT.rotated(Vector3.DOWN,TAU*i/n)
			var e := Vector3.RIGHT.rotated(Vector3.DOWN,TAU*(i+1)/n)
			var start := at+Vector3.UP*sin(a)*radius
			var end := at+Vector3.UP*sin(b)*radius
			_face(start+s*cos(a)*radius,end+s*cos(b)*radius,end+e*cos(b)*radius,start+e*cos(a)*radius,tint)
