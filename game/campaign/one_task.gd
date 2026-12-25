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
const VERBS := ["aim","board","brake","call","chain","choose","claim","clean","clear","collect","drive","enter","equip","find",
	"follow","get","go","hang","hold","leave","load","look","move","open","pick","play","press","pump","return","ride","sell",
	"stamp","step","sweep","take","uncover","unload","unlock","use","vacuum","visit","walk","watch","win","wait"]
## The same act in other words.
const SAME := {"visit":"go", "walk":"go", "follow":"go", "enter":"go", "return":"go", "board":"go", "ride":"go",
	"clean":"clear", "sweep":"clear", "vacuum":"clear", "uncover":"clear", "chain":"clear",
	"sell":"unload", "look":"watch", "pump":"press", "claim":"take", "collect":"take", "pick":"take", "get":"take"}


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


## Every instruction in a text, each as [verb, its words].
static func orders(text: String) -> Array:
	var list := []
	for part in RegEx.create_from_string("\\s+·\\s+|:\\s").sub(text,"|",true).split("|"):
		var said := RegEx.create_from_string("^[A-Z]\\s{2,}").sub(part.strip_edges(),"").to_lower().split(" ",false)
		if said.size() > 1 and said[0] in VERBS and not "+" in said[1]:
			list.append([SAME.get(said[0],said[0]),words(part)])
	return list


## True when both give an instruction and they are not the same act.
static func differs(goal: String, other: String) -> bool:
	var mine := orders(goal)
	if mine.is_empty():
		return false
	for order in orders(other):
		if not mine.any(func(own: Array) -> bool: return own[0] == order[0]):
			return true
	return false
