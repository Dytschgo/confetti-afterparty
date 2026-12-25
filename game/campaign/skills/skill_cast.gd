class_name SkillCast
extends RefCounted
## The one way a plug-in skill is refused, shown, heard and reported, in the
## hotel, the Grand Tour and the Valley. Rooms keep only what differs between
## them: how paper is stored and which landmarks a pickup can uncover.

const Skills = preload("res://game/campaign/skill_registry.gd")

const BAG_FULL := "Bag full   ·   Sell at the station"
const MISSED := "Aim at paper"


## Why this skill cannot fire now, or "" when it can.
static func refusal(kit, id: String, full: bool) -> String:
	if kit.level(id) <= 0:
		return "%s   ·   Unlock in Supplies" % Skills.display_name(id)
	if not kit.belt.ready(id):
		return resting(Skills.display_name(id), kit.belt.slot(id))
	return BAG_FULL if full else ""


## Why a skill cannot be used yet, in the same words for all of them. The wait
## counts first: sweeping during it charges Shockwave anyway.
static func resting(label: String, state: Dictionary) -> String:
	var wait := ceili(float(state.get("seconds", 0.0)) - 0.001)
	if int(state.get("pulls_needed", 0)) and wait <= 1:
		return "Keep sweeping to charge %s" % label
	return "%s ready in %d s" % [label, maxi(wait, 1)]


static func miss(result: Dictionary) -> String:
	var reason := str(result.get("reason", ""))
	return MISSED if reason.is_empty() else (BAG_FULL if reason == "Bag full" else reason)


## The piece count is already on the cast card at the point of impact.
static func receipt(id: String, tier: int, result := {}) -> String:
	var hits := ""
	if Skills.mechanic(id) == "chain":
		var n: int = result.chain.size() if result.has("chain") else 1
		hits = "   ·   %d %s" % [n, "hit" if n == 1 else "hits"]
	return "%s   ·   %s%s" % [Skills.display_name(id), Skills.stage_name(id, tier), hits]


## result carries world-space hit, and for some mechanics chain, start, end
## and width. The number on screen lands with the visible impact.
static func present(parent: Node3D, id: String, tier: int, result: Dictionary, radius: float,
		bag: Vector3, reduced: bool, sound, card = null, camera: Camera3D = null) -> Node3D:
	var hit: Vector3 = result.hit
	var fx := Skills.spawn_vfx(id, parent, hit, tier, float(result.get("radius", radius)), bag, reduced)
	shape(fx, id, result, radius)
	if sound:
		sound.play_skill_sfx(id, tier)
	if card and camera and fx and fx.has_method("impact_time"):
		card.mark_impact(camera, result.get("end", hit), fx.call("impact_time"))
	return fx


## Fits a spawned effect to the piles or lane it really covered.
static func shape(fx: Node3D, id: String, result: Dictionary, radius: float) -> void:
	if not fx:
		return
	match Skills.mechanic(id):
		"chain":
			if result.has("chain") and fx.has_method("set_chain_points"):
				fx.call("set_chain_points", result.chain)
		"corridor":
			if fx.has_method("set_corridor"):
				fx.call("set_corridor", result.get("start", result.hit), result.get("end", result.hit), float(result.get("width", radius)))


## Drones roam until their time, the paper or the bag runs out. pulse(point)
## collects and returns {taken, stop}; targets(count) names piles; both belong
## to the room. Returns null, spending nothing, if the fleet cannot launch.
static func deploy(parent: Node3D, id: String, tier: int, radius: float, at: Vector3, reduced: bool,
		sound, pulse: Callable, targets: Callable, bag: Callable, can_advance := Callable()) -> Node3D:
	var fx := Skills.spawn_vfx(id, parent, at, tier, radius, bag.call(), reduced)
	if fx and not fx.has_method("attach_live_collector"):
		fx.queue_free()
		fx = null
	if fx:
		fx.call("attach_live_collector", pulse, targets, bag, can_advance)
		if sound:
			sound.play_skill_sfx(id, tier)
	return fx
