extends Node3D
## The same equipped drive, intake and Q as the large halls. Presentation
## only, never grants a pickup or changes the original nozzle and hand rig.
const BoostArt = preload("res://game/scale/boost_art.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Sounds = preload("res://game/sounds.gd")
const PaperView = preload("res://game/paper_view.gd")
const Tool = preload("res://game/tool_animation.gd")
var iris := preload("res://game/scale/pulse_iris.gd").new()
var synth := preload("res://game/scale/void_synth.gd").new()
var _tier := 0
var upgrades: BoostArt
var ring := preload("res://game/scale/void_intake.gd").new()
var held := false
var running := false
var _model: Node3D

func _ready() -> void:
	add_child(iris)
	add_child(synth)

func attach(eye: Camera3D, model: Node3D) -> void:
	_model = model
	eye.add_child(ring)

func fit(journey: Journey, sound: Sounds) -> void:
	if not journey.kit.level("vacuum"):
		return
	# Stock suction already responds to load and makes room for Q.
	# Only the fitted cartridges and their visuals start at Motor I.
	var tour := journey.tour
	var machine := journey.kit.machine()
	sound.configure_tour_engine(machine, tour.motor)
	if not journey.kit.level("motor"):
		return
	if not upgrades:
		upgrades = BoostArt.new()
		add_child(upgrades)
		upgrades.setup(_model)
	upgrades.configure(machine,tour.motor,tour.skills)
	upgrades.star_finish(journey.has_star_finish())
	# In the hotel the last visited stage need not match the paid drive.
	synth.configure(machine,tour.rank,tour.motor,journey.hotel.settings.volume)
	ring.configure(synth.enabled)

func pickup(count: int, limit: int) -> void:
	if upgrades:
		upgrades.take_load(count,limit)
	if ring.active:
		ring.load_level = clampf(float(count)/maxi(1,limit),0.0,1.0)
		synth.collect(count,limit)

func fire(eye: Camera3D, paper: PaperView, ids: PackedInt32Array, aim: Vector2,
		low: bool, tier: int, tempered: bool) -> void:
	# Hotel pickups are height-ordered. Anchor to the closest accepted scrap
	# instead of empty tile, matching its settled height and intake offset.
	var best := INF
	var anchor := Vector3.ZERO
	for id in ids:
		var point: Vector2 = paper.field.points[id]
		var distance := point.distance_squared_to(aim)
		if distance < best:
			best = distance
			var y: float = paper._heights.get(id,paper.field.heights[id])
			anchor = Vector3(point.x,PaperView.FLOOR_HEIGHT+y+(id%7)*0.001,point.y)
	_tier = tier
	iris.mat.set_shader_parameter("tempered",tempered)
	iris.fire(eye,anchor,low,false,tier)
	synth.blast(tier,tempered)

func drawing() -> bool:
	return iris.visible and iris.age < 0.38

func advance(delta: float, speaking: bool) -> float:
	running = true
	synth.tick(delta,held,speaking)
	iris.tick(delta)
	if upgrades:
		var burst := iris.visible and iris.age < 0.6
		upgrades.animate(delta,held or burst,burst)
	return Tool.cast_load(iris.age,_tier) if iris.visible else 0.0

func clear() -> void:
	# Settle any loaded suspension while hidden. A newly fitted cartridge
	# in a still-open shop keeps its deployment for the first active frame.
	if running and upgrades:
		upgrades.animate(1.0,false,false)
	running = false
	held = false
	iris.hide()
	synth.pause()
	if ring.active:
		ring.configure(false)
		ring.configure(true)
