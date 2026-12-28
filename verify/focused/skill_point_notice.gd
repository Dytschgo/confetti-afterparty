extends SceneTree
## Exercise the actual campaign HUD and notice without touching a save slot.
const Fixture = preload("res://verify/focused/fixture.gd")
const Notice = preload("res://ui/skill_point_notice.gd")
const Hud = preload("res://ui/hud.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
const Options = preload("res://game/options.gd")

class Progress extends RefCounted:
	signal skill_points_earned(reason: String, amount: int, balance: int)
	var collection := false
	var hotel := {"settings": {"reduce_motion": true}}
	var balance := 0
	var scans := 0
	func skill_points() -> int:
		return balance
	func refresh_skill_points() -> void:
		scans += 1
	func award(reason: String, amount: int) -> void:
		balance += amount
		skill_points_earned.emit(reason, amount, balance)

var playing := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var t := Fixture.new("skill-point-notice")
	var game := Progress.new()
	var controls := Control.new()
	controls.theme = ThemeKit.build()
	root.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hud := Hud.new()
	controls.add_child(hud)
	var pages := {"controls": controls, "hud": hud, "game": game, "arrow": {"plates": []}}
	var allowed := func() -> bool: return playing
	Notice.install(pages, allowed)
	t.check(hud.toasts.get_node_or_null("SkillPointNotice") == null, "older campaigns receive no skill point UI")
	game.collection = true
	Notice.install(pages, allowed)
	var card: Notice = hud.toasts.get_node("SkillPointNotice")
	card.set_process(false)
	game.award("First clear · Lobby", 2)
	card._process(6.0)
	t.check(not card.visible and game.scans == 0, "no scans or messages during load or a modal")
	Options.text = 1.3
	playing = true
	card._process(0.6)
	t.check(card.visible and card.said.title == "+2 skill points", "the award in one line")
	game.award("All collectibles · Aurora", 1)
	card._process(0.1)
	await process_frame
	await process_frame
	t.check(card.visible and card.said.title == "+3 skill points" and card.said.icon == "star", "what comes in meanwhile joins the same message")
	t.check(game.scans == 1 and card.born == 1.0 and card.mouse_filter == Control.MOUSE_FILTER_IGNORE, \
		"periodic refresh, reduced motion and input transparency")
	t.check(card.position.x == 0.0 and card.global_position.x < 60.0 and card.global_position.y > hud.room_label.get_global_rect().end.y, \
		"it stands on the left with the other messages")
	playing = false
	card._process(8.0)
	t.check(not card.visible, "a menu hides it")
	playing = true
	card._process(0.1)
	t.check(card.visible and card.said.title == "+3 skill points", "and it comes back afterwards")
	playing = false
	card._process(0.1)
	controls.free()
	Notice.install_finale(root, game, allowed)
	playing = true
	var canvas := root.get_child(-1)
	var finale: Notice = canvas.get_child(0)
	finale.set_process(false)
	finale._process(0.2)
	t.check(finale.visible and finale.said.title == "+3 skill points", "the next room inherits unread awards")
	finale._process(3.0)
	finale._process(0.2)
	t.check(not finale.visible and finale._queue.is_empty(), "each award is shown once")
	canvas.free()
	t.finish(self)
