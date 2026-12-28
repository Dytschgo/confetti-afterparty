extends SceneTree
## Fresh Collection budgets in door order. Run with an isolated --save-dir.
const Fixture = preload("res://verify/focused/fixture.gd")
const Route = preload("res://verify/fixtures/economy_sp_route.gd")
const Journey = Route.Journey
const Training = Journey.Training
const Ring = Training.Ring
const Practice = Route.Practice
const PATHS := [
	["straight","Straight through","Clear every floor, including the automatic hotel set. No guest keys or games.",false,0],
	["keys","All keys","Collect every guest key. Skip all games and their three part rewards.",true,0],
	["middle","One game per arcade","Collect every key and win the first game at each arcade. No three-game parts.",true,1],
	["missing_part","Miss Summit Run","Complete everything except Summit Run and the Cam that needs it.",true,3],
	["no_gold","Miss Lighthouse gold","Complete every collection and game, but finish Lighthouse Island outside first place.",true,3],
	["completionist","Everything","All guest keys, every game including Lighthouse gold on replay, and all three parts.",true,3],
]
var t := Fixture.new("economy-sp")
var routes := {}
var goals := {}
var loadouts := []
var measure := Fixture.flag("economy-measure")
var warnings: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

## Only pacing targets are advisory for fresh balance experiments. Receipt,
## purchase and migration arithmetic always use ordinary hard checks.
func _target(ok: bool, detail: String, warning: String) -> void:
	if ok or not measure:
		t.check(ok,detail)
	elif warning not in warnings:
		warnings.append(warning)
		print("BALANCE ",warning)

func _run() -> void:
	var dir := Fixture.arg("save-dir").simplify_path()
	if not t.check(Fixture.isolated_path(dir) and not FileAccess.file_exists(dir)
			and not DirAccess.dir_exists_absolute(dir), "fresh absolute --save-dir"):
		t.finish(self)
		return
	for source: String in Route.UNITS:
		var amount: Variant = Route.UNITS[source]
		if not amount is int or amount<0:
			t.check(false,"invalid SP award for "+source)
	if not t.check(Training.MAX_EARNED>=0 and Ring.MAX_SPENT>0 and Training.RESET_PRICE>0,
			"valid lifetime limit, spend target and reset price") or t.failures:
		t.finish(self)
		return
	for entry in PATHS:
		var route := Route.new()
		if not t.check(route.run(t,entry[0],entry[1],entry[2],entry[3],entry[4]),entry[0]+" route"):
			t.finish(self)
			return
		routes[entry[0]] = route
	_goals()
	if not t.failures:
		for route: Route in routes.values():
			_affordability(route)
		if t.failures:
			t.finish(self)
			return
		_balances()
		_first_attempt()
		_loadouts()
		_redirection()
		_legacy()
	if not t.failures:
		_export(dir)
	t.finish(self)

func _quote(tree: Array, id: String) -> Dictionary:
	for group in tree:
		for node: Dictionary in group:
			if node.id==id:
				return node
	return {}

## Each goal is an independent purchase order, including Find once. The
## adjacent actives fill the three active and two boss sockets automatically.
func _goals() -> void:
	var afterglow: String = Ring.FIND_NAMES.back()
	_goal("three_actives","Three active skills",3,1)
	_goal("first_pair","First free passive",2,Ring.PAIR_LEVEL)
	_goal("five_slots","Five boss slots",3,Ring.PAIR_LEVEL)
	_goal("one_max","One max active",1)
	_goal("afterglow",afterglow+" and all six passives",0,0,true)
	_goal("three_max","Three max actives",3)
	_goal("max_passives","All six passives maxed",0,0,true,Ring.PASSIVES.size())
	_goal("boss_slots","Cheapest max boss loadout",3,0,false,2)
	_goal("afterglow_three_max",afterglow+" and three max actives",3,0,true)
	_goal("afterglow_boss",afterglow+" and a max boss loadout",3,0,true,2)
	_goal("whole_tree","Whole tree",Ring.ACTIVES.size(),0,true,Ring.PASSIVES.size())

func _goal(id: String, label: String, count: int, rank := 0, all_pairs := false, passives := 0) -> void:
	# A reference belt has no wallet. Its rank transitions price even a
	# goal no fresh campaign can afford. Only Journey can prove a purchase.
	var kit := Journey.Kit.new(true)
	var belt := kit.belt
	var plan := {"find":1}
	for i in Ring.ACTIVES.size():
		var skill: String = Ring.ACTIVES[i]
		if i<count:
			plan[skill] = rank if rank else Ring.limit(skill)
		elif all_pairs:
			plan[skill] = Ring.PAIR_LEVEL
	for i in passives:
		var skill: String = Ring.PASSIVES[i]
		plan[skill] = Ring.limit(skill)
	var steps := []
	var spent := 0
	for skill: String in plan:
		while belt.skill_level(skill)<plan[skill]:
			var quote := _quote(Training.tree(kit,{}),skill)
			var cost := Ring.cost(skill,belt.skill_level(skill))
			var prior := belt.training.duplicate()
			if quote.is_empty() or cost<=0 or quote.cost!=cost or not quote.requirement.is_empty() \
					or not belt.train(skill) or belt.skill_level(skill)!=quote.rank+1 or Ring.spent(belt.training)!=spent+cost:
				t.check(false,"%s invalid reference rank or price for %s at %s" % [id,skill,quote])
				return
			var unlocked := []
			for passive in Ring.PASSIVES:
				var parents := Ring.parents(passive)
				var paired := mini(belt.skill_level(parents[0]),belt.skill_level(parents[1]))>=Ring.PAIR_LEVEL
				if paired!=bool(belt.skill_level(passive)) or (not prior.has(passive) and belt.skill_level(passive)>1):
					t.check(false,"%s must unlock free at the linked ranks of %s" % [passive,parents])
					return
				if not prior.has(passive) and belt.skill_level(passive):
					unlocked.append(passive)
			spent += cost
			steps.append({"id":skill,"name":quote.name,"rank":quote.rank+1,"cost":quote.cost,"unlocks":unlocked})
		if belt.skill_level(skill)==Ring.limit(skill) and belt.train(skill):
			t.check(false,"cannot overtrain "+skill)
			return
	var exact: bool = Ring.valid(belt.training) and Ring.spent(belt.training)==spent
	if all_pairs:
		exact = exact and Ring.count(belt.training)==Ring.PASSIVES.size() and belt.find_phase()==Ring.FIND_NAMES.size()-1
	if passives:
		exact = exact and belt.equipped_ids()==Ring.ACTIVES.slice(0,3) and belt.boss_passives()==Ring.PASSIVES.slice(0,2)
	if t.check(exact,"%s · %d SP including Find" % [label,spent]):
		goals[id] = {"id":id,"name":label,"cost":spent,"steps":steps,"ranks":belt.training.duplicate()}

## Spend the affordable prefix only. Even a rejected next step must match
## the live quote and leave both the belt and balance untouched.
func _buy(j: Practice, steps: Array, next := 0) -> int:
	var cash := j.kit.cash
	while next<steps.size():
		var step: Dictionary = steps[next]
		var before := j.skill_points()
		var quote := _quote(j.skill_tree(),step.id)
		var funded: bool = step.cost<=before
		if quote.is_empty() or quote.cost!=step.cost or quote.rank+1!=step.rank or quote.available!=funded:
			t.check(false,"wrong quote for %s rank %d at %d SP" % [step.id,step.rank,before])
			return -1
		if not funded:
			var prior := j.kit.belt.training.duplicate()
			if j.train_skill(step.id) or j.kit.belt.training!=prior or j.skill_points()!=before or j.kit.cash!=cash:
				t.check(false,"overdraft on %s at %d SP" % [step.id,before])
				return -1
			break
		if not j.train_skill(step.id) or j.kit.level(step.id)!=step.rank or j.skill_points()!=before-step.cost or j.kit.cash!=cash \
				or (step.rank==Ring.limit(step.id) and j.train_skill(step.id)):
			t.check(false,"wrong purchase for %s rank %d at %d SP" % [step.id,step.rank,before])
			return -1
		next += 1
	return next

## Replay quotes as early as possible against each route's actual receipts.
func _affordability(route: Route) -> void:
	route.path.reached = {}
	for goal: Dictionary in goals.values():
		var j := Practice.new()
		var next := 0
		route.path.reached[goal.id] = null
		for i in route.samples.size():
			j.progress_from(route.samples[i])
			var stage: Dictionary = route.path.stages[i]
			next = _buy(j,goal.steps,next)
			if next<0:
				return
			var reached: bool = next==goal.steps.size()
			if j.skill_points()!=stage.earned-j.skill_rewards().spent or reached!=(stage.earned>=goal.cost) or j.kit.cash!=0:
				t.check(false,"%s does not reconcile at %s" % [goal.id,stage.id])
				return
			if reached:
				route.path.reached[goal.id] = stage.id
				break
		var affordable: bool = route.path.earned>=goal.cost
		if affordable!=(route.path.reached[goal.id]!=null) or (affordable and j.kit.belt.training!=goal.ranks):
			t.check(false,"%s cannot reproduce %s" % [route.path.id,goal.id])
			return
		if goal.id=="five_slots" and affordable:
			var build := Training.Build.new(j.kit.belt)
			var filled := build.ultras==Ring.ACTIVES.slice(0,3) and build.passives==Ring.PASSIVES.slice(0,2)
			for skill in build.ultras+build.passives:
				filled = filled and build.skills.get(skill,{}).get("tier",0)==goal.ranks.get(skill,-1)
			t.check(filled and j.skill_rewards().spent==goal.cost,
				"%s equips three linked actives and two free passives for %d SP" % [route.path.id,goal.cost])

func _stage_name(path: Dictionary, goal: String) -> String:
	for stage in path.stages:
		if stage.id==path.reached[goal]:
			return stage.name
	return "no stage"

func _balances() -> void:
	var straight: Dictionary = routes.straight.path
	var full: Dictionary = routes.completionist.path
	for route: Route in routes.values():
		_target(route.path.reached.three_actives=="lobby" and route.path.reached.first_pair=="sunrise",
			route.path.id+" first fills three slots at Lobby clear and unlocks a pair at Sunrise",
			"Three actives first fit at %s and the first passive at %s. The baseline is Lobby and Sunrise." % [
				_stage_name(route.path,"three_actives"),_stage_name(route.path,"first_pair")])
	t.check(straight.sources.game==0 and straight.sources.set==Training.SET_BONUS \
		and routes.keys.path.earned==straight.earned+(Journey.Identity.HALLS.size()-Journey.Activities.PARTS.size())*Training.SET_BONUS,
		"the hotel set is automatic, only six hall sets need no games")
	t.check(routes.middle.path.earned==routes.keys.path.earned+Route.Cabinet.Arcade.SCRIPTS.size()*Training.WIN,
		"one win per arcade buys no three-game sets")
	t.check(full.earned-routes.no_gold.path.earned==Training.WIN \
		and full.earned-routes.missing_part.path.earned==Training.WIN+Training.SET_BONUS,
		"missing a part-linked game costs its win and set, missing gold costs one win")
	t.check(full.arcade_cash==routes.no_gold.path.arcade_cash \
		and full.arcade_cash-routes.missing_part.path.arcade_cash==Journey.Tour.Foil.prize(Journey.Activities.EXPRESS),
		"second place and a gold replay share one cash envelope, skipping Summit Run loses one")
	_target(goals.whole_tree.cost==Ring.MAX_SPENT,"whole tree matches the spend target",
		"Whole tree costs %d SP. MAX_SPENT is %d SP." % [goals.whole_tree.cost,Ring.MAX_SPENT])
	_target(full.earned==Training.MAX_EARNED,"fresh completion matches the legacy credit ceiling",
		"Fresh completion earns %d SP. MAX_EARNED (%d SP) limits only legacy credit." % [full.earned,Training.MAX_EARNED])
	_target(full.reached.whole_tree=="works" and routes.no_gold.path.reached.whole_tree=="boss" \
		and routes.missing_part.path.reached.whole_tree==null,"whole tree before the boss, after victory, or out of reach",
		"The whole tree costs %d SP. Completion earns %d SP, missing gold earns %d and missing Summit Run earns %d." % [
			goals.whole_tree.cost,full.earned,routes.no_gold.path.earned,routes.missing_part.path.earned])
	for stage in straight.stages:
		if stage.id==Journey.Identity.key(Journey.Activities.OCEAN):
			var income: int = stage.earned+2*Training.WIN
			_target(income>=goals.afterglow.cost,"two Ocean wins still fund a saved Afterglow build without keys",
				"Two Ocean wins and no guest keys now give %d SP through Ocean. Saved Afterglow ranks need %d SP. Check migration." % [
					income,goals.afterglow.cost])

func _first_attempt() -> void:
	var full: Route = routes.completionist
	var steps: Array = goals.whole_tree.steps
	for row in full.path.works.slice(3):
		var j := Practice.new()
		j.progress_from(full.samples[-3]) # Arrive in the Works from Aurora.
		j.valley_swept = row.swept
		j.refresh_skill_points()
		var next := _buy(j,steps)
		if next<0 or not t.check((next==steps.size())==(row.spendable>=goals.whole_tree.cost) \
				and j.skill_points()==row.spendable-j.skill_rewards().spent,
				"funded ranks before detonation at %d%% with %d SP overall" % [row.percent,row.spendable]):
			return
		_target(next==steps.size()-(0 if row.percent==100 else 1),"opening build at %d%% Works" % row.percent,
			"The opening Works budget changed. A full sweep gives %d SP before the boss for a %d SP tree." % [
				row.at_detonation,goals.whole_tree.cost])
		if not j.record_valley_cleared():
			t.check(false,"reach the Proprietor")
			return
		if next<steps.size():
			j.note_proprietor_loss()
			next = _buy(j,steps,next)
		var ready: bool = row.at_detonation>=goals.whole_tree.cost
		t.check(next>=0 and (next==steps.size())==ready and (j.kit.belt.training==goals.whole_tree.ranks)==ready \
			and j.skill_points()==row.at_detonation-j.skill_rewards().spent,"retry uses only detonation credit, no victory bonus")

## Choose skills, not key bindings. One mask per unordered selection.
func _choices(ids: Array, slots: int) -> Array:
	var groups := []
	for mask in range(1 << ids.size()):
		var group := []
		for i in ids.size():
			if mask & (1 << i):
				group.append(ids[i])
		if group.size()==slots:
			groups.append(group)
	var expected := 1
	for i in slots:
		expected = expected*(ids.size()-i)/(i+1)
	t.check(groups.size()==expected and expected>0,"%d distinct choices for %d slots" % [expected,slots])
	return groups

## Reuse real rank quotes. Pay for a shared parent only once, stopping at
## the pair threshold unless that parent is also an equipped Ultra.
func _loadout_cost(active: Array, passive: Array) -> int:
	var target := {"find":1}
	var selected := active+passive
	for id in selected:
		target[id] = Ring.limit(id)
	for id in passive:
		for parent in Ring.parents(id):
			if not target.has(parent):
				target[parent] = Ring.PAIR_LEVEL
	var belt := Journey.Kit.new(true).belt
	var cost := 0
	for step in goals.whole_tree.steps:
		if step.rank<=target.get(step.id,0):
			if not belt.train(step.id):
				return -1
			cost += step.cost
	for i in selected.size():
		if not belt.equip(i,selected[i]):
			return -1
	var boss := Training.Build.new(belt)
	if boss.ultras!=active or boss.passives!=passive or Ring.spent(belt.training)!=cost:
		return -1
	for id in selected:
		if not boss.skills[id].mastered:
			return -1
	for id in Ring.ACTIVES:
		while belt.skill_level(id)<Ring.PAIR_LEVEL:
			if not belt.train(id):
				return -1
	if belt.find_phase()!=Ring.FIND_NAMES.size()-1 or Ring.spent(belt.training)!=goals.afterglow_boss.cost:
		return -1
	return cost

func _loadouts() -> void:
	var belt := Journey.Kit.new(true).belt
	var actives := _choices(Ring.ACTIVES,belt.equipped_ids().size())
	var passives := _choices(Ring.PASSIVES,belt.boss_passives().size())
	var counts := {}
	var seen := {}
	for active in actives:
		for passive in passives:
			var key := ",".join(active+passive)
			var cost := _loadout_cost(active,passive)
			if cost<0 or seen.has(key):
				t.check(false,"invalid or repeated mastered loadout "+key)
				return
			seen[key] = true
			counts[cost] = counts.get(cost,0)+1
	var costs := counts.keys()
	costs.sort()
	for cost in costs:
		loadouts.append({"cost":cost,"count":counts[cost]})
	t.check(not costs.is_empty() and costs.front()==goals.boss_slots.cost and costs.back()==goals.afterglow_boss.cost \
		and seen.size()==actives.size()*passives.size(),"%d mastered loadouts priced, equipped and checked with Afterglow" % seen.size())

func _reset(j: Practice) -> bool:
	var before := j.skill_rewards()
	var notified := j.notified
	var refund: int = before.spent-Ring.cost("find",0)
	var points := j.skill_points()
	# Stage cash only at the exact respec boundary, independent of the SP route.
	j.kit.cash = Training.RESET_PRICE-1
	if j.reset_skills() or j.skill_points()!=points or j.kit.cash!=Training.RESET_PRICE-1:
		return false
	j.kit.cash += 1
	if not j.reset_skills() or j.kit.cash!=0 or j.skill_points()!=points+refund or j.kit.belt.training!={"find":1}:
		return false
	j.refresh_skill_points()
	j.kit.cash = Training.RESET_PRICE
	return not j.reset_skills() and j.kit.cash==Training.RESET_PRICE and j.skill_rewards().earned==before.earned \
		and j.notified==notified

func _redirection() -> void:
	var j := Practice.new()
	j.progress_from(routes.straight.samples[0])
	var other: String = Ring.ACTIVES.back()
	var order := []
	for step in goals.whole_tree.steps:
		if step.id in ["find",other]:
			order.append(step)
	if not t.check(not j.train_skill(other),"Find gates actives"):
		return
	var next := _buy(j,order)
	if next<0:
		return
	_target(next==2,"starter points buy Find and exactly one active rank",
		"The starting grant changes how many ranks can be bought before the first clear.")
	j.progress_from(routes.straight.samples[-3]) # Aurora, before any Works payments.
	next = _buy(j,order,next)
	if next<0 or not t.check(not j.train_skill(Ring.PASSIVES[0]),"an unrelated active cannot bypass the pair gate"):
		return
	var price: int = goals.boss_slots.cost-Ring.cost("find",0)
	_target(next==order.size() and j.skill_points()<price,"an unrelated max active leaves the boss build short",
		"The pre-Works tradeoff between an unrelated max active and a boss build has changed.")
	if next<2:
		j.kit.cash = Training.RESET_PRICE
		t.check(not j.reset_skills() and j.kit.cash==Training.RESET_PRICE,"no paid active ranks to refund")
		return
	if not t.check(_reset(j),"late reset refunds only paid ranks and earns no SP"):
		return
	var enough := j.skill_points()>=price
	next = _buy(j,goals.boss_slots.steps,1) # Reset retains Find.
	t.check(next>=0 and (j.kit.belt.training==goals.boss_slots.ranks)==enough \
		and (j.skill_rewards().spent==goals.boss_slots.cost)==enough,"only refunded and earned SP fund the redirected build")
	_target(enough,"redirect into three max actives and two max passives before the Works",
		"The straight route cannot afford the cheapest max boss build by Aurora, even after a reset.")

func _legacy() -> void:
	var j := Practice.new()
	j.progress_from(routes.completionist.samples[0])
	var old := Journey.Kit.Belt.new()
	old.collection = true
	j.kit.belt = old
	j.kit.levels.vacuum = 1
	for id in old.IDS:
		j.kit.levels[id] = j.kit.max_level(id)
	if not t.check(old.configure(j.kit.levels),"old paid belt before any floor rewards"):
		return
	for id in Ring.ACTIVES:
		if not old.set_skill_level(id,Ring.limit(id)):
			t.check(false,"legacy active "+id)
			return
	if not t.check(Training.migrate(j.kit,j._stamps(),{}) and old.legacy_credit==maxi(0,Ring.spent(old.training)-Training.START),
			"migration credits only the actual SP shortfall"):
		return
	var credit := old.legacy_credit
	_target(credit==143 and j.skill_points()==0,"the historical conversion still starts at 143 credit with no spare SP",
		"START is %d SP. A new maximum conversion gets %d credit. Check migration of saved 143-credit builds and resets." % [
			Training.START,credit])
	j.refresh_skill_points()
	t.check(_reset(j) and old.legacy_credit==credit,"reset preserves the original conversion credit")
	for fresh: Practice in routes.completionist.samples:
		var prior: int = j.skill_rewards().earned
		var notified := j.notified
		j.progress_from(fresh)
		var natural := fresh.skill_points()
		var allowance := clampi(Training.MAX_EARNED-natural,0,credit)
		if j.skill_rewards().legacy!=allowance or j.skill_rewards().earned!=natural+allowance \
				or j.notified-notified!=natural+allowance-prior:
			t.check(false,"wrong legacy offset at %d natural SP" % natural)
			return
	_target(j.skill_rewards().legacy==0 and j.skill_rewards().earned==routes.completionist.path.earned,
		"fresh stamps replace legacy credit at the lifetime limit",
		"Converted completion retains %d legacy SP for %d total. Existing saves need a separate migration check." % [
			j.skill_rewards().legacy,j.skill_rewards().earned])

func _export(dir: String) -> void:
	# Claim the leaf only at export, even if another run started beside us.
	if not t.check(DirAccess.make_dir_recursive_absolute(dir.get_base_dir())==OK
			and DirAccess.make_dir_absolute(dir)==OK,"create isolated report directory"):
		return
	var filename := dir.path_join("economy_sp.json")
	var model := {"start":Training.START,"clear":Training.CLEAR,"finale_bonus":Training.FINALE_BONUS,
		"win":Training.WIN,"set_bonus":Training.SET_BONUS,"max_earned":Training.MAX_EARNED,
		"max_earned_applies_to":"legacy_credit_only","max_spent":Ring.MAX_SPENT,"reset_price":Training.RESET_PRICE,
		"pair_level":Ring.PAIR_LEVEL,"actives":Ring.ACTIVES,"passives":Ring.PASSIVES,"works_total":Journey.Identity.WORKS_TOTAL}
	var report := {"schema_version":1,"model":model,"goals":goals.values(),"paths":[],"loadouts":loadouts}
	if not warnings.is_empty():
		report.warnings = warnings
	for route: Route in routes.values():
		report.paths.append(route.path)
	var out := FileAccess.open(filename,FileAccess.WRITE)
	if not t.check(out!=null,"open isolated SP export"):
		return
	var encoded := JSON.stringify(report)
	out.store_line(encoded)
	out.close()
	t.check(FileAccess.get_file_as_string(filename)==encoded+"\n","write complete economy_sp.json")
