extends RefCounted
## A single visit can span several scenes. Keep unfinished placement lines
## on their original player during travel. Never serialize an audio queue.
const Speech = preload("res://game/campaign/gallery_voice.gd")
const Track = preload("res://game/room_music.gd")
var _score: Track
var gallery: Speech
var opening := false

# One soundtrack belongs to the live journey, not to either scene. Keep
# both players running across the blocking scene change so set_room() can
# crossfade on arrival without restarting a cue at the report boundary.
func score(host: Node, local: Track) -> Track:
	var tree := host.get_tree()
	if not is_instance_valid(_score):
		_score = local
		_score.name = "JourneyScore"
		# During a direct executable launch the root is still installing main.
		# Only defer that first attachment. A replacement scene may exit again
		# on scene_changed, before another deferred attachment can run.
		if Engine.get_process_frames()==0:
			_attach_score.call_deferred(tree)
		else:
			_attach_score(tree)
	elif local != _score:
		local.free()
	host.tree_exiting.connect(_release_score.bind(tree),CONNECT_ONE_SHOT)
	return _score

func _attach_score(tree: SceneTree) -> void:
	if is_instance_valid(_score) and not _score.is_queued_for_deletion() and _score.get_parent()==null:
		tree.root.add_child(_score)

func _release_score(tree: SceneTree) -> void:
	if tree.has_meta("journey_session") and tree.get_meta("journey_session").audio == self:
		return
	if is_instance_valid(_score):
		_score.queue_free()
	_score = null

func attach(host: Node, settings: Dictionary, venue: bool) -> Speech:
	if not is_instance_valid(gallery):
		if not venue:
			return null
		gallery = Speech.new()
		gallery.name = "PortraitCommentary"
		host.get_tree().root.add_child(gallery)
	host.tree_exiting.connect(_leave.bind(host.get_tree()),CONNECT_ONE_SHOT)
	gallery.set_level(settings.volume,settings.cleaner_gain,settings.narrator_gain)
	return gallery

func _leave(tree: SceneTree) -> void:
	if not is_instance_valid(gallery):
		return
	if tree.has_meta("journey_session") and tree.get_meta("journey_session").audio==self:
		gallery.set_active(false)
		return
	# Title, restart and quitting all end this visit. The restored placement
	# bits suppress repeats even if the player explicitly quit during a line.
	gallery.queue_free()
	gallery = null

## These players live beside the rooms so a change of scene never cuts them
## off. Only on quit, stop them before the host drains the mixer.
func shutdown() -> void:
	if is_instance_valid(_score):
		_score.set_process(false) # Otherwise the crossfade starts both tracks again.
		for player: AudioStreamPlayer in _score.get_children():
			player.stop()
	if is_instance_valid(gallery):
		gallery.clear()

func arrive(sound: Node) -> void:
	if opening:
		opening = false
		sound.play_door(&"door_open",1.0)
