extends RefCounted
## What a player owns in a save, and the packed file of saves that older
## builds wrote. make_old_saves.gd fills it, old_saves.gd in focused/ opens it.
const Journey = preload("res://game/campaign/journey.gd")
const Activities = Journey.Activities
const PACK := "res://verify/fixtures/old_saves_36dc407.json.gz"
const SEED := 4819

## Everything here must still be there after an update.
static func of(j: Journey) -> Dictionary:
	var left := []
	var games := []
	for room in Journey.TOTALS.size():
		var data: Dictionary = j.rooms.get(str(room),{})
		left.append(j.hotel.fields[room].left if room < 2 else int(data.get("live",Journey.TOTALS[room])))
		games.append(Activities.bits(room,data))
	var hung: Dictionary = j.rooms.get("2",{})
	var skills := {}
	for id in j.kit.belt.IDS + Journey.Kit.Skills.plugin_ids():
		if j.kit.belt.skill_level(id):
			skills[id] = j.kit.belt.skill_level(id)
	var items: Array = j.kit.items.keys()
	items.sort()
	# Through JSON once, so a fact from a file equals a fact from a model.
	return JSON.parse_string(JSON.stringify({"room":j.current,"left":left,"games":games,
		"portraits":[int(hung.get("gallery_found",0)),int(hung.get("gallery_mask",0))],
		"cash":j.kit.cash,"bag":j.kit.count,"levels":j.kit.levels,"skills":skills,
		"sockets":j.kit.belt.equipped_ids(),"items":items,"visited":j.visited,
		"lifetime":j.milestone.lifetime,"medals":j.tour.medals,"works":j.factory_unlocked,
		"valley":j.valley_cleared,"boss":j.boss_defeated},"",true,true))

static func open(folder: String) -> Journey:
	var campaign := Journey.Campaign.new()
	campaign.open(folder,true)
	var hotel := Journey.Ledger.new()
	if not hotel.setup(SEED,campaign.hotel_path):
		return null
	campaign.check_hotel(hotel)
	var j := Journey.new()
	j.collection = true
	return j if j.open(campaign,hotel) and not j.blocked else null

## The rooms repeat in every save, so each long string is stored once.
static func pack(saves: Dictionary, path: String) -> void:
	var blobs := {}
	var long := RegEx.create_from_string("\"[A-Za-z0-9+/=]{400,}\"")
	for name in saves:
		var text: String = saves[name].text
		for hit in long.search_all(text):
			var raw := hit.get_string().trim_prefix("\"").trim_suffix("\"")
			blobs["@"+raw.sha256_text().left(16)+"@"] = raw
		for key in blobs:
			text = text.replace(blobs[key],key)
		saves[name].text = text
	var bytes := JSON.stringify({"blobs":blobs,"saves":saves},"",false,true).to_utf8_buffer()
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_32(bytes.size())
	f.store_buffer(bytes.compress(FileAccess.COMPRESSION_GZIP))
	f.close()

static func unpack(path := PACK) -> Dictionary:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f:
		return {}
	var size := f.get_32()
	var data: Dictionary = JSON.parse_string(f.get_buffer(f.get_length()-4).decompress(size,FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	for name in data.saves:
		for key in data.blobs:
			data.saves[name].text = data.saves[name].text.replace(key,data.blobs[key])
	return data.saves

## Put one packed save where the game looks for it.
static func place(save: Dictionary, folder: String) -> void:
	var root := folder.path_join(Journey.Records.ROOT)
	DirAccess.make_dir_recursive_absolute(root)
	var f := FileAccess.open(root.path_join(save.file),FileAccess.WRITE)
	f.store_buffer(save.text.to_utf8_buffer())
	f.close()

## Sweeps a hall to this share without its scene, and fills the bag a bit.
static func clean(j: Journey, room: int, share: float) -> bool:
	var total: int = Journey.TOTALS[room]
	if room < 2:
		var field = j.hotel.fields[room]
		var ids := PackedInt32Array()
		for id in total:
			if field.alive[id] and total-field.left+ids.size() < int(total*share):
				ids.append(id)
		var into := mini(ids.size(),maxi(0,(j.kit.capacity()-j.kit.count)*2/3))
		field.remove(ids,ids.size())
		j.kit.deposit_hotel(into,room)
		if share < 1.0 and room == 1:
			j.earn("skate")
		if share == 1.0 and room == 1:
			j.earn("remote")
		j.tick(0.25)
		return j.sync()
	var f := Journey.Field.new()
	if not f.setup_hall(room-2,0,j.rooms.get(str(room),{}),true,true):
		return false
	if f.has_method("land_all"):
		f.land_all()
	var n := int(total*share)-(total-f.live_count)
	var left := n
	for i in f.remaining.size():
		var k := mini(left,f.remaining[i])
		f.remaining[i] -= k
		f.live_count -= k
		left -= k
	var bag := mini(n,maxi(0,(j.kit.capacity()-j.kit.count)*2/3))
	if bag and not j.tour.collect(bag):
		return false
	j.tour.removed += n-bag
	if f.live_count == 0:
		j.tour.medals |= 1 << (room-2)
	j.tick(0.25)
	var snap := f.snapshot()
	if room == 2:
		snap.gallery_found = 7 if share == 1.0 else 3
		snap.gallery_mask = 7 if share == 1.0 else 1
	if share == 1.0:
		snap.lost_key = room in [8,10,7]
	if room in Journey.Activities.DIRECT or Journey.Activities.PARTS.has(room):
		snap[Journey.Activities.field(room)] = 3 if share == 1.0 else 1
	return j.sync(snap)
