extends RefCounted
## Optional generated art, loaded at runtime only. Nothing here is preloaded, so the
## UI parses and runs in a checkout without assets/art/ and falls back to drawn icons.

const ITEMS_PATH := "res://assets/art/party-items.png"
const ITEMS_REFERENCE_SIZE := Vector2(1312, 1199)
# Quadrants of the party-items atlas (vacuum upper left, skate upper right,
# remote lower left, crown lower right) in reference pixels.
const ITEM_REGIONS := {
	"vacuum": Rect2(0, 0, 664, 580),
	"skate": Rect2(720, 0, 592, 580),
	"remote": Rect2(0, 580, 572, 619),
	"crown": Rect2(572, 610, 740, 589),
}

static var _items_texture: Texture2D
static var _items_checked := false
static var _item_cache := {}


## Returns an AtlasTexture for a party item, or null when the art is unavailable.
static func party_item(item: String) -> Texture2D:
	if _item_cache.has(item):
		return _item_cache[item]
	if not _items_checked:
		_items_checked = true
		if ResourceLoader.exists(ITEMS_PATH):
			_items_texture = load(ITEMS_PATH) as Texture2D
	var tex: AtlasTexture = null
	if _items_texture and ITEM_REGIONS.has(item):
		var scale := Vector2(_items_texture.get_size()) / ITEMS_REFERENCE_SIZE
		var r: Rect2 = ITEM_REGIONS[item]
		tex = AtlasTexture.new()
		tex.atlas = _items_texture
		tex.region = Rect2(r.position * scale, r.size * scale)
		tex.filter_clip = true
	_item_cache[item] = tex
	return tex
