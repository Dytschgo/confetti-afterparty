extends "res://ui/toast.gd".Toast
## "+3 skill points" among the other messages. Everything earned at once is one
## pill. An award the player has not seen yet travels with the live journey to
## the next room.

const Card = preload("res://ui/room_card.gd")
const QUEUE := &"skill_point_notices"
const REFRESH := 0.5

var _game
var _hud
var _allowed: Callable
var _queue: Array
var _until_refresh := REFRESH
var _elapsed := 0.0
var _shown := 0


static func install(pages, allowed: Callable) -> void:
	if not pages.game.collection or not pages.game.has_signal(&"skill_points_earned"):
		return
	var notice = new()
	pages.hud.toasts.add_child(notice)
	notice.setup(pages.game, allowed, pages.hud)


static func install_finale(host: Node, game, allowed: Callable) -> void:
	if not game.collection or not game.has_signal(&"skill_points_earned"):
		return
	var canvas := CanvasLayer.new()
	canvas.layer = 21
	host.add_child(canvas)
	var notice = new()
	canvas.add_child(notice)
	notice.setup(game, allowed)


func setup(game, allowed: Callable, hud = null) -> void:
	name = "SkillPointNotice"
	hide()
	_game = game
	_hud = hud
	_allowed = allowed
	if not game.has_meta(QUEUE):
		game.set_meta(QUEUE, [])
	_queue = game.get_meta(QUEUE)
	game.skill_points_earned.connect(_earned)


func _exit_tree() -> void:
	if _game:
		_game.skill_points_earned.disconnect(_earned)


func _earned(reason: String, amount: int, _available: int) -> void:
	_queue.append({"reason": reason, "amount": amount})


func _process(delta: float) -> void:
	# Finale rewards already come from a checkpoint. Poll only in a playable room.
	if _hud:
		_until_refresh -= delta
		if _until_refresh <= 0.0:
			_until_refresh = REFRESH
			if not Card.busy() and _allowed.call():
				_game.refresh_skill_points()
	if _queue.is_empty():
		super(delta)
		return
	if Card.busy() or not _allowed.call():
		hide()
		return
	var sum := 0
	for award: Dictionary in _queue:
		sum += int(award.amount)
	if sum != _shown or not visible:
		# More came in while it stands here: the number goes up and it stays longer.
		_elapsed = 0.0 if sum != _shown else _elapsed
		_shown = sum
		take({"icon":"star", "title":"+%d skill point%s" % [sum, "" if sum == 1 else "s"], "detail":"", "loud":false},
				bool(_game.hotel.settings.get("reduce_motion", false)))
	_elapsed += delta
	if not _hud:
		position = Vector2(get_viewport_rect().size.x - size.x - 20.0, 20.0)
	if _elapsed >= (4.5 if _hud else 2.65):
		_queue.clear()
		_elapsed = 0.0
		_shown = 0
		leave()
	super(delta)
