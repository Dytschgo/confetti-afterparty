extends RefCounted
## Which moments the Cleaner and the Narrator speak about.
## OFF keeps individual lines silent. EVERY thins repeated requests.
## A request still needs a free turn on the shared clock.

## "speaker/line" or "speaker/category" -> why it is quiet.
const OFF := {
	# From the detonator to the first blow the entrance belongs to the score.
	"narrator/story_valley_detonator": "plays over the factories falling",
	"cleaner/story_valley_detonate": "plays over the giant rising",
	"narrator/boss_intro": "plays over the boss entrance",
	"cleaner/boss_intro": "plays over the boss entrance",
	"narrator/boss_phase2": "plays over the wings opening",
	"cleaner/boss_phase2": "plays over the wings opening",
	# One moment, one voice: the other speaker already covers these.
	"narrator/boss_hit": "the Cleaner has just said it",
	"narrator/boss_danger": "the Cleaner has just said it",
	"narrator/story_valley_arrive": "the Cleaner has just said it",
	"narrator/dance_aside": "the Cleaner has just said it",
	"narrator/upgrade": "the first vacuum already has two lines",
	"narrator/room": "a hall already opens with two lines",
	"narrator/clear": "the Cleaner closes the room",
	"narrator/game": "the Cleaner enjoys the game himself",
}
## Reactions that come up often speak on the first of every so many.
const EVERY := {"narrator/boost": 2}

static func on(speaker: String, id: StringName) -> bool:
	return not OFF.has(speaker + "/" + str(id))

## Counts one more of these in `heard` and says whether it is spoken.
static func turn(speaker: String, id: StringName, heard: Dictionary) -> bool:
	var key := speaker + "/" + str(id)
	if OFF.has(key):
		return false
	var count := int(heard.get(key, 0))
	heard[key] = count + 1
	return count % int(EVERY.get(key, 1)) == 0

## One clock per visit, shared by both voices and the travelling gallery.
## Measure silence after the player actually finishes, including a skipped clip.
const ANSWER_GAP := 2.0
const PAIR_BREAK := 8.0
var rng := RandomNumberGenerator.new()
var silent := INF
var rest := 0.0
var hold_guidance := false
var _talking := false
var _run := 0

func observe(delta: float, talking: bool) -> void:
	if talking and not _talking:
		_run = 1 if silent >= PAIR_BREAK else _run + 1
		rest = rng.randf_range(65.0,90.0)
	if talking or _talking:
		silent = 0.0
	else:
		silent += delta
		if silent >= rest:
			hold_guidance = false
	_talking = talking

func optional() -> bool:
	return not _talking and silent >= rest

# Leave an event the first chance to speak as a quiet stretch ends.
func ambient() -> bool:
	return optional() and silent >= rest + 9.0

func guidance() -> bool:
	return not hold_guidance and not _talking and silent >= (PAIR_BREAK if _run >= 2 else ANSWER_GAP)
