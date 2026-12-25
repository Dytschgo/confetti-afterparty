extends "res://game/scale/maps/neon/fabrication.gd"
## The nameplates belong to the machines. Availability, replay progress and
## the actual E action are supplied by the common activity host.
const SHELLS := preload("res://assets/props/rebuild/neon_console_shell.glb")
const VARIANTS := ["DrumDesk","KartDesk","PinballDesk"]
const TITLES := ["Stage Drums","Rooftop Circuit","Star Pinball"]

func assemble(parent: Node3D,simple: bool,desks: Array) -> void:
	low = simple
	var poses: Array[Transform3D] = []
	for i in desks.size():
		var yaw: float = [0.0,PI*0.5,-PI*0.5][i]
		frame = Transform3D(Basis(Y,yaw),on_floor(desks[i]))
		poses.append(frame)
		lettering(parent,TITLES[i],Vector3(0,0.673,0.422),0.162,ICE)
		frame *= Transform3D(Basis(X,0.19),Y*1.015)
		match i:
			0:
				for p in 4:
					var x := (p-1.5)*0.357
					var ink: Color = [CYAN,PINK,PEACH,MINT][p]
					var pad := Vector3(x,0.086,0.088 if p in [1,2] else -0.035)
					_button(pad,0.153,ink)
					block(Vector3(x,0.092,-0.274),Vector3(0.19,0.02,0.033),ink)
			1:
				_steering()
			2:
				_button(Vector3(-0.42,0.087,0.035),0.196,RED)
				_button(Vector3(0.043,0.087,0.035),0.196,RED)
				_plunger()
	var exhibit := bake(parent,"ArcadeConsoles")
	for i in poses.size():
		mount(exhibit,SHELLS,poses[i],VARIANTS[i])


func _button(at: Vector3,r: float,dye: Color) -> void:
	var lens := PINK if dye == RED else dye
	turn(at,[Vector2(r,0),Vector2(r,0.033),Vector2(r*0.87,0.061),
			Vector2(r*0.79,0.063),Vector2(r*0.79,0.108),Vector2(r*0.67,0.128),Vector2(0,0.128)],
			[BRONZE,GILT,BLACK,dye,lens,dye],20)

func _steering() -> void:
	var pivot := Vector3(0,0.26,0.075)
	var tilt := Basis(X,0.49)
	drum(pivot-tilt.y*0.145,0.072,0.27,STEEL,12,tilt)
	ring(pivot,0.262,0.056,0.064,BLACK,28,tilt)
	ring(pivot+tilt.y*0.028,0.276,0.008,0.014,MINT,28,tilt)
	for i in 3:
		var spoke := tilt*Basis(Y,TAU*i/3+PI/2)
		block(pivot+spoke.x*0.157,Vector3(0.204,0.036,0.053),STEEL,spoke)
	drum(pivot,0.088,0.073,INK,14,tilt)
	drum(pivot+tilt.y*0.04,0.061,0.017,OCHRE,12,tilt)
	for i in 5:
		block(Vector3(-0.52,0.094,0.17-i*0.072),Vector3(0.177-i*0.015,0.017,0.045),
				MINT if i<3 else PEACH)
	_button(Vector3(0.54,0.085,0.12),0.092,RED)
	_button(Vector3(0.54,0.085,-0.12),0.092,CYAN)

func _plunger() -> void:
	var at := Vector3(0.488,0.177,0.026)
	drum(at-Z*0.17,0.103,0.224,GOLD,14,FRONT)
	drum(at+Z*0.093,0.043,0.393,CHROME,12,FRONT)
	for i in 6:
		ring(at+Z*(i*0.042-0.045),0.075,0.021,0.018,STEEL,12,FRONT)
	sphere(at+Z*0.286,0.112,RED,16)
	star(Vector3(-0.18,0.094,-0.222),0.104,0.016,GILT,Basis(X,-PI*0.5))
