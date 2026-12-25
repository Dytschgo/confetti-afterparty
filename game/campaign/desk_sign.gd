extends RefCounted
## Sets the heading over the reception desk on its brass-edged plate.
const Kit = preload("res://ui/ui_theme.gd")
const Joinery = preload("res://game/campaign/passage_door_mesh.gd")
const FINISH = preload("res://game/campaign/passage_door.gdshader")
const WIDTH := 2.78
const HEIGHT := 0.38


static func dress(sign: Label3D) -> void:
	sign.font = Kit.font(700,true,2)
	sign.font_size = 100
	sign.outline_size = 0
	sign.double_sided = false
	sign.modulate = Color("fff0c7")
	var pixels := sign.font.get_string_size(sign.text,HORIZONTAL_ALIGNMENT_LEFT,-1,sign.font_size).x
	sign.pixel_size = minf(HEIGHT/sign.font_size,WIDTH/maxf(1,pixels))
	var plate := MeshInstance3D.new()
	var coat := ShaderMaterial.new()
	coat.shader = FINISH
	plate.name = "ReceptionPlate"
	plate.position = Vector3(0,0,-0.139)
	plate.mesh = Joinery.new().reception_plate(false)
	plate.material_override = coat
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign.add_child(plate)
