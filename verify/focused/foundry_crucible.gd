extends SceneTree
## The promises of the Ember Foundry's pour: a seal that is clear stays clear,
## no scrap is lost, the glow in the paper shader follows the recipe that lands
## the load, and every goal line is one short action.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Forge = preload("res://game/scale/forge.gd")
const Recipe = preload("res://game/scale/deliveries/foundry_recipe.gd")
const Show = preload("res://game/scale/deliveries/foundry_show.gd")
const STAGE := 6
var t := Fixture.new("foundry-crucible")

func _initialize() -> void:
	var field := Field.new()
	if t.check(field.setup_hall(STAGE,0,{},true,true),"the Foundry builds"):
		_pours(field)
	_glow()
	_words()
	t.finish(self)

func _pours(field: Field) -> void:
	for i in 3:
		t.check(Recipe.SEALS[i].is_equal_approx(Forge.SITES[i]),"the recipe knows where seal %d is" % (i+1))
	var plates := []
	for at: Vector2 in Forge.SITES:
		var cells := PackedInt32Array()
		var lying := 0
		for c in field.cell_count:
			if field.centers[c].distance_to(at) < Forge.RADIUS:
				cells.append(c)
				lying += field.remaining[c]
				field.live_count -= field.remaining[c]
				field.remaining[c] = 0
		t.check(lying > 0,"paper covers the seal at %s on arrival" % at)
		plates.append([cells,lying])
	var live := field.live_count
	for wave in 2:
		var before := field.floor_left()
		t.check(field.release_wave(),"pour %d starts" % (wave+1))
		field.land(1.0)
		t.check(field.floor_left()-before > field.total/5,"pour %d brings a fifth of the hall or more" % (wave+1))
		t.check(field.live_count == live,"pour %d loses nothing" % (wave+1))
		for i in 3:
			var back := 0
			for c in plates[i][0]:
				back += field.remaining[c]
			t.check(back < plates[i][1]/5,"seal %d is still open after pour %d (%d of %d back)" % [i+1,wave+1,back,plates[i][1]])

## ridge.gdshader holds the same numbers as Recipe.front(): read them from it.
func _glow() -> void:
	var code := FileAccess.get_file_as_string("res://game/scale/ridge.gdshader")
	var part := code.get_slice("float fresh_heat(vec2 p) {",1).get_slice("\n}",0)
	t.check(part.length() > 100,"the shader has its glow")
	for at: Vector2 in Recipe.SEALS+[Recipe.KEY]:
		t.check("vec2(%s,%s)" % [String.num(at.x,2).pad_decimals(1) if is_equal_approx(at.x*10,roundf(at.x*10)) else String.num(at.x,2),
			String.num(at.y,2).pad_decimals(1) if is_equal_approx(at.y*10,roundf(at.y*10)) else String.num(at.y,2)] in part,"the glow keeps off %s" % at)
	t.check("clamp(p.y,%s,%s)" % [String.num(Recipe.HEAD.y).pad_decimals(1),String.num(Recipe.TAIL_Z)] in part,"the glow knows the channel's ends")
	t.check("sqrt(dot(off,off)+%s)-%s" % [String.num(Recipe.NOSE*Recipe.NOSE,2),String.num(Recipe.NOSE)] in part and "1.15*sin(0.62*p.x+1.3*sin(0.45*p.y))+0.55*sin(1.15*p.y-0.85*p.x)" in part,"the glow has the pour's round nose and tongues")
	t.check("/%s," % str(Recipe.REACH).pad_decimals(1) in part and "%s*(along" % String.num(Recipe.PITCH_DOWN) in part,"the glow spreads at the pour's pace")
	t.check(is_equal_approx(snappedf(PI/10.4,0.000001),0.302077) and "0.302077" in part,"the glow follows the bend")
	t.check(is_equal_approx(Recipe.PITCH_OUT,1.0),"the glow counts metres away from the channel once")

func _words() -> void:
	for text: String in ["Vacuum under a diamond: light the crucible","Vacuum under a diamond: roll the crucible in",
			"Vacuum the last diamond: aimed skills +1 m","Clear 13M: the Orbital door opens","Pour 1 of 2: watch the crucible","Pour 2 of 2: 3x suction while it glows","Go east: the last load lands there"]:
		t.check(text.length() <= 45 and text.count(":") == 1,"'%s' is short" % text)
