extends MeshInstance3D
## One transient surface per automatic cast. The receipt and these marks use
## only points where paper actually entered the bag.
const COLORS := {"shock":Color("61e6ff"),"find":Color("89ffcb"),"supernova":Color("ff9d55"),"disco_ball":Color("f680ff")}
const LIFE := 0.52
var _surface := ImmediateMesh.new()
var _ink := StandardMaterial3D.new()
var _id: String
var _points: Array[Vector3]
var _radius: float
var _age := 0.0
var _still := false
var _tempered := false

func play(host: Node3D, hit: Dictionary, reduced: bool, receipt, gain: int, sound, tempered := false) -> void:
	if receipt:
		receipt.reduced = reduced
		receipt.show_cast(hit.taken,gain,hit.name)
	if sound and hit.id != "find":
		if hit.id == "shock":
			sound.shockwave()
		else:
			sound.play_skill_sfx("prism_ricochet" if hit.id == "disco_ball" else "solar_guillotine",1)
	_id = hit.id
	_tempered = tempered and _id == "shock"
	_points = hit.points
	_radius = hit.radius
	_still = reduced
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ink.vertex_color_use_as_albedo = true
	_ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _surface
	host.add_child(self)
	_paint()

func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFE:
		queue_free()
		return
	if not _still:
		_paint()

func _paint() -> void:
	var time := 0.48 if _still else _age/LIFE
	var color: Color = Color("ffce59") if _tempered else COLORS[_id]
	var hub := Vector3.ZERO
	for p in _points:
		hub += p
	hub = hub/_points.size()+Vector3.UP*2.8
	_surface.clear_surfaces()
	_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_ink)
	if _id == "disco_ball":
		_mirrors(hub,time)
	for i in _points.size():
		var center := _points[i]+Vector3.UP*0.13
		var phase := (time-i*0.14)/(1.0-i*0.14) if _id=="supernova" else time
		if phase < 0.0:
			continue
		var reach := _radius*(1.0-0.92*pow(1.0-phase,3.0))
		if _id == "disco_ball":
			color = Color.from_hsv(fposmod(0.86+0.21*i,1.0),0.62,1)
			_beam(hub,center,color,phase)
		elif _id == "supernova" and i:
			_beam(_points[i-1]+Vector3.UP*0.15,center,color,phase)
		var alpha := 0.82*(1.0-smoothstep(0.32,1.0,phase))
		var step := TAU/32.0
		for k in 32:
			var a := Vector3.RIGHT.rotated(Vector3.UP,step*k)
			var b := Vector3.RIGHT.rotated(Vector3.UP,step*(k+1))
			var inner := maxf(0.03,reach-0.11)
			_quad(center+a*reach,center+b*reach,center+b*inner,center+a*inner,Color(color,alpha))
	_surface.surface_end()

# A small, faceted source for the beams. Reuse the same surface and keep
# its angle and brightness constant on reduced motion.
func _mirrors(hub: Vector3, phase: float) -> void:
	var alpha := 0.95*(1.0-smoothstep(0.40,1.0,phase))
	var size := 0.22
	for band in 6:
		var a := Vector3.RIGHT.rotated(Vector3.FORWARD,(band-3)*PI/6.0)*size
		var b := Vector3.RIGHT.rotated(Vector3.FORWARD,(band-2)*PI/6.0)*size
		for tile in 12:
			var angle := tile*TAU/12.0+phase*0.85
			var next := angle+TAU/12.0
			var gleam := 0.5+0.5*cos(3.0*angle+band*2.2)
			var tint := Color.from_hsv(fposmod(0.54+band*0.07+0.04*tile,1.0),0.58-0.5*gleam,0.5+0.5*gleam,alpha)
			_quad(hub+a.rotated(Vector3.UP,angle),hub+a.rotated(Vector3.UP,next),
					hub+b.rotated(Vector3.UP,next),hub+b.rotated(Vector3.UP,angle),tint)

func _beam(from: Vector3, to: Vector3, color: Color, phase: float) -> void:
	var normal := from.direction_to(to).cross(Vector3.FORWARD).normalized()*0.035
	_quad(from-normal,from+normal,to+normal,to-normal,Color(color,0.75*(1.0-phase)))

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_surface.surface_set_color(color)
	for p: Vector3 in [a,b,c,a,c,d]:
		_surface.surface_add_vertex(p)
