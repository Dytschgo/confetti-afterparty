extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Ship = preload("res://game/campaign/mail_ship.gd")
var checks := Fixture.new("mail-ship")
var launches := 0
var events: Array[String] = []

func _watch(boat: Ship) -> void:
	boat.cast_off.connect(func(): events.append("rope"))
	boat.paper_burst.connect(func(): events.append("rain"))

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for low in [true,false]:
		_voyage(low)
	checks.finish(self)

func _voyage(low: bool) -> void:
	launches = 0
	events.clear()
	var ship := Ship.new()
	_watch(ship)
	root.add_child(ship)
	ship.setup(low)
	ship.launched.connect(func(): launches += 1)
	checks.check(ship.snapshot() == 0 and ship._boat.visible and ship._rope.visible
			and ship._cargo.multimesh.visible_instance_count == 0,"empty cutter is moored")
	checks.check(ship._boat.mesh.get_surface_count() == 1 and ship._boat.mesh.get_aabb().size.x > 6
			and ship._boat.mesh.get_aabb().size.y > 6,"hull and pilot house are one batched mesh")
	checks.check(ship.preview(800_000) == 500_000 and ship.donate(-1) == 0 and ship.donate(0) == 0
			and ship.snapshot() == 0,"previews and nonpositive requests do not commit")
	checks.check(ship.donate(1) == 1 and ship._cargo.multimesh.visible_instance_count == 1,
			"first scrap puts a parcel on deck")
	ship.donate(249_999)
	checks.check(ship._loading == 0 and ship._first_new == 1,"only new parcels arrive")
	var saved: Variant = JSON.parse_string(JSON.stringify(ship.snapshot()))
	checks.check(ship._cargo.multimesh.visible_instance_count == Ship.PARCELS/2
			and ship.restore(0) and ship.restore(saved) and ship.snapshot() == 250_000
			and ship._cargo.multimesh.visible_instance_count == Ship.PARCELS/2
			and ship._loading < 0,"JSON restores a settled partial load")
	for bad: Variant in [null,false,true,"1",[],{},NAN,INF,-1,0.1,499999.9,500001]:
		checks.check(not Ship.valid(bad) and not ship.restore(bad) and ship.snapshot() == 250_000,
				"invalid load leaves saved progress intact (%s)" % str(bad))
	var at_rest := ship._boat.transform
	ship.tick(0.42)
	checks.check(ship._boat.transform != at_rest and ship._boat.position.x == Ship.BERTH.x
			and not ship._foam.visible,"moored without a travelling wake")
	ship.donate(249_999)
	checks.check(launches == 0 and ship.preview(1234) == 1,"one short stays tied up")
	var bag := 1234
	bag -= ship.donate(bag)
	checks.check(bag == 1233 and launches == 1 and ship.donate(bag) == 0 and ship.snapshot() == 500_000,
			"only the outstanding scrap is accepted and launch is committed once")
	var reload := Ship.new()
	_watch(reload)
	root.add_child(reload)
	reload.launched.connect(func(): launches += 1)
	checks.check(reload.restore(JSON.parse_string(JSON.stringify(ship.snapshot()))),"load before setup")
	reload.setup(low)
	reload.tick(Ship.POP)
	checks.check(not reload._boat.visible and not reload._burst.visible and not reload._rain.visible
			and not reload._rope.visible and reload.donate(1) == 0 and launches == 1,
			"immediate reload leaves an empty berth without repeating the show or award")
	checks.check(events.is_empty(),"partial loads and completed restores do not replay the voyage cues")
	reload.free()
	# Sightline from inside the east chute's 2.5 m reach through its adjacent
	# window. OceanHall has 22/6 m bays, a 1.043 m sill and a pier at z=0.
	var eye := Vector3(11.25,1.64,0.28)
	var clear := true
	for step in 11:
		var hull := ship._course(Ship.VOYAGE*step/10.0)
		var target := hull.origin+Vector3.UP*2.5
		var through := eye.lerp(target,(13.0-eye.x)/(target.x-eye.x))
		clear = clear and through.z > -3.45 and through.z < -0.22 and through.y > 1.05
		clear = clear and hull.origin.x > 16 and (hull*Vector3(3.64,0,0)).x < 31.1
	checks.check(clear,"east window frames the route before the distant skyline")
	ship.tick(Ship.CAST_OFF-0.01)
	checks.check(events.is_empty() and ship._rope.visible,"no whistle before casting off")
	ship.tick(0.01)
	checks.check(events==["rope"] and not ship._rope.visible,"one whistle on the first rope-free step")
	ship.tick(Ship.VOYAGE/2)
	checks.check(ship._boat.visible and not ship._rope.visible and ship._foam.visible
			and ship._boat.position.distance_to(Ship.BERTH) > 3,"cast off and leave a wake")
	ship.tick(Ship.VOYAGE/2-0.01)
	checks.check(events==["rope"] and not ship._burst.visible,"hold the pop until the burst")
	ship.tick(0.24)
	checks.check(events==["rope","rain"] and ship._burst.visible,"one synchronized burst")
	var caption := ship._burst.position
	var glass := eye.lerp(caption,(13.0-eye.x)/(caption.x-eye.x))
	checks.check(caption.y > 7.5 and caption.y < 9.0 and glass.z > -3.45 and glass.z < -0.22
			and glass.y > 2.2 and glass.y < 4.0,"POP centre clears the ring from the east chute")
	checks.check(not ship._boat.visible and ship._burst.visible and ship._rain.visible
			and ship._rain.multimesh.instance_count == (96 if low else 288),"paper shower replaces the ship")
	ship.tick(Ship.RAIN)
	checks.check(not ship._boat.visible and not ship._foam.visible and not ship._burst.visible
			and not ship._rain.visible and ship.snapshot() == Ship.GOAL and launches == 1,
			"cosmetic paper clears without changing the count or replaying launch")
	checks.check(events==["rope","rain"],"no repeated departure or rain cue")
	ship.free()
	var full := Ship.new()
	root.add_child(full)
	full.setup(low)
	full.donate(Ship.GOAL)
	full.tick(Ship.CAST_OFF)
	checks.check(full._loading < 0 and full._cargo.multimesh.visible_instance_count == Ship.PARCELS
			and not full._rope.visible,"a single full delivery settles by cast-off")
	full.free()
