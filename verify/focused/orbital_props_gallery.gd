extends "res://verify/focused/room_gallery.gd"
## Fixed cameras on the Orbital Pavilion's props: wisteria, balustrade,
## lecterns, fountain pedestal, tea pavilion, outlying island, ice belt and
## the eclipse crank, plus the three games with a frozen clock. Paper and HUD
## are out of the way, so two runs give the same picture.
##   python scripts/gpu_run.py -- --resolution 1600x900
##     --script res://verify/focused/orbital_props_gallery.gd --
##     --save-dir=<empty dir> --out=<dir> --room=6 [--low] [--only=tree,post]
const Games = preload("res://verify/focused/games_open_close.gd")
const PAPER_LAYER := preload("res://game/scale/view.gd").PAPER_LAYER
const CLOCK := 11.0
# name, eye, look-at, vertical field of view. Room metres.
const HALL := [
	["17_tree", Vector3(24.1,1.64,-8.3), Vector3(26.2,3.15,-3.4), 62.0],
	["17_tree_crown", Vector3(24.9,1.64,-9.0), Vector3(26.3,5.0,-11.6), 62.0],
	["17_tree_walk", Vector3(19.4,1.64,-3.6), Vector3(26.0,3.2,-6.0), 62.0],
	["18_post", Vector3(10.6,1.6,-5.9), Vector3(11.3,0.72,-8.4), 42.0],
	["18_post_ice", Vector3(-17.0,1.6,-0.4), Vector3(-17.6,0.72,-2.7), 42.0],
	["18_post_close", Vector3(11.5,1.35,-7.0), Vector3(11.3,0.95,-8.4), 40.0],
	["18_rail_door", Vector3(-3.6,1.6,-7.2), Vector3(-3.7,0.6,-10.0), 55.0],
	["18_rail_desk", Vector3(9.0,1.6,6.6), Vector3(10.4,0.6,9.6), 55.0],
	["19_lectern", Vector3(-22.75,1.68,-0.25), Vector3(-24.75,0.98,-1.0), 52.0],
	["19_lectern_north", Vector3(3.35,1.68,-6.7), Vector3(4.15,0.98,-8.9), 52.0],
	["19_lectern_back", Vector3(28.4,1.68,-8.9), Vector3(27.4,0.98,-7.5), 60.0],
	["20_pedestal", Vector3(7.6,1.85,3.9), Vector3(6.1,1.45,1.45), 46.0],
	["20_pedestal_close", Vector3(4.3,1.55,2.6), Vector3(6.1,1.3,1.45), 34.0],
	["60_pavilion", Vector3(17.6,1.64,-2.6), Vector3(25.0,4.4,-7.3), 50.0],
	["60_pavilion_under", Vector3(23.6,1.64,-6.0), Vector3(26.4,5.6,-8.6), 75.0],
	["60_pavilion_eave", Vector3(20.3,1.64,-5.6), Vector3(22.4,5.0,-7.0), 50.0],
	["61_island", Vector3(17.0,1.64,-5.6), Vector3(17.4,1.15,-17.55), 32.0],
	["61_island_close", Vector3(15.2,2.6,-12.6), Vector3(17.4,1.0,-17.55), 50.0],
	["62_belt", Vector3(-21.4,1.64,-0.2), Vector3(-29.0,6.6,-6.2), 50.0],
	["62_belt_close", Vector3(-24.2,1.64,-3.4), Vector3(-31.0,8.8,-9.6), 34.0],
	["62_belt_entrance", Vector3(-6.0,1.64,6.0), Vector3(-30.0,7.5,-9.0), 50.0],
	["63_crank", Vector3(4.15,1.64,-6.6), Vector3(3.3,4.0,-11.2), 45.0],
	["hall_entrance", Vector3(0,1.64,8.6), Vector3(0,2.6,-6.0), 75.0],
	["hall_court", Vector3(-6.0,1.64,4.6), Vector3(9.0,1.8,-6.0), 75.0],
	["hall_east", Vector3(9.4,1.64,3.6), Vector3(24.0,2.8,-7.0), 75.0],
	["hall_west", Vector3(-8.0,1.64,-1.0), Vector3(-24.0,2.6,-1.0), 75.0],
]
var only: PackedStringArray = []


func _run() -> void:
	room = 6
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	var sites: Array[int] = []
	for site in 3:
		if _wanted("game%d" % site):
			sites.append(site)
	await _run_props(Games, sites, _hall, _stage)


func _hall() -> void:
	game.room.map_view.advance(CLOCK)
	for view: Array in HALL:
		if _wanted(view[0]):
			await _view(view[0], view[1], view[2], view[3])


func _wanted(label: String) -> bool:
	return only.is_empty() or Array(only).any(func(key: String) -> bool: return label.contains(key))


func _view(label: String, eye: Vector3, to: Vector3, fov: float) -> void:
	var camera := Camera3D.new()
	game.room.add_child(camera)
	camera.fov = fov
	camera.near = 0.05
	camera.far = 400.0
	camera.cull_mask &= ~PAPER_LAYER
	camera.position = eye
	camera.basis = Basis.looking_at(to - eye)
	camera.make_current()
	await process_frame
	await process_frame
	await _shot(label, true)
	camera.free()


## Keep the game's own camera at the same instant every run.
func _stage(site: int) -> void:
	game.room.map_view.advance(CLOCK)
	await _shot("game%d" % site, true)
