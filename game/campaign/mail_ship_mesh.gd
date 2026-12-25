extends RefCounted
## Local +X is the bow. The cutter, dock bollard and parcel are sculpted by
## scripts/blender/campaign_props_rebuild.py, one vertex-painted surface per
## moving part. The paint is sRGB and shares the pneumatic post's colours.
const Mould = preload("res://game/scale/maps/mould.gd")
const INK := Color("102f44")
const BLUE := Color("126488")
const RED := Color("fa563a")
const GOLD := Color("ffb342")
const CREAM := Color("fff2cd")
const GLASS := Color("68e4eb")
const PAPER := [RED, Color("ff69af"), GOLD, GLASS, Color("9990ff"), CREAM]
const MODEL := preload("res://assets/props/rebuild/campaign_mail_ship.glb")

var _surface := SurfaceTool.new()

func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func _finish() -> ArrayMesh:
	_surface.index()
	var mesh := _surface.commit()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return mesh

func _triangle(a: Vector3, b: Vector3, c: Vector3, paint: Color) -> void:
	_surface.set_normal((b-a).cross(c-a).normalized())
	_surface.set_color(paint)
	_surface.add_vertex(a)
	_surface.add_vertex(c)
	_surface.add_vertex(b)

# Copy one sculpted part out of the imported scene, so the caller keeps a
# plain ArrayMesh for its own material and multimesh.
func _sculpt(part: String) -> ArrayMesh:
	var scene := MODEL.instantiate()
	var source := (scene.find_child(part,true,false) as MeshInstance3D).mesh
	var copy := SurfaceTool.new()
	for surface in source.get_surface_count():
		copy.append_from(Mould.of(source),surface,Transform3D.IDENTITY)
	scene.free()
	return copy.commit()

func cutter() -> ArrayMesh:
	return _sculpt("Cutter")

func parcel() -> ArrayMesh:
	# White enamel takes the per-instance paper colour. The dark ties remain.
	return _sculpt("Parcel")

func bollard() -> ArrayMesh:
	return _sculpt("Bollard")

func pop() -> ArrayMesh:
	# A scalloped comic insert, in the world facing the terminal.
	for layer: Array in [[1.0,INK],[0.93,GOLD],[0.78,CREAM]]:
		var center := Vector3.BACK*(1.0-float(layer[0]))
		var ring := PackedVector3Array()
		for i in 32:
			var radius: float = layer[0]*(0.56 if i%2 else 0.91+0.09*sin(i*7.0))
			var angle := TAU*i/32.0
			ring.append(center+Vector3(5.6*cos(angle),4.5*sin(angle),0)*radius)
		for i in ring.size():
			_triangle(center,ring[i-1],ring[i],layer[1])
	return _finish()
