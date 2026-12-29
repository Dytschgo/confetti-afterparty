extends RefCounted
## What the defeat card says about the last blow: its name, how he winds it up,
## and the answer. The clock marks the release during the fight. The card
## explains it afterwards. Answers are measured by boss_answers.gd and held
## to it by boss_lessons.gd. Left and right are the player's, facing him.

const Controls = preload("res://game/controls.gd")

## Blow: [name, what he does first, what helps, the answer as boss_answers.gd names it].
const BLOWS := {
	&"flick": ["the quick cut", "He crooks his wrist at his hip.", "Roll in through the cut. Watch for the return.", "roll in"],
	&"needle": ["the short stab", "The guard tucks into his ribs.", "Roll right as his elbow straightens.", "roll right"],
	&"lift": ["the rising cut", "The point drops to the paving.", "Roll in as the blade rises.", "roll in"],
	&"kick": ["the brass heel", "He leans back and lifts one knee.", "Roll back before the boot straightens.", "roll back"],
	&"snatch": ["the iron grip", "The empty glove opens above you.", "Roll back as his fingers close.", "roll back"],
	&"traverse": ["the guard counter", "He guards across his chest and slips sideways.", "Wait for the side step, then roll in.", "roll in"],
	&"false_hour": ["the false hour", "The glove lets go above his head.", "Wait for the sword to turn flat, then roll in.", "roll in"],
	&"stutter": ["the broken step", "His front foot checks the first lunge.", "Wait through the check. Roll right on the second step.", "roll right"],
	&"intercept": ["the stop-thrust", "He springs forward with the point up.", "Roll right before it levels. Drink while he recovers.", "roll right"],
	&"reap": ["the reverse sweep", "The point winds to the opposite side.", "Roll back as he turns. Stay outside the second pass.", "roll back"],
	&"impale": ["the running point", "His glove brushes the stones.", "Break sideways once the point is set.", "roll left"],
	&"wing_cut": ["the wing cut", "He banks under one wing.", "Roll in under the edge. Watch for a dive.", "roll in"],
	&"plummet": ["the bell drop", "He hangs above a downward point.", "Roll left as he drops. Jump the ring.", "roll left"],
	&"cleave": ["the wide cut", "His sword swings far out to the side.", "Roll in, through the blade, as it comes round.", "roll in"],
	&"backhand": ["the backhand", "He draws the sword behind his shoulder.", "Roll in as the blade comes forward.", "roll in"],
	&"overhead": ["the overhead chop", "His sword goes high over his head.", "Roll to the side as it falls.", "roll left"],
	&"thrust": ["the thrust", "He draws back with the point toward you.", "Roll to the side as he lunges.", "roll right"],
	&"spin": ["the spin", "He winds up low, then turns all the way round.", "Stay far off, or roll to your left as he turns.", "roll left"],
	&"leap": ["the leap", "He crouches deep, then jumps at you.", "Roll to the side as he comes down.", "roll left"],
	&"claw": ["the claw", "His empty hand draws back.", "Roll away when the glove comes forward.", "roll back"],
	&"retreat": ["the parting cut", "He ducks low, then cuts as he springs away.", "Let him go. Roll first, then follow.", "roll back"],
	&"dash": ["the winged charge", "His wings open and the point aims at you.", "Roll to your right as he takes off.", "roll right"],
	&"crane": ["a paper crane", "A ring of cranes gathers above his head.", "Shoot or cut them down, or roll as they reach you.", ""],
	&"shockwave": ["the ring on the floor", "It runs out from him along the stones.", "Jump as it reaches your feet.", ""],
	&"tidal": ["the paper wave", "It rolls out from him in circles.", "Jump each crest, or stand in one of its gaps.", ""],
}
## A roll begun this long before the blow landed was over too soon.
const EARLY_ROLL := 0.85


## `blow`: source, and how Nick stood: drinking, seen, locked, since_roll,
## breathless, swinging, firing, tonics, iframes.
static func slip(blow: Dictionary) -> String:
	if blow.get("drinking", false):
		return "You were drinking. Drink while he recovers."
	if not blow.get("seen", true) and not blow.get("locked", true):
		return Controls.say("Out of view. Press Tab to lock on.")
	var since := float(blow.get("since_roll", INF))
	if since > float(blow.get("iframes", 0.3)) and since < EARLY_ROLL and BLOWS.get(blow.get("source"), ["", "", "", ""])[3] != "":
		return "You rolled too soon. Wait until the blade moves."
	if blow.get("breathless", false):
		return "You were out of breath. Save some for a roll."
	if blow.get("swinging", false):
		return "You were mid-swing. Strike less, watch more."
	if blow.get("firing", false):
		return "You were still firing. Let go when he moves."
	var tonics := int(blow.get("tonics", 0))
	if tonics > 0:
		return "You still had %d Sun Tonic%s." % [tonics, "" if tonics == 1 else "s"]
	return ""


static func title(blow: Dictionary) -> String:
	if int(blow.get("signature", 0)) > 0:
		return "The Thirteenth Hour"
	if blow.get("chime", false):
		return "The Last Chime"
	return "Last blow: " + String(BLOWS[blow.source][0]) if BLOWS.has(blow.get("source")) else ""


## `hits`: how often each blow landed in this fight.
static func words(blow: Dictionary, hits: Dictionary) -> String:
	var entry: Array = BLOWS.get(blow.get("source"), [])
	if entry.is_empty():
		return ""
	var said := "%s %s" % [entry[1], entry[2]]
	if int(blow.get("signature", 0)) > 0:
		said = "Three diamonds. Turn through the wing, read the return, then dodge the dive and jump the ring."
	elif blow.get("chime", false):
		said = "Wait through both bells. Roll sideways as the hands meet at the diamond."
	elif blow.get("follow", false):
		said = "Two gold ticks warn of a second strike. " + entry[2]
	var mistake := slip(blow)
	if not mistake.is_empty():
		said += "\n" + mistake
	var worst: Variant = blow.source
	for id: Variant in hits:
		if BLOWS.has(id) and int(hits[id]) > int(hits.get(worst, 0)):
			worst = id
	if worst != blow.source and int(hits[worst]) >= 3:
		said += "\nMost hits came from %s: %d." % [BLOWS[worst][0], hits[worst]]
	return said
