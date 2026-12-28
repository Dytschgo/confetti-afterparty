extends VBoxContainer
## The one place for news, under the boosts on the left: an icon, a few words
## and, where a key helps, the key itself. It wears the same pill as a boost.
##
## The game speaks in whole sentences (`g.notice`). `read()` turns one into an
## icon and a short title, so every room, test and save keeps its words.

const P := preload("ui_theme.gd")
const Glyph := preload("glyph.gd")
const Controls := preload("res://game/controls.gd")
const Options := preload("res://game/options.gd")
const WIDTH := 248.0
# The game owns the lifetime of a message. This only guards against one that never clears.
const LONGEST := 8.0

## Sentence, icon, title, detail. "" as an icon: nothing to show, the player
## sees it anyway (a boost has its own pill, a cast its own number).
const RULES := [
	["^Bag full", "bag!", "Bag full", "[R] Find the station"],
	["^Unload cancelled", "bag!", "Stay at the station", ""],
	["^(Bin|Bag is|Bag) empty", "bag", "Bag empty", ""],
	["^(Sell|Unload) at the (cleanup )?station", "bag!", "Sell first", "[R] Find the station"],
	["Unload at the station before leaving", "bag!", "Sell first", ""],
	["^R  Find the cleanup station", "pin", "Station", "[R] Find it"],
	["^Cleanup station   ·   (.*)", "pin", "Station", "$1"],
	["^Nearest scrap   ·   (.*)", "find", "Nearest scrap", "$1"],
	["Room clear\\W+\\+(\\S+)", "check", "Room clear", "+$1"],
	["^Room clear", "check", "Room clear", ""],
	["^(.+?) complete\\b", "check", "$1", "Done"],
	["^Shortcut open", "train", "Shortcut open", "[G] Station"],
	["^(?:On return: d|D)ouble pay", "cash", "Double pay", ""],
	["^Gold Star finish", "star", "Gold Star", ""],
	["^(.+?) unlocked\\b", "gift", "$1", "Unlocked"],
	["(\\d+) crystals", "star", "$1 crystals", ""],
	["^Replay complete", "check", "Done", ""],
	["^(Room|Floor) clean$", "check", "$1 clean", ""],
	["^Perfect clear", "star", "Perfect clear", ""],
	["^Last scraps", "broom", "Last scraps", "They come to you"],
	["^Door open", "door", "Door open", ""],
	["^(The After Hours) is open", "door", "After Hours open", ""],
	["^(?:Sweep|Clean) (\\S+) (?:more for|to open)", "lock", "$1 to go", ""],
	["^(\\S+) (?:pieces )?left(?: for (.*))?$", "lock", "$1 left", "$2"],
	["^(.+?)\\W+(\\S+) left$", "lock", "$2 left", "$1"],
	["^Clean (\\S+) scraps? and hang (\\S+) portraits?", "lock", "$1 scraps left", "$2 portraits to hang"],
	["^Clean (\\S+) scraps? for (.*)", "lock", "$1 left", "$2"],
	["^Achievement\\W+(.*)", "trophy", "$1", ""],
	["^Find   ·   Unlock with 1 SP", "lock", "Find Paper", "[B] 1 skill point"],
	["^Find Paper\\W+Available", "lock", "Find Paper", "[B] Supplies"],
	["^Empty slot", "lock", "Empty slot", "[B] Supplies"],
	["^(.+?)\\W+Unlock in Supplies", "lock", "$1", "[B] Unlock"],
	["^Keep sweeping to charge ?(.*)", "bolt", "Not charged yet", "Keep sweeping"],
	["^(.+) ready in (\\d+) s", "clock", "$1", "Ready in $2 s"],
	["^Aim at paper", "find", "Aim at paper", ""],
	["^No (exposed |more )?paper", "find", "No paper left", ""],
	["^No paper nearby", "find", "No paper nearby", ""],
	["^Use (.+) on the main floor", "warning", "$1", "Main floor only"],
	["^Step off to use (.+)", "warning", "$1", "[V] Step off first"],
	["^Step off to find a game", "game", "Find a game", "[V] Step off first"],
	["^Uncover all three seals", "lock", "Still locked", "Uncover three seals"],
	["^Follow the arrow", "arrow", "Follow the arrow", ""],
	["^(.+?)\\W+Unavailable$", "warning", "$1", "Not now"],
	["^(Activity unavailable|Station route blocked)", "warning", "Not possible now", ""],
	["^(Unsaved|Save failed)", "save!", "Not saved", "[Esc] Retry"],
	["^Could not save", "save!", "Not saved", ""],
	["^Tour saves unreadable", "save!", "Tour save unreadable", "Your hotel is safe"],
	["^Walk to a game", "game", "Find a game", "[E] Play"],
	["^No finds yet", "gift", "No finds yet", ""],
	["^Disco Skate", "gift", "Disco Skate", ""],
	["^Stage Remote", "gift", "Stage Remote", ""],
	["^The demo sold .*\\+(\\S+)", "cash", "+$1", "Sold for you"],
	["^In the spotlight", "", "", ""],
	["^Pace kart", "game", "Pace kart", "It clears a lane"],
	["^Multiball", "game", "Multiball!", "It clears a lane"],
	["^All clear.*(\\$\\S+)", "cash", "+$1", "From the crowd"],
	["^In time!.*?(\\$\\S+)", "cash", "+$1", "In time: double"],
	["^Clear   ·   (\\$\\S+)", "cash", "+$1", "In the pot"],
	["^The crowd wants", "note", "Encore!", ""],
	["^One last time", "note", "Last encore!", ""],
	["^The (.+ train) brings (\\S+ \\S+) pieces", "train", "The $1", "+$2 pieces"],
	["^The northern lights bring (\\S+ \\S+)", "paper", "Northern lights", "+$1 pieces"],
	["^Three columns of light hold (\\S+ \\S+)", "paper", "Three columns", "+$1 pieces"],
	["^The clock strikes (\\w+)", "clock", "The clock strikes $1", "Paper from the sky"],
	["^Another load", "paper", "More paper!", ""],
	["^The (tide|water) took", "wave", "Lost to the tide", ""],
	["^(.+)   ·   Bonus (\\S+)", "cash", "+$2", "$1"],
	["^Full bloom", "star", "Full bloom", ""],
	["^(.+?): (.+) pieces aboard\\W+(\\S+)$", "ship", "$1", "+$3"],
	["^The (baggage belt|crane|tide) (.*)", "ship", "$1", "$2"],
	["^Night Key   ·   Aimed", "key", "Night Key", "Skills reach 1 m farther"],
	["^Night Key forged", "key", "Night Key", ""],
	["^Night Key", "key", "Night Key", ""],
	["^Sunfire   ·   Gold.*(\\$\\S+)", "flame", "Sunfire", "[B] Gold rings $1"],
	["^Sunfire", "flame", "Sunfire", ""],
	["Riptide (\\$\\S+)", "wave", "Riptide", "[B] $1"],
	["^Riptide", "wave", "Riptide", ""],
	["Supplies   ·   (?:Finish|Fit) (Motor .*)", "gear", "$1", "[B] Ready"],
	["^Clock linked", "clock", "Clock linked", "Skills reach 1 m farther"],
	["^Lens fitted", "clock", "Lens fitted", "Sweep the gold stars"],
	["^Glasshouse Express", "train", "Glasshouse Express", ""],
	["^Station stop.*E", "train", "Station", "[E] Unload"],
	["^Port mail", "ship", "Port Mail", ""],
	["^Paper is your ammo", "sword", "Paper is ammo", ""],
	["^\\d+ shots: enough", "check", "Enough for the fight", "More still counts"],
	["^Low graphics", "gear", "Low graphics", "From the next area on"],
	["^Brake", "train", "Brake first", ""],
	["^W/S  Drive", "train", "Rail Collector", "[W/S] Drive  [A/D] Steer  [Space] Brake  [LMB] Sweep"],
	["^V  Board", "train", "Rail Collector", "[V] Board"],
	["^V  Step off", "train", "Rail Collector", "[V] Step off"],
	["^Guest 101", "key", "Guest 101", "[G] East gallery"],
	["^G   ·   Resume", "key", "Guest 101", "[G] East gallery"],
	["^[ABC]   ·   (.*)", "find", "$1", ""],
	["^(Move closer|Step closer) to sell", "bag", "Step closer to sell", ""],
	["^Move closer\\W+(.*)", "pin", "Step closer", "$1"],
	["^Look down", "find", "Look down", "Paper at your feet"],
	["^Aim closer", "find", "Aim at your feet", ""],
	["^Move to fresh paper", "broom", "Find fresh paper", ""],
	["^Master Detonator.*(\\d) / 4", "lock", "Detonator", "$1 of 4 armed"],
	["^\\w+   ·   .* deployed$", "", "", ""],
	["^.+ · .+ · .*drones? deployed$", "", "", ""],
]
## Words that pick an icon for every sentence without a rule of its own.
const ICONS := [
	["\\bsave|disk", "save"], ["\\bkey\\b|guest", "key"], ["\\block|\\bseal", "lock"], ["blocked|cannot|too little", "warning"], ["^look", "find"],
	["station|unload|bag", "bag"], ["crucible|foundry|sun|fire", "flame"], ["tide|wave|shell|whale", "wave"], ["wind|arctic", "wind"],
	["orbit|clock|lens|star", "clock"], ["train|express|rail|kart", "train"], ["liner|ship|port|crane", "ship"],
	["portrait|gallery|case", "find"], ["crowd|encore|dance|music", "note"], ["light|sky|gold", "star"],
	["door|exit|gate|open", "door"], ["pieces|paper|scrap", "paper"], ["\\$", "cash"], ["motor|upgrade|fitted|level", "gear"],
]

static var _rules := []
static var _icons := []
static var _spaces: RegEx
static var _hint: RegEx
static var _known := {}

## The words the game last sent, whole. The pill shows the short form.
var words := ""
var note: Toast
var still := false
var _tips := {}


func _init() -> void:
	name = "ToastStack"
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", 6)
	note = Toast.new()
	note.name = "NoticePanel"
	note.hide()
	add_child(note)


## Icon, title, detail. `loud` for something that went wrong.
static func read(text: String) -> Dictionary:
	if _known.has(text):
		return _known[text]
	if _rules.is_empty():
		for rule: Array in RULES:
			_rules.append([RegEx.create_from_string(rule[0]), rule])
		for rule: Array in ICONS:
			_icons.append([RegEx.create_from_string("(?i)" + rule[0]), rule[1]])
		_spaces = RegEx.create_from_string("\\s+·\\s+|\\s{3,}|: ")
		_hint = RegEx.create_from_string("^([A-Z])(?:  | to | for )(\\S.*)$")
	var said := {}
	for entry: Array in _rules:
		var hit: RegExMatch = entry[0].search(text)
		if hit:
			var rule: Array = entry[1]
			said = _made(rule[1], _fill(rule[2], hit), _fill(rule[3], hit))
			break
	if said.is_empty() and not text.is_empty():
		var parts: PackedStringArray = _spaces.sub(text.trim_suffix("."), "|", true).split("|", false)
		var icon := "guide"
		for entry: Array in _icons:
			if entry[0].search(text):
				icon = entry[1]
				break
		var rest := PackedStringArray()
		for part: String in parts.slice(1):
			var key := _hint.search(part)
			rest.append("[%s] %s" % [key.get_string(1), key.get_string(2).capitalize() if key.get_string(2).length() < 4 else key.get_string(2)[0].to_upper() + key.get_string(2).substr(1)] if key else part)
		var detail := "  ".join(rest)
		said = _made(icon, parts[0] if parts.size() else "", detail.left(1).to_upper() + detail.substr(1))
		said.loud = icon == "warning"
	if said.is_empty():
		said = _made("", "", "")
	if _known.size() > 400:
		_known.clear()
	_known[text] = said
	return said


static func _made(icon: String, title: String, detail: String) -> Dictionary:
	return {"icon":icon.trim_suffix("!"), "title":title.strip_edges(), "detail":detail.strip_edges(), "loud":icon.ends_with("!") or icon in ["lock", "warning"]}


static func _fill(words_in: String, hit: RegExMatch) -> String:
	var parts := words_in.split("$")
	var made := parts[0]
	for part in parts.slice(1):
		made += hit.get_string(int(part[0])) + part.substr(1)
	return made


## The game's message, "" when it is over.
func say(text: String) -> void:
	words = text
	var said := read(text) if text else {}
	if said.is_empty() or said.title.is_empty():
		note.leave()
		return
	note.take(said, still)
	note.left = LONGEST


## What stands near the prompt while the player stands there: {id: said}.
func tips(list: Dictionary) -> void:
	for id: String in _tips.keys():
		if not list.has(id):
			(_tips[id] as Toast).leave()
			_tips[id].name = "Gone"
			_tips.erase(id)
	for id: String in list:
		var tip: Toast = _tips.get(id)
		if tip == null:
			tip = Toast.new()
			tip.passing = true
			add_child(tip)
			tip.name = "Tip"
			_tips[id] = tip
		tip.take(list[id], still)


## The player took up the controller or chose a text size.
func refresh() -> void:
	for toast: Toast in find_children("*", "", false, false).filter(func(node: Node) -> bool: return node is Toast):
		toast.fit()


## One pill. Also used on its own for skill points.
class Toast extends Control:
	const HIGH := 50.0
	const TEXT_X := 54.0
	const EDGE := Color("4fb5b0")
	var said := {}
	## Removed when it is over, instead of kept for the next message.
	var passing := false
	var left := INF
	var born := 0.0
	var fade := 1.0
	var leaving := false
	var _plate := P.A.glass("tool_plate")
	var _calm := false
	var _title: PackedStringArray = []
	var _detail := []
	var _px := 13

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		size_flags_horizontal = SIZE_SHRINK_BEGIN

	func take(what: Dictionary, calm := false) -> void:
		_calm = calm
		if what == said and visible and not leaving:
			return
		var fresh: bool = not visible or leaving or said.get("title", "") != what.title
		said = what
		leaving = false
		fade = 1.0
		if fresh:
			born = 1.0 if calm else 0.0
		fit()
		show()
		set_process(true)

	func leave() -> void:
		if visible:
			leaving = true
			if _calm or not is_inside_tree():
				_over()

	func _over() -> void:
		hide()
		if passing:
			queue_free()

	func ink() -> Color:
		if said.get("loud", false):
			return P.CORAL
		return P.AMBER if said.get("icon", "") in ["star", "trophy", "cash", "gift", "crown", "key"] else P.TEAL_LIGHT

	func _process(delta: float) -> void:
		if not visible:
			return
		born = minf(1.0, born + delta / 0.24)
		left -= delta
		if left <= 0.0:
			leaving = true
		if leaving:
			fade -= delta / 0.3
			if fade <= 0.0:
				_over()
		if born < 1.0 or leaving:
			queue_redraw()

	## Breaks the words into lines and takes the height they need.
	func fit() -> void:
		if said.is_empty():
			return
		var big := maxf(1.0, Options.text)
		_px = roundi(13 * big)
		var wide := WIDTH * big
		var room := wide - TEXT_X * big - 16.0
		var title: String = Controls.say(said.title).to_upper()
		_title = _wrap(P.font(700, false, 1), title, _px, room)
		_detail = _pieces(Controls.say(said.detail) if not "[" in said.detail else said.detail, room)
		var lines := 1 if _detail.size() else 0
		for piece: Dictionary in _detail:
			lines = maxi(lines, piece.line + 1)
		custom_minimum_size = Vector2(wide, maxf(HIGH * big, 13.0 * big + _title.size() * 17.0 * big + lines * 20.0 * big))
		size = custom_minimum_size
		_plate.radius = 25.0 * big
		accessibility_name = "%s. %s" % [said.title, said.detail]
		queue_redraw()

	func _wrap(font: Font, text: String, px: int, room: float) -> PackedStringArray:
		var lines := PackedStringArray()
		var line := ""
		for word in text.split(" ", false):
			var longer := word if line.is_empty() else line + " " + word
			if not line.is_empty() and font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
				lines.append(line)
				line = word
			else:
				line = longer
		if not line.is_empty():
			lines.append(line)
		return lines

	## "[B] Supplies" becomes a key and a word; words wrap one by one.
	func _pieces(text: String, room: float) -> Array:
		var made := []
		var font := P.font(550)
		var x := 0.0
		var line := 0
		for hit in RegEx.create_from_string("\\[([^\\]]+)\\]|[^\\s\\[]+").search_all(text):
			var key := hit.get_string(1)
			if key:
				key = Controls.token(key)
			var word := key if key else hit.get_string()
			var wide := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, _px).x
			if key:
				wide = maxf(20.0, P.font(700).get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, _px - 1).x + 10.0)
			if x > 0.0 and x + wide > room:
				x = 0.0
				line += 1
			made.append({"key":not key.is_empty(), "text":word, "x":x, "wide":wide, "line":line})
			x += wide + (7.0 if key else 6.0 if "[" in text else 4.0)
		return made

	func _draw() -> void:
		var pop := 1.0 - pow(1.0 - born, 3.0)
		var alpha := pop * clampf(fade, 0.0, 1.0)
		if alpha <= 0.0 or said.is_empty():
			return
		var big := maxf(1.0, Options.text)
		var tint := ink()
		draw_set_transform(Vector2(-(1.0 - pop) * 18.0, 0.0))
		var edge := EDGE.lerp(tint, 0.35)
		_plate.line_top = Color(edge, 0.9)
		_plate.line_bottom = Color(edge, 0.45)
		_plate.modulate.a = alpha
		draw_style_box(_plate, Rect2(Vector2.ZERO, size))
		var well := Vector2(25.0 * big, size.y * 0.5)
		draw_circle(well, 21.0 * big, Color(P.GRAPHITE_DEEP, alpha), true, -1, true)
		draw_circle(well, 21.0 * big, Color(tint, 0.75 * alpha), false, 2.0, true)
		if said.get("key", ""):
			var button := Controls.token(said.key)
			var px := roundi((17.0 if button.length() < 3 else 11.0) * big)
			draw_string(P.font(700), well + Vector2(-20.0 * big, px * 0.36), button, HORIZONTAL_ALIGNMENT_CENTER, 40.0 * big, px, Color(P.IVORY, alpha))
		else:
			Glyph.paint(self, said.icon, Rect2(well - Vector2(12, 12) * big, Vector2(24, 24) * big), Color(tint, alpha))
		var lines := 1 if _detail.size() else 0
		for piece: Dictionary in _detail:
			lines = maxi(lines, piece.line + 1)
		var high := (_title.size() * 17.0 + lines * 20.0) * big
		var y := (size.y - high) * 0.5
		var x := TEXT_X * big
		var font := P.font(700, false, 1)
		for line in _title:
			draw_string(font, Vector2(x, y + 13.0 * big), line, HORIZONTAL_ALIGNMENT_LEFT, -1, _px, Color(P.IVORY, alpha))
			y += 17.0 * big
		for piece: Dictionary in _detail:
			var at := Vector2(x + piece.x, y + piece.line * 20.0 * big)
			if piece.key:
				var cap := StyleBoxFlat.new()
				cap.bg_color = Color(Color("12424b"), alpha)
				cap.border_color = Color(P.STEEL, alpha)
				cap.set_border_width_all(1)
				cap.set_corner_radius_all(5)
				cap.anti_aliasing_size = 0.6
				draw_style_box(cap, Rect2(at + Vector2(0, 1), Vector2(piece.wide, 18.0 * big)))
				draw_string(P.font(700), at + Vector2(0, 14.5 * big), piece.text, HORIZONTAL_ALIGNMENT_CENTER, piece.wide, _px - 1, Color(P.IVORY, alpha))
			else:
				draw_string(P.font(550), at + Vector2(0, 14.5 * big), piece.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _px, Color(P.STEEL_LIGHT, alpha))
		draw_set_transform(Vector2.ZERO)
