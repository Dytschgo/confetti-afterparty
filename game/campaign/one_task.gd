extends RefCounted
## "One instruction at a time" as code. The goal line holds the one thing to do
## now. A message or prompt may add a fact, but it never says the goal again
## and never sends the player somewhere else.

## Who speaks first when several things could be the goal.
enum Rank {EVENT, PRIZE, JOB}
const Controls = preload("res://game/controls.gd")
const SMALL := ["the","a","an","to","of","in","is","it","at","on","for","and","or","with","your","you","all","this","that",
	"up","now","here","there","from","by","into","its","are","comes","come","coming","arriving"]
## Words that start an instruction. A receipt or a fact starts with something else.
const VERBS := ["aim","board","brake","call","chain","choose","claim","clean","clear","collect","drive","enter","equip","face","find",
	"follow","get","go","grab","hang","hold","leave","load","look","move","open","pick","play","press","pump","return","ride","sell",
	"sprint","stamp","step","sweep","take","turn","uncover","unload","unlock","use","vacuum","visit","walk","watch","win","wait"]
## The same act in other words.
const SAME := {"visit":"go", "walk":"go", "follow":"go", "enter":"go", "return":"go", "board":"go", "ride":"go",
	"clean":"clear", "sweep":"clear", "vacuum":"clear", "uncover":"clear", "chain":"clear",
	"sell":"unload", "look":"watch", "pump":"press", "claim":"take", "collect":"take", "pick":"take", "get":"take",
	"grab":"take", "sprint":"go"}


static func words(text: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for hit in RegEx.create_from_string("[a-z0-9'’]+").search_all(text.to_lower()):
		var word := hit.get_string()
		if word not in SMALL and word not in found and (word.length() > 1 or word.is_valid_int()):
			found.append(word)
	return found


## True when b says nothing that a has not said. Money and boosts just earned
## are a receipt and always count as new.
static func repeats(a: String, b: String) -> bool:
	if a.is_empty() or b.is_empty() or "$" in b or "+" in b:
		return false
	var one := words(a)
	var two := words(b)
	if one.is_empty() or two.is_empty():
		return false
	var shared := 0
	for word in two:
		shared += int(word in one)
	return shared >= 2 and shared*3 >= mini(one.size(),two.size())*2


## Every instruction as [action, target]. A reward or progress reading after
## a colon is separate. On an exit sign that part names the destination.
static func orders(text: String) -> Array:
	var list := []
	for line in text.split("·"):
		var parts := line.replace(":\n",": ").split(": ")
		for i in parts.size():
			var said := RegEx.create_from_string("^[A-Z]\\s{2,}").sub(parts[i].strip_edges(),"").to_lower().split(" ",false)
			if said.size() < 2 or said[0] not in VERBS or "+" in said[1]:
				continue
			var act: String = SAME.get(said[0],said[0])
			var target := words(" ".join(said.slice(1)))
			if act == "go" and "door" in target and i+1 < parts.size():
				target = words(parts[i+1])
			list.append([act,target])
	return list


## The same verb can still lead to a different job or room. A progress
## counter is also a goal, even when it starts with the name of the job.
static func differs(goal: String, other: String) -> bool:
	if goal.is_empty() or other.is_empty():
		return false
	var mine := orders(goal)
	for order in orders(other):
		if order not in mine:
			return true
	return false
