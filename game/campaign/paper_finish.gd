extends RefCounted
## Paper finishes belong to locations, never to the order in which the player
## visits them. This table uses the original room IDs (including the hotel).
## GOLD through DRAFT also occupy the eight signed packet tags in ridge.gdshader.
enum { PLAIN, GOLD, FROST, DAMP, ARC, ORBIT, HEAT, TIDE, DRAFT, STATIC_CLING, PRISM }
const ROOMS := [PLAIN,STATIC_CLING,GOLD,FROST,DAMP,ARC,ORBIT,PRISM,HEAT,TIDE,DRAFT]
const AURORA := [GOLD,FROST,ARC,ORBIT]
const PATCH := 3.4
const Train = preload("res://game/scale/deliveries/express_recipe.gd")
const Sea = preload("res://game/scale/deliveries/tidal_recipe.gd")
const Paper = preload("res://game/buried/packed_pile_view.gd")
const INK := [
	Color("72ffde"),Color("ffdf66"),Color("abe2ff"),Color("71e8f4"),Color("f89aff"),
	Color("b7b1ff"),Color("ff995b"),Color("40e9d6"),Color("ffe3a2"),Color("cda4ff")]
const NAMES := ["","Sunburst","Frost","Damp paper","Live wire","Low gravity","Embers","Waterlogged","Slipstream","Static"]
const HINTS := ["","Sweep for a pull bonus","Hold to crack","Hold to peel","Chain nearby piles",
	"Longer reach","Catch the updraft","Hold to lift","Follow the trail","Lifts in clusters"]

## One cached byte per physical column, including empty delivery beds. The
## contour is sampled in world space after the furniture remap. The same
## contours work for sparse individual scraps in the hotel.
var tags := PackedByteArray()
var room := 0
var salt := 0
var family := PLAIN
var renews := false
var loft_time := 0.0
var updraft := 0.0
var arc_sites := PackedVector2Array()
const BAND_SIZE := 8192
var _bands: Array[Array] = []

func _init(venue := 0, seed_value := 0) -> void:
	room = venue
	salt = seed_value % 1009
	family = ROOMS[room]
	renews = family in [TIDE,DRAFT]

func paint(centers: PackedVector2Array, starts := PackedInt32Array(), hands := 1,
		delivered := 0, recipe: RefCounted = null, key := Vector2.INF) -> void:
	# Each worker owns its output. Joining in row order also keeps the
	# tie-break order for electrical relays stable across machines.
	var bands := ceili(centers.size()/float(BAND_SIZE))
	_bands.resize(bands)
	var render_band := _paint_band.bind(centers,starts,delivered if renews else 0,recipe,key)
	if hands>1 and bands>1:
		var job := WorkerThreadPool.add_group_task(render_band,bands,hands,true,"Paper finishes")
		WorkerThreadPool.wait_for_group_task_completion(job)
	else:
		for band in bands:
			render_band.call(band)
	tags.clear()
	arc_sites.clear()
	var electrodes := {}
	for band in _bands:
		tags.append_array(band[0])
		electrodes.merge(band[1])
	for tile: Vector2i in electrodes:
		arc_sites.append(_center(tile))
	_bands.clear()

func _paint_band(band: int, centers: PackedVector2Array, starts: PackedInt32Array,
		delivered: int, recipe: RefCounted, key: Vector2) -> void:
	var begin := band*BAND_SIZE
	var end := mini(begin+BAND_SIZE,centers.size())
	var ink := PackedByteArray()
	ink.resize(end-begin)
	var sites := {}
	var sparse := not starts.is_empty()
	for c in range(begin,end):
		# Respect reserved floor. Held deliveries have an ID range even
		# when their entire column is still empty at the first visit.
		if sparse and starts[c+1]==starts[c]:
			continue
		var p := centers[c]
		# A checkpoint treats airborne loads as landed. Replay only enough
		# delivery history to find the last surface that reached this cell.
		var layer := 0
		if delivered and p.distance_squared_to(key)>=1.44:
			for wave in range(delivered-1,-1,-1):
				if floori((starts[c+1]-starts[c])*recipe.share(wave,p))>0 or \
						(family==DRAFT and wave==Train.MAIL and recipe.bare(p)):
					layer = wave+1
					break
		var kind := sample(p,layer)
		ink[c-begin] = kind
		if kind == ARC or (family == PRISM and kind != PLAIN):
			# Retain just one centre per electrode. Relays check current
			# heights and shutters at the time of a strike. Aurora's
			# four colours all conduct, but only live wire starts a chain.
			sites[tile_at(p)] = true
	_bands[band] = [ink,sites]

static func tile_at(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x/PATCH),floori(p.y/PATCH))

func _center(tile: Vector2i) -> Vector2:
	var n := (tile.x*1597+tile.y*3571+salt)*127
	n = (n ^ (n>>7))*151
	return (Vector2(tile)+Vector2(0.5,0.5))*PATCH + Vector2((n & 63)-31,(n>>6 & 63)-31)*0.011

static func rail(p: Vector2, layer: int) -> float:
	# A coach gust follows the open doors, shifts across the west wing,
	# then settles on the mail heaps on the last visit.
	var pitch := Train.DOOR_PITCH if layer==1 else Train.HEAP_PITCH
	var x: float = Train.DOORS[0] if layer==1 else Train.HEAP
	if layer==Train.WEST+1:
		x -= 1.1
	return x + roundf((p.x-x)/pitch)*pitch + 0.26*sin(0.77*p.y+0.9+layer*1.65)

func sample(p: Vector2, layer := 0) -> int:
	if family == PLAIN:
		return PLAIN
	if family == DRAFT:
		var half_width := 0.74 if layer==1 else 0.65
		if layer==Train.MAIL+1:
			half_width = 0.51
		return DRAFT if absf(p.x-rail(p,layer)) < half_width+0.11*sin(p.y*2.1+p.x) else PLAIN
	if family == TIDE:
		# Follow the recipe's actual ridges. The second tide fills the
		# troughs. The last two leave concentric rings around the tank.
		var angle := Sea.reach(0,p)*TAU/Sea.LINES+0.6*sin(p.y*0.55)
		if layer>=Sea.SPRING+1:
			angle = p.distance_to(Sea.HUB)*TAU/Sea.LINES+0.7*sin(p.x*0.5+p.y*0.3)
		# The wet edge trails each ridge by half a metre. Centring the
		# wet patch on the heaviest deposit slows the entire new load.
		var ripple := cos(angle-1.1) if layer==0 else sin(angle+1.19)*(1.0 if layer%2 else -1.0)
		var crest := 0.61 if layer==0 else 0.755
		return TIDE if ripple>crest+0.09*sin(p.x*0.21+p.y*0.83) else PLAIN
	var tile := tile_at(p)
	var offset := p-_center(tile)
	# Reject the dry corners before evaluating the ragged outer edge.
	if offset.length_squared()>1.55:
		return PLAIN
	var edge := 1.0+0.12*sin(4.3*p.x+2.5*p.y)+0.08*cos(2.8*p.x-5.2*p.y)
	if offset.length_squared()>edge*edge:
		return PLAIN
	if family == PRISM:
		return AURORA[(tile.x+tile.y*2+salt)&3]
	return family

static func stuck(kind: int) -> bool:
	return kind==FROST or kind==DAMP or kind==TIDE

static func airborne(kind: int) -> bool:
	return kind==ORBIT or kind==HEAT

# Mirror the top fold in finish_fold(). Only the ray and the handful of
# visible flight origins sample it on CPU. The banks beneath stay solid.
func lift(kind: int, id: int, seed_value: int, p: Vector2) -> float:
	if loft_time<=0.0 or not airborne(kind):
		return 0.0
	var phase := float(Paper._hash(id ^ (seed_value & 0x7fffffff)) & 1023)/1023.0
	if phase>=0.22:
		return 0.0
	var angle := loft_time*(3.5 if kind==HEAT else 1.6)+phase*TAU*2.0+p.x*1.35+p.y*1.15
	var height := 0.33+0.11*updraft if kind==HEAT else 0.46
	return 0.055+(0.5-0.5*cos(angle))*height
