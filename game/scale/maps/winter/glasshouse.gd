extends RefCounted
## A long iron nave, two crossing barrel roofs and a taller glazed apse.
## The side and north lights stop at the openings into the other vaults.
const Craft = preload("res://game/scale/maps/winter/craft.gd")
const Nursery = preload("res://game/scale/maps/winter/nursery.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const GLASS := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	float rim = 1.0 - abs(dot(NORMAL,VIEW));
	vec3 tint = OUTPUT_IS_SRGB ? vec3(0.68,0.90,1.0) : vec3(0.43,0.79,1.0);
	ALBEDO = tint;
	ALPHA = 0.038 + 0.105 * rim * rim;
}
"""
var _c: Craft
var _glass: Craft
var _g: Nursery
var _columns := {}

func build(parent: Node3D, craft: Craft, garden: Nursery, boundary: PackedVector2Array) -> void:
	_c = craft
	_g = garden
	_glass = Craft.new(craft.low,Craft.paint(GLASS))
	_pier(boundary)
	_c.attach(parent,"GardenQuays")
	var ribs := [-11.16,-7.72,-4.22,-0.50,3.22,7.25,11.16]
	_vault(Y*6.50,X,Z,12.68,7.18,ribs,24)
	_end(Vector3(0,6.50,11.16),X,12.68,7.18,24)
	_end(Vector3(0,6.50,-11.16),X,12.68,7.18,24,true)
	for side: float in [-1,1]:
		var base := X*side*12.68
		_wall(base,Z,[-11.16,-7.72,-4.22],6.50)
		_wall(base,Z,[3.22,7.25,11.16],6.50)
		# The central truss lands on a transfer beam above the open crossing.
		_c.beam(base-4.22*Z+6.50*Y,base+3.22*Z+6.50*Y,0.26,Craft.DEEP,0.34)
		_c.beam(base-4.22*Z+6.33*Y,base+3.22*Z+6.33*Y,0.28,Craft.GOLD,0.045)
		_c.eaves.append_array([base-4.22*Z+6.31*Y,base+3.22*Z+6.31*Y])
		_g.globe(base-side*X*0.25-Z*0.50+Y*5.72,1.35)
		_c.beam(base-Z*0.50+6.46*Y,base-side*X*0.25-Z*0.50+6.05*Y,0.052,Craft.GOLD)
	_wall(Z*11.16,X,[-12.68,-9.28,-5.57,-1.86,1.86,5.57,9.28,12.68],6.50)
	_wall(-Z*11.16,X,[-12.68,-9.28,-5.57,-1.86,2.15],6.50)
	_wall(-Z*11.16,X,[11.49,12.68],6.50)
	_c.attach(parent,"PalmHouseTrusses")
	for side: float in [-1,1]:
		var end := 24.28 if side<0 else 23.19
		var cuts := [12.68,15.45,18.50,21.25,end]
		var center := Vector3(0,4.52,-0.50)
		_vault(center,Z,X*side,3.72,1.98,cuts,12)
		_spandrel(center+X*side*12.68)
		_end(center+X*side*end,Z,3.72,1.98,12)
		for z: float in [-4.22,3.22]:
			_wall(Z*z,X*side,cuts,4.52)
		_wall(X*side*end,Z,[-4.22,-2.36,-0.50,1.36,3.22],4.52)
		_c.attach(parent,"MarketRoof" if side<0 else "OrangeryRoof")
	var cross := Vector3(6.82,5.64,0)
	var bays := [11.16,13.64,15.93,18.22]
	_vault(cross,X,-Z,4.67,4.15,bays,16)
	_end(cross-Z*18.22,X,4.67,4.15,16)
	_wall(X*2.15,-Z,bays,5.64)
	_wall(X*11.49,-Z,bays,5.64)
	_wall(-Z*18.22,X,[2.15,4.48,6.82,9.16,11.49],5.64)
	_c.attach(parent,"GlacierApse")
	_glass.attach(parent,"IceBlueGlazing")
	_reveals()
	_sign(parent,"Clockflower Market",Vector3(-12.68,4.32,-0.50),X,6.34)
	_sign(parent,"Citrus Walk",Vector3(12.68,4.32,-0.50),-X,6.34)
	# Under the end of the viaduct and clear of its icicles, where the walk to
	# the lookout begins.
	_sign(parent,"Glacier Lookout",Vector3(2.50,3.66,-10.20),Z,4.92)
	_c.attach(parent,"WinterFanlights")

func _pier(loop: PackedVector2Array) -> void:
	# No rail crosses the working thresholds. Dress the two unused bays,
	# and continue the tile underneath all the existing door and desk feet.
	for side: float in [-1,1]:
		var a := -10.10
		var b := 10.10 if side>0 else 2.30
		var at := Vector3((a+b)*0.5,-0.012,side*10.66)
		_c.box(at-Y*0.145,Vector3(b-a,0.29,1.12),Color("758b92"))
		_c.beam(X*a+Z*side*10.15,X*b+Z*side*10.15,0.045,Craft.GOLD,0.015)
		var center := side*3.71*X+side*10.62*Z
		_c.box(center+0.32*Y,Vector3(3.32,0.66,0.79),Craft.JADE)
		_c.box(center+0.674*Y,Vector3(3.39,0.075,0.84),Craft.GOLD)
		for j in 9:
			var plant := center+X*(j-4)*0.338+Y*0.71
			_g.leaves(plant,0.59,j*1.24)
			_g.flower(plant+Y*(0.39+sin(j*2.1)*0.08)-side*Z*0.21,0.143,
				-side*Z+Y*0.37,Nursery.SNOW if j%2==0 else Nursery.POPPY,j*1.48)
	# The perimeter runs clockwise on the floor plan. Offset the dado away
	# from the last paper cell so it never hides a projecting scrap. Both
	# offset lines meet at a mitred corner, so neighbouring rails share one
	# end point instead of crossing past the glazing corner.
	var corners := PackedVector3Array()
	for i in loop.size():
		var a := Craft.v(loop[i-1])
		var b := Craft.v(loop[i])
		var c := Craft.v(loop[(i+1)%loop.size()])
		var n0 := a.direction_to(b).cross(Y)
		var n1 := b.direction_to(c).cross(Y)
		corners.append(b-(n0+n1)*(0.050/maxf(1.0+n0.dot(n1),0.25)))
	for i in loop.size():
		var a := Craft.v(loop[i-1])
		var b := Craft.v(loop[i])
		var left := corners[i-1]
		var right := corners[i]
		_c.quad(a,b,b-Y*1.95,a-Y*1.95,Craft.INK)
		_c.beam(a-Y*0.21,b-Y*0.21,0.095,Craft.BRONZE,0.11)
		if is_equal_approx(a.z,b.z) and is_equal_approx(absf(a.z),10.12):
			continue
		var booth := is_equal_approx(absf(a.x),12.42) and is_equal_approx(a.x,b.x)
		if booth:
			# Only a foot moulding behind the upholstered back.
			_c.beam(left+Y*0.06,right+Y*0.06,0.12,Craft.DEEP,0.14)
			continue
		_c.beam(left+Y*0.078,right+Y*0.078,0.15,Craft.DEEP,0.18)
		_c.beam(left+Y*0.179,right+Y*0.179,0.16,Craft.GOLD,0.036)
		_c.beam(left+Y*0.64,right+Y*0.64,0.10,Craft.JADE,0.11)
		_c.beam(left+Y*0.72,right+Y*0.72,0.125,Craft.GOLD,0.054)
		var count := maxi(1,ceili(a.distance_to(b)/(0.84 if _c.low else 0.56)))
		for j in count:
			var p := left.lerp(right,float(j)/count)
			_c.beam(p+Y*0.13,p+Y*0.696,0.066,Craft.JADE)
			if not _c.low:
				var q := left.lerp(right,(j+1.0)/count)
				_c.beam(p+Y*0.39,(p+q)*0.5+Y*0.62,0.024,Craft.BRONZE)
				_c.beam((p+q)*0.5+Y*0.62,q+Y*0.39,0.024,Craft.BRONZE)
		_newel(left)
		if not _railed(loop,(i+1)%loop.size()):
			# The run stops at a threshold or booth: close it with its own post.
			_newel(right)
		if i%2==0 or a.z< -12.0:
			_g.light(left+Y*0.89,0.83)

func _railed(loop: PackedVector2Array, i: int) -> bool:
	var a := Craft.v(loop[i-1])
	var b := Craft.v(loop[i])
	if is_equal_approx(a.z,b.z) and is_equal_approx(absf(a.z),10.12):
		return false
	return not (is_equal_approx(absf(a.x),12.42) and is_equal_approx(a.x,b.x))

# Square newel with a gilt cap, wide enough to hide every mitred rail end.
func _newel(at: Vector3) -> void:
	_c.box(at+Y*0.45,Vector3(0.177,0.90,0.177),Craft.DEEP)
	_c.box(at+Y*0.85,Vector3(0.209,0.10,0.209),Craft.GOLD)

func _vault(origin: Vector3, x: Vector3, run: Vector3, radius: float, rise: float, bays: Array, steps: int) -> void:
	var a := origin-x*radius
	var start: float = bays.front()
	var stop: float = bays.back()
	for j in steps:
		var theta := PI*(j+1)/steps
		var b := origin-x*radius*cos(theta)+Y*rise*sin(theta)
		var inner := (-x*cos(theta)+Y*sin(theta))*0.125
		var p := a+run*start
		var q := a+run*stop
		var crown := j==steps/2
		_c.beam(p,q,0.18 if crown else 0.063,Craft.DEEP,0.17 if crown else 0.071)
		if crown:
			_c.beam(p-0.10*Y,q-0.10*Y,0.089,Craft.GOLD,0.033)
		_glass.quad(p,q,b+run*stop,b+run*start,Color.WHITE)
		for k in bays.size():
			var cut: float = bays[k]
			var from := a+run*cut
			var to := b+run*cut
			_c.beam(from,to,0.193,Craft.DEEP,0.225)
			_c.beam(from-inner,to-inner,0.049,Craft.GOLD,0.046)
			if j%4==0:
				_c.box(to,Vector3(0.246,0.246,0.246),Craft.BRONZE)
			if not _c.low and k>0:
				var previous: float = bays[k-1]
				var half := run*(cut-previous)*0.5
				_c.beam(from-half,to-half,0.038,Craft.JADE)
		a = b
	_c.beam(a+run*start,a+run*stop,0.15,Craft.DEEP)

func _end(at: Vector3, axis: Vector3, radius: float, rise: float, steps: int, apse := false) -> void:
	# Split on BOTH sets of rib joints. Each pane meets the straight chord
	# of the actual mesh, including the deep opening over the cliff path.
	var crown := PackedVector2Array()
	var opening := PackedVector2Array()
	var cuts := PackedFloat32Array()
	for i in steps+1:
		var theta := PI*i/steps
		var p := Vector2(-radius*cos(theta),rise*sin(theta))
		crown.append(p)
		cuts.append(p.x)
	if apse:
		for i in 17:
			var theta := PI*i/16.0
			var p := Vector2(6.82-4.67*cos(theta),5.64-at.y+4.15*sin(theta))
			opening.append(p)
			cuts.append(p.x)
		cuts.sort()
	for i in range(1,cuts.size()):
		var left := cuts[i-1]
		var right := cuts[i]
		var a := at+axis*left
		var b := at+axis*right
		var top_a := a+Y*_height(crown,left)
		var top_b := b+Y*_height(crown,right)
		if apse and left>=opening[0].x and right<=opening[-1].x:
			a += Y*_height(opening,left)
			b += Y*_height(opening,right)
		if i==1:
			_glass.tri(a,b,top_b,Color.WHITE)
		elif i==cuts.size()-1:
			_glass.tri(a,b,top_a,Color.WHITE)
		else:
			_glass.quad(a,b,top_b,top_a,Color.WHITE)
			_c.beam(a.lerp(top_a,0.48),b.lerp(top_b,0.48),0.05,Craft.JADE)
		_c.beam(a,b,0.102,Craft.DEEP)
		if top_b.distance_to(b)>0.04:
			_c.beam(b,top_b,0.087 if i%3==0 else 0.044,Craft.DEEP)

func _height(profile: PackedVector2Array, x: float) -> float:
	for i in range(1,profile.size()):
		if x<=profile[i].x:
			var a := profile[i-1]
			var b := profile[i]
			return remap(x,a.x,b.x,a.y,b.y)
	return profile[-1].y

func _spandrel(center: Vector3) -> void:
	# Fill the two crescents above each transept arch, never the passage.
	var a := center-Z*3.72
	for j in 12:
		var theta := PI*(j+1)/12.0
		var b := center-Z*3.72*cos(theta)+Y*1.98*sin(theta)
		var p := Vector3(a.x,6.50,a.z)
		var q := Vector3(b.x,6.50,b.z)
		if j==5:
			_glass.tri(a,b,p,Color.WHITE)
		elif j==6:
			_glass.tri(a,b,q,Color.WHITE)
		else:
			_glass.quad(a,b,q,p,Color.WHITE)
		if b.distance_to(q)>0.14:
			_c.beam(b,q,0.055,Craft.JADE)
		a = b

func _wall(base: Vector3, axis: Vector3, cuts: Array, height: float) -> void:
	for i in cuts.size():
		var offset: float = cuts[i]
		var at := base+axis*offset
		if not _columns.has(at):
			_columns[at] = true
			_c.box(at+Y*(height*0.5-0.05),Vector3(0.218,height+0.10,0.218),Craft.DEEP)
			for level: float in [0.19,0.92,height-0.57,height-0.09]:
				_c.box(at+Y*level,Vector3(0.271,0.12,0.271),Craft.GOLD)
		if i==0:
			continue
		var prev: float = cuts[i-1]
		var start := base+axis*prev
		var width := offset-prev
		var crown := (start+at)*0.5+Y*height
		var seller := axis.x< -0.99 and ((base.z>0 and i==1) or (base.z<0 and i==2))
		# Café Fleuri stands in the north-west corner just outside these two
		# bays. Leave its shopfronts open; only clerestory glass above the eave.
		var cafe := (axis.z>0.99 and base.x< -12.0 and is_equal_approx(prev,-7.72)) \
				or (axis.x< -0.99 and base.z<0 and i==1)
		if cafe:
			if height>4.60:
				_glass.quad(start+Y*4.60,at+Y*4.60,at+Y*height,start+Y*height,Color.WHITE)
				_c.beam(start+Y*4.60,at+Y*4.60,0.10,Craft.GOLD,0.06)
		elif seller:
			_bay_window(start,at,Z*signf(base.z)*0.82)
			_glass.quad(start+Y*3.24,at+Y*3.24,at+Y*height,start+Y*height,Color.WHITE)
		else:
			_glass.quad(start-Y*0.2,at-Y*0.2,at+Y*height,start+Y*height,Color.WHITE)
			_c.beam(start-Y*0.06,at-Y*0.06,0.16,Craft.DEEP,0.20)
			_c.beam(start+Y*0.96,at+Y*0.96,0.086,Craft.JADE)
			_c.beam(start+Y*(height*0.58),at+Y*(height*0.58),0.06,Craft.DEEP)
			_c.beam(crown-Y*height,crown,0.057,Craft.JADE)
		_c.beam(start+Y*height,at+Y*height,0.20,Craft.DEEP,0.20)
		if width<1.48:
			continue
		# Open spandrels with a cast gold inner arris.
		for side: float in [-1,1]:
			var shoulder := crown+axis*side*(width*0.50)-Y*0.99
			var mid := crown+axis*side*(width*0.50-0.217)-Y*0.49
			var tip := crown+axis*side*(width*0.50-0.79)
			_c.beam(shoulder,mid,0.086,Craft.JADE)
			_c.beam(mid,tip,0.086,Craft.JADE)
			if not _c.low:
				_c.beam(shoulder-Y*0.25,mid-Y*0.16,0.034,Craft.GOLD)
				_c.beam(mid-Y*0.16,tip-axis*side*0.25,0.034,Craft.GOLD)

func _bay_window(a: Vector3, b: Vector3, outward: Vector3) -> void:
	var roof := Y*3.24
	_c.quad(a+roof,a+outward+roof,b+outward+roof,b+roof,Craft.JADE)
	var sill := Y*0.015
	_c.quad(a-outward*0.58-sill,a+outward-sill,b+outward-sill,b-outward*0.58-sill,Craft.INK)
	_c.beam(a+roof,b+roof,0.12,Craft.GOLD)
	_c.beam(a+outward+roof,b+outward+roof,0.12,Craft.DEEP)
	_c.beam(a+outward,b+outward,0.13,Craft.DEEP)
	_glass.quad(a+outward,b+outward,b+outward+roof,a+outward+roof,Color.WHITE)
	for p: Vector3 in [a,b]:
		_c.beam(p+outward,p+outward+roof,0.10,Craft.DEEP)
		_c.beam(p+roof,p+outward+roof,0.09,Craft.BRONZE)
		_glass.quad(p,p+outward,p+outward+roof,p+roof,Color.WHITE)

func _reveals() -> void:
	# Keep the whole of each animated casing and its label clear. The
	# fanlights sit above the existing 4.34 m south sunrises.
	for x: float in [-7.43,-3.71,0.0,3.71,7.43]:
		_fan(Vector3(x,4.68,10.80),1.72,1.21,-1.0)
	for x: float in [-7.43,-3.71,0.0]:
		_fan(Vector3(x,4.62,-10.80),1.72,1.27,1.0)
	for side: float in [-1,1]:
		for z: float in [-7.72,-4.22,3.22,7.25]:
			var p := Vector3(side*12.68,5.68,z)
			_c.beam(p,p-X*side*1.10+Y*0.64,0.084,Craft.BRONZE)
			_c.beam(p-X*side*1.10+Y*0.64,p-X*side*1.10-Y*0.61,0.032,Craft.GOLD)
			_c.beam(p-X*side*1.10+Y*0.64,p-X*side*1.10+Y*3.73,0.068,Craft.DEEP)
			_g.globe(p-X*side*1.10-Y*0.90,1.16)
		for z: float in [-5.60,4.6]:
			var ledge := Vector3(side*12.36,3.61,z)
			_c.box(ledge,Vector3(0.50,0.25,2.98),Craft.JADE)
			_c.box(ledge+Y*0.15,Vector3(0.56,0.057,3.02),Craft.GOLD)
			for k in 7:
				var pot := ledge+Z*(k-3)*0.41+Y*0.18
				_g.leaves(pot,0.56,1.31*k)
				_g.flower(pot-X*side*0.25+Y*0.34,0.15,-X*side+Y*0.34,k%4,k*1.42)
				if k%2==0:
					_g.vine(pot-X*side*0.30,0.86+0.14*cos(k),-side*PI/2)
	# An espalier passage over the narrow walk behind the spring.
	_c.beam(Vector3(4.98,3.65,-11.30),Vector3(4.98,3.65,-14.32),0.11,Craft.DEEP)
	for k in 3:
		var z := -11.30-k*1.51
		var a := Vector3(2.18,3.65,z)
		var b := Vector3(4.98,3.65,z)
		_c.beam(a-Y*3.65,a+Y*1.99,0.108,Craft.DEEP)
		_c.beam(b,b+Y*5.74,0.043,Craft.BRONZE)
		var prev := a
		for j in 10:
			var theta := PI*(j+1)/10.0
			var q := a+X*1.40*(1.0-cos(theta))+Y*1.29*sin(theta)
			_c.beam(prev,q,0.147,Craft.JADE)
			_c.beam(prev+Z*0.077,q+Z*0.077,0.039,Craft.GOLD)
			_g.leaves(q,0.59,j*1.72+k)
			if j%3==1:
				_g.vine(q+Z*0.12,0.60+0.15*cos(j+k),0.23)
			prev = q
		_g.globe((a+b)*0.5+Y*0.81,0.82)
		_c.beam((a+b)*0.5+Y*1.03,(a+b)*0.5+Y*1.29,0.024,Craft.GOLD)

func _fan(at: Vector3, width: float, rise: float, front: float) -> void:
	var prev := at-X*width
	_c.beam(prev,at+X*width,0.10,Craft.DEEP)
	for side: float in [-1,1]:
		var socket := at+X*width*side
		_c.beam(socket,socket+X*side*0.135-Z*front*0.36,0.122,Craft.DEEP)
		_c.box(socket,Vector3(0.16,0.17,0.15),Craft.GOLD)
	for i in 12:
		var a := PI*(i+1)/12.0
		var p := at-X*width*cos(a)+Y*rise*sin(a)
		_c.beam(prev,p,0.113,Craft.JADE)
		_c.beam(prev+Z*front*0.066,p+Z*front*0.066,0.035,Craft.EDGE)
		if i%2==0:
			_c.beam(at,p,0.032,Craft.GOLD)
		prev = p
	_c.cylinder(at,0.211,0.20,Craft.GOLD,12,Craft.FACE)
	_c.cylinder(at+Z*front*0.11,0.14,0.075,Craft.LAMP,12,Craft.FACE)

func _sign(parent: Node3D, title: String, at: Vector3, front: Vector3, height: float) -> void:
	var x := Y.cross(front)
	_c.eaves.append_array([at-x*1.45-Y*0.24,at+x*1.45-Y*0.24])
	var frame := Basis(x,Y,front)
	_c.box(at,Vector3(3.00,0.50,0.115),Craft.GOLD,frame)
	_c.box(at,Vector3(2.94,0.443,0.127),Craft.DEEP,frame)
	for side: float in [-1,1]:
		var clip := at+x*side*1.24
		_c.beam(clip+Y*0.23,clip+Y*(height-at.y),0.032,Craft.BRONZE)
		_c.box(clip+Y*0.25,Vector3(0.10,0.086,0.139),Craft.EDGE,frame)
		_c.box(at+x*side*1.336+front*0.071,Vector3(0.088,0.088,0.028),Craft.GOLD,frame*Basis(Z,PI/4))
	var label := Label3D.new()
	label.text = title.to_upper()
	label.font_size = 56
	label.pixel_size = 0.0037
	label.outline_size = 0
	label.modulate = Craft.IVORY
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.transform = Transform3D(frame,at+front*0.075)
	parent.add_child(label)
