extends Control
## What the key does here: one key and one word, always the same size, so the
## plate never jumps. The rest of the game's prompt goes to the messages on
## the left (`more`), and work that takes a while fills the line below.

const P := preload("ui_theme.gd")
const Show := preload("show.gd")
const Controls := preload("res://game/controls.gd")
const Options := preload("res://game/options.gd")
const Toasts := preload("toast.gd")
const SIZE := Vector2(196, 46)
## The first word of the game's prompt, in the word for the plate.
const VERBS := {"unload":"Unload", "sell":"Unload", "play":"Play", "replay":"Replay", "ride":"Ride", "return":"Return",
	"take":"Take", "collect":"Collect", "enter":"Enter", "board":"Board", "call":"Call", "step":"Step off", "load":"Load",
	"hang":"Hang", "inspect":"Look", "read":"Read", "choose":"Choose", "open":"Open", "ring":"Ring", "switch":"Switch on",
	"supplies":"Supplies", "workshop":"Supplies", "stamp":"Stamp", "skip":"Skip", "slam":"Detonate", "plant":"Plant",
	"mark":"Mark paper", "hold":"Hold", "tap":"Tap", "brake":"Brake", "walk":"Walk", "pump":"Pump", "strike":"Strike",
	"blow":"Blow", "find":"Find", "station":"Station", "clear":"Clear", "aim":"Aim", "help":"Supplies", "blast":"Blast", "way":"Games", "show":"Way"}

static var _segment := RegEx.create_from_string("\\s{3,}")
static var _hint := RegEx.create_from_string("^(?:Click / )?([A-Z]{1,5}|Space|Shift|Tab|Esc|[WA]/[SD])\\s{2,}(\\S.*)$")
static var _share := RegEx.create_from_string("(\\d+) ?(?:%|/ ?(\\d+))")

var key := ""
var word := ""
## 0 to 1 while there is work to do, else -1.
var share := -1.0:
	set(value):
		if share != value:
			share = value
			queue_redraw()
var _plate := P.A.glass("prompt_plate")


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_SHRINK_CENTER
	custom_minimum_size = SIZE
	_plate.radius = 14.0


## Splits a prompt into the action for the plate and toasts for all the rest.
static func read(text: String) -> Dictionary:
	var said := {"key":"", "word":"", "share":-1.0, "more":{}}
	var hints := []
	var plain: PackedStringArray = []
	for part: String in _segment.sub(text, "|", true).split("|", false):
		part = part.strip_edges().trim_prefix("·").strip_edges()
		var hit := _hint.search(part)
		if hit:
			hints.append([hit.get_string(1), hit.get_string(2)])
		elif not part.is_empty():
			plain.append(part)
	# E is the key of the thing in front of the player.
	var first := 0
	for i in hints.size():
		if hints[i][0] == "E":
			first = i
			break
	for i in hints.size():
		var words: String = hints[i][1]
		if i == first:
			said.key = hints[i][0]
			said.word = short(words, said.key)
			var prize := words.find("  ·  ")
			if prize > 0:
				plain.append(words.substr(prize + 5).strip_edges())
			# Shots, rooms and the like: the number the choice hangs on.
			if words.begins_with("Fight with"):
				said.more.shots = _tip("sword", words.trim_prefix("Fight with ").capitalize(), "")
		else:
			said.more["key" + hints[i][0]] = _tip("", short(words, hints[i][0]), "", hints[i][0])
	for part in plain:
		var worked := _share.search(part)
		if worked and not said.key.is_empty() and worked.get_string().length() == part.length():
			said.share = clampf(float(worked.get_string(1)) / maxf(1.0, float(worked.get_string(2)) if worked.get_string(2) else 100.0), 0.0, 1.0)
		elif part.begins_with("Win "):
			said.more.prize = _tip("gift", bare(part.substr(4)), "")
		elif part.begins_with("3 games for "):
			said.more.prize = _tip("gift", bare(part.substr(12)), "Win all three games")
		elif part.ends_with(" refund") or part.ends_with(" ready") or part.begins_with("Free "):
			said.more.news = _tip("gear", part, "")
		elif said.key.is_empty() or not part.ends_with(" pieces"):
			said.more["plain"] = Toasts.read(part)
	if hints.is_empty() and not text.is_empty():
		said.more = {"plain":Toasts.read(text)}
	return said


static func _tip(icon: String, title: String, detail: String, with := "") -> Dictionary:
	return {"icon":icon, "title":title, "detail":detail, "loud":false, "key":with}


## A prize without its article: "a flushed island" is headed "Flushed island".
static func bare(words: String) -> String:
	for article in ["a ", "an ", "the "]:
		if words.begins_with(article):
			words = words.substr(article.length())
			break
	return words.left(1).to_upper() + words.substr(1)


static func short(words: String, with := "E") -> String:
	var head := words.split(" ", false)[0].to_lower().trim_suffix(":") if words else ""
	if words.begins_with("Fight kit"):
		return "Fight kit"
	if words.begins_with("Fight supplies"):
		return "Supplies"
	if words.begins_with("Fight"):
		return "Fight"
	if words.ends_with("Collector") and head != "board":
		return "Collector"
	if VERBS.has(head):
		return VERBS[head]
	# A name alone stands on a door or on a thing to look at.
	return "Open" if with == "E" else words.split("   ")[0]


func take(said: Dictionary) -> void:
	key = said.key
	word = said.word
	share = said.share
	custom_minimum_size = SIZE * maxf(1.0, Options.text)
	size = custom_minimum_size
	queue_redraw()


func _draw() -> void:
	if key.is_empty():
		return
	var big := maxf(1.0, Options.text)
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	var font := P.font(700)
	var px := roundi(18 * big)
	var button := Controls.token(key)
	var side := 1 if button == "LMB" else 2 if button == "RMB" else 0
	var cap := 23.0 * big if side else maxf(28.0 * big, font.get_string_size(button, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(15 * big)).x + 15.0 * big)
	var room := size.x - cap - 42.0 * big
	var wide := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	while wide > room and px > 11:
		px -= 1
		wide = font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var middle := size.y * 0.5 - (2.0 if share >= 0.0 else 0.0)
	var x := (size.x - cap - 11.0 * big - wide) * 0.5
	if side:
		Show.mouse(self, Vector2(x + cap * 0.5, middle), side, 32.0 * big)
	else:
		Show.cap(self, Vector2(x + cap * 0.5, middle), button, false, roundi(15 * big))
	draw_string(font, Vector2(x + cap + 11.0 * big, middle + px * 0.36), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, P.IVORY)
	if share >= 0.0:
		var bar := Rect2(14, size.y - 8, size.x - 28, 3)
		draw_rect(bar, Color(P.IVORY, 0.16))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), P.TEAL_LIGHT)
