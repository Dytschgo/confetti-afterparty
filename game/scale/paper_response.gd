extends MeshInstance3D
## One short-lived strip of geometry per active room. A splash, fracture
## or relay can only begin after a real intake. No cosmetic paper IDs.
const Pull = preload("res://game/scale/material_pull.gd")
const Finish = Pull.Finish
var _surface := ImmediateMesh.new()
var _eye: Camera3D
var _kind := Finish.PLAIN
var _age := 0.0
var _life := 0.0
var _seed := 0.0
var _point := Vector3.ZERO
var _trail := PackedVector3Array()
var _tints := PackedColorArray()
var _mouth := Vector3.ZERO
var _quiet := false
var _low := false

func setup(camera: Camera3D, low: bool) -> void:
	name = "PaperContact"
	mesh = _surface
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	_eye = camera
	_low = low
	hide()

func strike(pull: Pull) -> void:
	var tag := pull.kind
	if tag==Finish.PLAIN or not pull.origin.is_finite():
		return
	if Finish.stuck(tag):
		if not pull.released:
			return
	elif tag in [Finish.ARC,Finish.DRAFT]:
		if pull.paths.is_empty():
			return
	elif tag==Finish.GOLD:
		if not pull.started:
			return
	elif visible:
		return
	_kind = tag
	_age = 0.0
	_life = 0.36 if tag!=Finish.ARC else 0.30
	_point = pull.origin
	_seed = float(pull.field.pulse%91)
	_trail = pull.paths.duplicate()
	_tints.clear()
	for endpoint in _trail:
		var finish := pull.field.finish_at(endpoint)
		_tints.append(Finish.INK[tag if finish==Finish.PLAIN else finish])
	show()

func advance(delta: float, mouth: Vector3, calm: bool, pull: Pull) -> void:
	if not calm and pull.straining and pull.kind==Finish.FROST and pull.field.finish_at(pull.origin)==Finish.FROST:
		_cracks(pull)
		return
	if not visible:
		return
	_mouth = mouth
	_quiet = calm
	_age += delta
	_surface.clear_surfaces()
	if _age>=_life:
		hide()
		return
	var t := _age/_life
	var right := _eye.global_basis.x
	var up := _eye.global_basis.y
	_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var tint: Color = Finish.INK[_kind]
	if _kind==Finish.ARC or _kind==Finish.DRAFT:
		var from := _point
		for i in _trail.size():
			var to := _trail[i]
			var v := clampf(t*(1.0+0.22*i)-0.22*i,0.0,1.0)
			if v>0.0:
				_bridge(from,to,right,up,v,tint,_tints[i])
			tint = _tints[i]
			from = to
	else:
		_spray(right,up,t,tint)
	_surface.surface_end()

func _cracks(pull: Pull) -> void:
	# Branches follow the remaining surface. Stop at the first open cell
	# so they never hang across a cleared channel or a different finish.
	_life = 0.0
	show()
	_surface.clear_surfaces()
	_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := Vector2(pull.origin.x,pull.origin.z)
	var root := Vector3(centre.x,pull.field.height(centre)+0.048,centre.y)
	var reach := (0.22+0.82*pull.pressure())*minf(1.05,pull.radius)
	var eye := _eye.global_basis.z
	var blue := Color("17598c")
	var white := Color("edffff")
	_diamond(root,_eye.global_basis.x*0.03,_eye.global_basis.y*0.04,blue,white)
	for i in 6:
		var along := Vector2.RIGHT.rotated(i*TAU/6.0+0.24*sin(i*8.0))
		var last := root
		for j in range(1,6):
			var jog := 0.12*sin(i*6.6+j*2.5)
			var at := centre+reach*(along*(0.2*j)+along.orthogonal()*jog)
			var q := Vector3(at.x,pull.field.height(at)+0.048,at.y)
			if pull.field.finish_at(q)!=Finish.FROST or absf(last.y-q.y)>0.16:
				break
			var side := eye.cross(q-last).normalized()*(0.022-0.002*j)
			_strip(last,q,side,blue)
			var lip := side*0.40+eye*0.004
			_strip(last+lip,q+lip,side*0.32,white)
			last = q
	_surface.surface_end()

func _bridge(start: Vector3, end: Vector3, right: Vector3, up: Vector3, t: float, color: Color, next: Color) -> void:
	var arc := _kind==Finish.ARC
	var steps := 10 if _low else 17
	var fade := 1.0-smoothstep(0.45,1.0,t)
	var thickness := (0.023 if arc else 0.012)*fade
	var last := start+Vector3.UP*0.052
	for i in range(1,steps+1):
		var f := float(i)/steps
		var jitter := sin(i*17.3+_seed)*sin(i*1.71) if arc and not _quiet else 0.0
		var q := start.lerp(end,f)+Vector3.UP*0.052
		q += (Vector3.UP*(0.33 if arc else 0.16)+(up*0.18+right*0.12)*jitter)*sin(PI*f)
		var side := _eye.global_basis.z.cross(q-last).normalized()*thickness
		var ink := color.lerp(next,smoothstep(0.1,0.88,f))
		_strip(last,q,side*1.36,ink*0.28)
		var fore := _eye.global_basis.z*0.003
		_strip(last+fore,q+fore,side*0.92,ink)
		_strip(last+fore*2.0,q+fore*2.0,side*0.38,Color(1.5,1.46,1.26))
		last = q
	_diamond(last,right*0.09*fade,up*0.15*fade,Color.WHITE,next)

func _spray(right: Vector3, up: Vector3, t: float, color: Color) -> void:
	var water := _kind in [Finish.DAMP,Finish.TIDE]
	var n := 6 if _low or _quiet else (14 if water else 13)
	var motion := 0.32 if _quiet else 1.0
	var scale := (1.0-smoothstep(0.55 if water else 0.32,1.0,t))*minf(1.0,t*14.0)
	for i in n:
		var a := i*2.39996+_seed
		var fan := Vector3(sin(a),0,cos(a))
		var fraction := float((i*13+3)%19)/19.0
		var side := (0.12+fraction*0.30)*scale
		var v := fan*(0.48+fraction*0.96)+Vector3.UP*(1.66+1.84*fraction)
		var q := _point+fan*(0.12+fraction*0.23)+Vector3.UP*0.026
		var age := 0.16 if _quiet else _age
		q += motion*(v*age-Vector3.UP*(4.9*age*age))
		if water:
			# Outer droplets fall back. The inner spray follows the wet
			# sheet through the hose, even when the cleaner turns.
			var flank := (1.0 if i%2 else -1.0)*(0.29+fraction*0.58)
			q += (right*flank+Vector3.UP*(0.11+fraction*0.13))*motion
			if not _quiet and i%3:
				q = q.lerp(_mouth,smoothstep(0.20+0.22*fraction,0.99,t))
			var tilt := flank*(0.54-t)
			_bead(q,(right-up*tilt)*side*0.116,(up+right*tilt)*side*0.16,color)
		elif _kind==Finish.FROST:
			var axis := right*sin(a)+up*cos(a)
			_diamond(q,axis*side*0.08,(up*sin(a)-right*cos(a))*side*0.26,Color("b3f9ff"),Color("468edc"))
		else:
			_diamond(q,right*side*0.047,up*side*0.19,Color.WHITE,color)
			_diamond(q,right*side*0.14,up*side*0.04,color,Color.WHITE)

func _bead(p: Vector3, x: Vector3, y: Vector3, tint: Color) -> void:
	# A dark rim and a glint keep the spray readable over pale blue dye.
	var edge := PackedVector3Array([p+y*1.46,p+x*0.91+y*0.06,p+x*0.88-y*0.46,
		p+x*0.53-y*0.78,p-x*0.53-y*0.78,p-x*0.88-y*0.46,p-x*0.91+y*0.06])
	for i in edge.size():
		_surface.surface_set_color(tint)
		_surface.surface_add_vertex(p)
		_surface.surface_set_color(Color("064477"))
		_surface.surface_add_vertex(edge[i])
		_surface.surface_add_vertex(edge[(i+1)%edge.size()])
	_diamond(p+y*0.22-x*0.24+_eye.global_basis.z*0.004,x*0.30,y*0.28,Color.WHITE,Color.WHITE)

func _strip(a: Vector3, b: Vector3, s: Vector3, tint: Color) -> void:
	_surface.surface_set_color(tint)
	for v in [a-s,a+s,b+s,b+s,b-s,a-s]:
		_surface.surface_add_vertex(v)

func _diamond(p: Vector3, x: Vector3, y: Vector3, c: Color, shade: Color) -> void:
	_surface.surface_set_color(c)
	_surface.surface_add_vertex(p-x)
	_surface.surface_add_vertex(p+y)
	_surface.surface_add_vertex(p+x)
	_surface.surface_set_color(shade)
	_surface.surface_add_vertex(p+x)
	_surface.surface_add_vertex(p-y)
	_surface.surface_add_vertex(p-x)
