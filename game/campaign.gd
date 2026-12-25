extends RefCounted
## One playthrough spans both save formats. The initial run keeps the original
## paths. Only a confirmed restart creates another folder, leaving earlier
## photos, hotel slots and Tour slots together and completely untouched.

const Ledger = preload("res://game/ledger.gd")
const Tour = preload("res://game/scale/tour.gd")

var root := ""
var base := ""
var hotel_path := ""
var tour_path := ""
var number := 0
var tour_ready := false
var _tour_slot := ""
var unreadable := false
var hotel_damaged := false
var tour_damaged := false
var recovery_blocked := false

static func latest_number(directory: String) -> int:
	var latest := 0
	if DirAccess.dir_exists_absolute(directory):
		for leaf in DirAccess.get_directories_at(directory):
			# An interrupted staging folder can never become the current game.
			if leaf.length() == 8 and leaf == "%08d" % leaf.to_int():
				latest = maxi(latest, leaf.to_int())
	return latest

func open(root_path: String, custom: bool, trial := false) -> void:
	root = root_path
	base = root_path.path_join("trial-campaigns" if trial else "campaigns")
	number = latest_number(base)
	hotel_path = root_path if number == 0 else base.path_join("%08d" % number)
	tour_path = hotel_path.path_join("grand-tour-v1") if custom or number > 0 else "user://grand-tour-v1"
	if trial:
		return
	var tour := Tour.new()
	tour_damaged = not tour.restore(tour_path)
	if tour_damaged:
		# A healthy hotel can still go through the rear doors. Never write
		# either slot of an unreadable Tour or silently recycle its name.
		tour_path = tour_path.path_join("recovered")
		tour = Tour.new()
		recovery_blocked = not tour.restore(tour_path)
	tour_ready = not recovery_blocked and tour.generation > 0
	if tour_ready:
		_tour_slot = tour_path.path_join("tour-%d.save" % (tour.generation % 2))

func check_hotel(ledger: Ledger) -> void:
	hotel_damaged = ledger.revision == 0 and (ledger.has_save_files() or number > 0)
	unreadable = (hotel_damaged or tour_damaged) and not (tour_ready or ledger.has_progress())
	# Old split saves can predate a deliberate crossing. The fan ending
	# alone does not make a parallel, older Tour the active campaign.
	# Ties favor the Tour. Title settings must preserve the last selection.
	if not tour_ready or not ledger.has_progress():
		return
	if ledger.route_known:
		tour_ready = ledger.prefer_tour
	elif not (ledger.campaign_started and ledger.ending):
		# The first lobby-only preview had no separate Tour button. If
		# its campaign reached the Tour, a later Settings save is harmless.
		var hotel_slot := hotel_path.path_join("shift-%d.save" % (ledger.revision % 2))
		tour_ready = FileAccess.get_modified_time(_tour_slot) >= FileAccess.get_modified_time(hotel_slot)

func mark_route(ledger: Ledger, in_hotel: bool, crossing: bool) -> void:
	ledger.route_known = crossing or not _tour_slot.is_empty()
	ledger.prefer_tour = crossing or (not in_hotel and tour_ready)

func warning() -> String:
	if unreadable:
		return "Save unreadable. Your files are safe. New Game starts separately."
	if hotel_damaged:
		return "Hotel save unreadable. Your Tour is safe. Settings are temporary."
	if recovery_blocked:
		return "Tour saves unreadable. Only the hotel is available."
	if tour_damaged:
		return "Original Tour unreadable. Using a separate Tour save."
	return ""

func has_progress(ledger: Ledger) -> bool:
	return not unreadable and (tour_ready or ledger.has_progress())

func restart(ledger: Ledger, seed_input: int, stress: int, packed_count: int) -> bool:
	# Commit by renaming a new folder only after the first checksum-verified
	# lobby slot is durable. A failed save never redirects Resume Game.
	if base.is_empty() or number >= 99999999 or DirAccess.make_dir_recursive_absolute(base) != OK:
		return false
	var path := base.path_join("%08d" % (number + 1))
	var staging := base.path_join(".new-%s" % Crypto.new().generate_random_bytes(8).hex_encode())
	if DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_absolute(staging) != OK:
		return false
	var fresh := Ledger.new()
	if not fresh.setup(seed_input, staging, stress, packed_count):
		return false
	fresh.settings = ledger.settings.duplicate()
	fresh.campaign_started = true
	return fresh.save_game() and DirAccess.rename_absolute(staging, path) == OK
