extends RefCounted
## Connected campaign only. Apply after HUD.update, including in service rooms.
const HUD = preload("res://ui/hud.gd")
const Metal = preload("res://ui/ui_theme.gd")

# Both plates have room for 17 characters with comma grouping at 14 px. Keep small
# denominators exact, especially non-round capacities awarded by relics.
const WIDTH := 17
const MILLION := 1_000_000

static func _millions(n: int) -> String:
	@warning_ignore("integer_division")
	var whole := n / MILLION
	@warning_ignore("integer_division")
	var tenth := (n % MILLION) / 100_000
	return "%dM" % whole if not tenth else "%d.%dM" % [whole,tenth]

## The key rings add a few slots to the bag. On a bag of millions that is no
## number to read: 20,000,001 is twenty million.
const CRUMBS := 100

static func pair(value: int, limit: int, slot := false) -> String:
	if slot:
		limit = _round_bag(limit)
		value = mini(value,limit)
	var left := Metal.count(value)
	var right := Metal.count(limit)
	# The room of the whole floor decides, or the total changes its look halfway.
	var most := 2*right.length()+3 if not slot else left.length()+3+right.length()
	if most <= WIDTH or limit < MILLION:
		return left+" / "+right
	# Large campaign floors have exact whole-million goals. Keep every
	# pickup visible by abbreviating only the fixed side of the fraction.
	right = _millions(limit)
	if not slot and limit % MILLION == 0 and left.length()+3+right.length() <= WIDTH:
		return left+" / "+right
	# Either side of a compact bag can drop up to 99,999 pieces.
	# Count actual space near the limit even across a decimal boundary.
	if slot and value < limit and limit-value < 100_000:
		return Metal.count(limit-value)+" FREE"
	if value >= MILLION:
		left = _millions(value)
	if left == right and value < limit:
		return Metal.count(limit-value)+(" FREE" if slot else " LEFT")
	if slot and limit % 100_000 != 0:
		right += "+"
	return left+" / "+right

static func _round_bag(limit: int) -> int:
	return limit-limit % 100_000 if limit >= MILLION and limit % 100_000 < CRUMBS else limit

static func percent(cleaned: int, total: int) -> String:
	if cleaned <= 0 or total <= 0:
		return "0%"
	if cleaned*100 < total:
		return "<1%"
	@warning_ignore("integer_division")
	return "%d%%" % (mini(cleaned,total)*100/total)

static func apply(hud: HUD, cleaned: int, total: int, bag: int, capacity: int) -> void:
	if hud.cleaned_value.get_theme_font_size("font_size") != 14:
		hud.cleaned_value.add_theme_font_size_override("font_size",14)
	if hud.bag_value.get_theme_font_size("font_size") != 14:
		hud.bag_value.add_theme_font_size_override("font_size",14)
	hud.progress_pct.text = percent(cleaned,total)
	var left := total-cleaned
	var countdown := left == 1 or (total >= MILLION and left > 0 and left < 1000)
	hud.progress_caption.text = "%d LEFT" % left if countdown else "CLEANED"
	hud.cleaned_value.text = pair(cleaned,total)
	hud.bag_value.text = "FULL "+Metal.count(_round_bag(capacity)) if capacity>0 and bag>=capacity else pair(bag,capacity,true)
	hud.progress_panel.accessibility_name = "%s of %s cleaned, %s left" % [
		Metal.count(cleaned),Metal.count(total),Metal.count(total-cleaned)]
	hud.bag_panel.accessibility_name = "Bag %s of %s" % [Metal.count(bag),Metal.count(capacity)]
