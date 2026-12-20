class_name AIPlayer
extends Node

## The robot button. Plays the game for you: gathers rocks and branches,
## crafts an axe, chops logs, builds a campfire, lean-to and bedroll, fishes,
## cooks, drinks, keeps the fire fed, loots ruins, sleeps at night and either
## flees the bear into deep water or fights it with the best weapon carried.
##
## It drives the player through the same doors a human uses - touch_move,
## apply_look and the world's own _use_tool/_interact - so every rule of the
## game still applies. Static `autorun` survives scene reloads so the robot
## keeps playing after death.
##
## Goals are committed to for a few seconds once chosen (GOAL_LOCK), so a
## falling hunger bar doesn't make the robot thrash between jobs.

const THINK := 0.25
const GOAL_LOCK := 10.0          # seconds a chosen goal is stuck to
const ARRIVE := 1.7              # close enough to act on a target

static var autorun := false

var world: Node3D
var player: PlayerController
var active := false

## What the robot has done, for tests and the HUD line.
var actions := {}

var _home := Vector3.ZERO
var _goal := ""
var _target := Vector3.INF
var _goal_until := 0.0
var _sprint := false
var _think_t := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _cast_t := 0.0
var _build_fails := 0
var _build_angle := 0.0
var _fish_spot := Vector3.INF
var _fish_look := Vector3.ZERO
var _fish_tries := 0
var _chat := ""
var _fight_cd := 0.0
var _flee_refresh := 0.0
var _block_t := 0.0
var _detour := 0.0
var _detour_dir := 1.0
var _last_frame_pos := Vector3.ZERO
var _site := Vector3.INF
var _site_fails := {}
## Target positions the robot got stuck on, tick-ms it may retry them.
var _avoid := {}

const WEAPONS := ["hatchet", "spear", "axe", "knife"]


func setup(w: Node3D) -> void:
	world = w
	player = w.player
	_home = _pick_home()
	_last_pos = _home


## Base camp goes near the shore: when the bear comes, the run to safety is
## short, and water and fish are next door.
func _pick_home() -> Vector3:
	var spawn: Vector3 = player.global_position
	var lake: Vector2 = world.terrain.lake_center
	var best := spawn
	var best_d := 1e9
	for k in 16:
		var a: float = TAU * float(k) / 16.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		for r in range(8, 121, 8):
			var q := spawn + dir * float(r)
			if not world.terrain.in_bounds(q.x, q.z):
				break
			var depth: float = world.terrain.water_depth(q.x, q.z)
			if depth < 0.2 or depth > 0.6:
				continue
			# Dry ground a few steps back from the waterline.
			var back := dir * -6.0
			var h := q + back
			if world.terrain.water_depth(h.x, h.z) > -0.3:
				continue
			var cost: float = r
			if cost < best_d:
				best_d = cost
				best = Vector3(h.x, world.terrain.sample_height(h.x, h.z), h.z)
			break
	if best_d < 1e9:
		return best
	return spawn


func set_active(on: bool) -> void:
	if on and world.net.is_online():
		world.hud.toast("The robot only plays offline games")
		return
	active = on
	autorun = on
	# The AI drives the player through the touch path, so that path must be
	# live even when there is no touch overlay (desktop).
	player.touch_active = on or world.touch_controls != null
	chat("Robot " + ("ON - I'll take it from here." if on else "off."))
	if not on:
		_release()
		_goal = ""


func toggle() -> bool:
	set_active(not active)
	return active


## One line of robot commentary, shown on the HUD.
func chat(text: String) -> void:
	_chat = text
	world.hud.set_ai_line(text)


func _release() -> void:
	player.touch_move = Vector2.ZERO
	for k in [KEY_SHIFT, KEY_C, KEY_SPACE]:
		player.touch_keys[k] = false


func _inc(what: String) -> void:
	actions[what] = int(actions.get(what, 0)) + 1


func _physics_process(delta: float) -> void:
	if world == null or player == null or not active:
		return
	if not player.alive or world.game_over:
		_release()
		return

	_bear_reaction()

	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = THINK
		_think()

	# Keep walking toward the current target between thinks.
	if _target != Vector3.INF and not _holding_ground():
		_unstick(delta)
		_walk_toward(_target)
	else:
		_block_t = 0.0


## The robot walks in straight lines and has no pathfinding, so when it
## grinds against a tree or a rock it takes a sideways detour for a moment.
func _unstick(delta: float) -> void:
	if player.global_position.distance_to(_last_frame_pos) < 0.02 \
			and _flat_dist(_target) > ARRIVE:
		_block_t += delta
		if _block_t > 0.6 and _detour <= 0.0:
			_detour = 1.6
			_detour_dir = 1.0 if randf() > 0.5 else -1.0
		if _block_t > 6.0:
			_block_t = 0.0
			_detour = 0.0
			_avoid[_target.snapped(Vector3(2, 8, 2))] = Time.get_ticks_msec() + 30000
			_done()
	else:
		_block_t = 0.0
	_last_frame_pos = player.global_position


## True while the robot must not walk: a cast line snaps if you move.
func _holding_ground() -> bool:
	if _goal != "fish" or _fish_spot == Vector3.INF:
		return false
	if player.global_position.distance_to(_fish_spot) > ARRIVE:
		return false
	return player.rod.state != FishingRod.State.IDLE \
		and player.rod.state != FishingRod.State.BITE


# --- bear ---------------------------------------------------------------------

func _bear() -> Bear:
	var b: Bear = world.wildlife.bear
	if b != null and is_instance_valid(b) and b.is_alive():
		return b
	return null


## Checked every physics frame - the bear only gives you a moment.
## The bear is faster than the player (11.6 vs 9.0), so on open ground the
## race is lost: the only real escape is water it won't follow you into.
func _bear_reaction() -> void:
	var b := _bear()
	if b == null:
		if _goal == "flee" or _goal == "fight":
			_done()
		return
	var pp: Vector3 = player.global_position
	var bp: Vector3 = b.global_position
	var d: float = pp.distance_to(bp)
	var hunting: bool = b.target == player \
		and (b.state == Bear.State.CHASE or b.state == Bear.State.ATTACK)
	if _goal == "fight":
		_fight_step(b, d)
		return
	if not hunting:
		if _goal == "flee":
			if d > 50.0:
				if world.terrain.water_depth(pp.x, pp.z) > 1.1:
					var out := _point_at_depth(pp, 0.5)
					if out != Vector3.INF:
						_target = out
						return
				_done()
			return
		# A bear on patrol nearby: don't loiter inland, drift toward the lake.
		if d < 30.0 and world.terrain.water_depth(pp.x, pp.z) < 1.0 \
				and _goal != "fish" and _goal != "drink":
			var lake: Vector2 = world.terrain.lake_center
			var toward := Vector3(lake.x - pp.x, 0.0, lake.y - pp.z)
			if toward.length() > 2.0:
				_start("flee", pp + toward.normalized() * 25.0, 6.0)
				_sprint = false
				chat("Bear in the area - keeping near the water.")
		return
	# Hunted.
	if _goal != "flee":
		chat("Bear! Running for the water!")
	_goal = "flee"
	_sprint = true
	var depth: float = world.terrain.water_depth(pp.x, pp.z)
	if depth >= 1.1:
		_tread_water(bp, d, depth)
		return
	_flee_refresh -= get_physics_process_delta_time()
	if _flee_refresh <= 0.0:
		_flee_refresh = 0.5
		var refuge := _refuge_point(bp)
		if refuge == Vector3.INF:
			# No band point in reach: hold where we are rather than march
			# into the middle of the lake and drown.
			refuge = _point_at_depth(pp, 1.4)
		_target = refuge
	# Fighting a healthy bear is suicide (600 HP vs 14 damage) - only take
	# the gamble when it is already wounded and we are in good shape.
	if d < 2.8 and player.health >= 60.0 and b.health < 260.0 \
			and (_target == Vector3.INF or pp.distance_to(_target) > 30.0):
		_goal = "fight"
		_fight_cd = 0.0
		chat("It's weakened - fighting!")
		player.touch_move = Vector2.ZERO


## The bear wades only to ~0.9 m, so the sweet spot is standing in water
## about 1.2-1.6 m deep: out of its reach, but shallow enough to stand on
## the bottom and recover stamina (swimming drains it - drowning kills).
func _tread_water(bp: Vector3, d: float, depth: float) -> void:
	_target = Vector3.INF
	player.touch_move = Vector2.ZERO
	if depth > 1.7 and d < 30.0:
		var band := _point_at_depth(player.global_position, 1.3)
		if band != Vector3.INF:
			_target = band
		return
	if depth < 1.2 and d < 18.0:
		var deeper := _point_at_depth(player.global_position, 1.5)
		if deeper != Vector3.INF:
			_target = deeper


func _fight_step(b: Bear, d: float) -> void:
	if not b.is_alive() or b.state == Bear.State.FLEE:
		chat("The bear backed off!")
		_done()
		return
	if player.health < 22.0:
		chat("Too hurt - making a break for the water!")
		_goal = "flee"
		_flee_refresh = 0.0
		return
	_face(b.global_position)
	_equip_weapon()
	_fight_cd -= get_physics_process_delta_time()
	if _fight_cd <= 0.0 and d < 3.4:
		world._use_tool()
		_fight_cd = 0.62
		_inc("fight")


## Nearest patch of wadeable-yet-safe water (about 1.1-2.2 m deep) the bear
## won't follow us into, avoiding the direction of the bear when there is a
## choice.
func _refuge_point(from_bear: Vector3) -> Vector3:
	var pp: Vector3 = player.global_position
	var best := Vector3.INF
	var best_cost := 1e9
	var to_bear := from_bear - pp
	to_bear.y = 0.0
	to_bear = to_bear.normalized() if to_bear.length() > 0.01 else Vector3.ZERO
	for k in 8:
		var a: float = TAU * float(k) / 8.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var penalty: float = 60.0 if dir.dot(to_bear) > 0.6 else 0.0
		for r: float in [3.0, 5.0, 8.0, 12.0, 16.0, 21.0, 27.0, 34.0, 42.0, 50.0]:
			var q := pp + dir * r
			if not world.terrain.in_bounds(q.x, q.z):
				break
			var depth: float = world.terrain.water_depth(q.x, q.z)
			if depth < 1.1 or depth > 2.2:
				continue
			var cost: float = r + penalty
			if cost < best_cost:
				best_cost = cost
				best = q
	return best


## Walk toward/away from the lake centre until the water is about `want`
## deep. Works from land and from the water: the ray direction is picked so
## depth moves toward `want`, never away from it.
func _point_at_depth(from: Vector3, want: float) -> Vector3:
	var lake: Vector2 = world.terrain.lake_center
	var here: float = world.terrain.water_depth(from.x, from.z)
	var dir := Vector3(lake.x - from.x, 0.0, lake.y - from.z)
	if dir.length() < 1.0:
		return Vector3.INF
	dir = dir.normalized()
	if here > want:
		dir = -dir
	for r in range(2, 60, 2):
		var q: Vector3 = from + dir * float(r)
		if not world.terrain.in_bounds(q.x, q.z):
			return Vector3.INF
		var depth: float = world.terrain.water_depth(q.x, q.z)
		if want < 1.5:
			if depth >= want:
				if depth <= want + 0.4:
					return q
				return Vector3.INF
		elif depth >= want:
			return q
	return Vector3.INF


# --- deciding -----------------------------------------------------------------

func _start(goal: String, pos := Vector3.INF, lock := GOAL_LOCK) -> void:
	_goal = goal
	_target = pos
	_goal_until = Time.get_ticks_msec() / 1000.0 + lock


func _done() -> void:
	_goal = ""
	_target = Vector3.INF
	_sprint = false


func _think() -> void:
	var p: PlayerController = player
	if _goal == "flee" or _goal == "fight":
		return

	# Stuck? Give up on that patch of ground for a minute.
	if _target != Vector3.INF and p.global_position.distance_to(_last_pos) < 0.4 \
			and _flat_dist(_target) > ARRIVE:
		_stuck_t += THINK
		if _stuck_t > 3.0:
			_stuck_t = 0.0
			_avoid[_target.snapped(Vector3(2, 8, 2))] = Time.get_ticks_msec() + 30000
			_done()
	else:
		_stuck_t = 0.0
	_last_pos = p.global_position

	if p.bleeding > 0.0 and p.use_bandage():
		_inc("bandage")
		chat("Bandaged my wounds.")

	# A bear prowling close by: interrupt whatever this is and get to water.
	var prowler := _bear()
	if prowler != null and _goal != "flee" and _goal != "fight" \
			and _goal != "fish" and _goal != "drink" \
			and p.global_position.distance_to(prowler.global_position) < 40.0 \
			and world.terrain.water_depth(p.global_position.x, p.global_position.z) < 1.0:
		var lake: Vector2 = world.terrain.lake_center
		var toward := Vector3(lake.x - p.global_position.x, 0.0, lake.y - p.global_position.z)
		if toward.length() > 2.0:
			_start("flee", p.global_position + toward.normalized() * 25.0, 6.0)
			_sprint = false
			chat("Bear in the area - keeping near the water.")
			return

	# Urgent overrides even mid-goal. Rain and night air pull warmth down
	# fast, so react sooner when either is in play.
	var cold: bool = p.warmth < 55.0 \
		or (p.env_rain > 0.2 and p.warmth < 80.0) \
		or (world.night_factor > 0.4 and p.warmth < 80.0)
	if p.thirst < 25.0 and _goal != "drink":
		_start("drink", _water_edge())
	if cold and not _goal.begins_with("fire") \
			and _goal != "sleep":
		_goal = ""   # re-evaluate: warmth goals come first below

	# Run the committed goal.
	if _goal != "" and Time.get_ticks_msec() / 1000.0 < _goal_until:
		_do_goal()
		return
	# The goal ran out of time without finishing - that patch of ground is
	# probably not walkable. Skip it for a while.
	if _goal in ["rock", "branch", "log", "cook"] and _target != Vector3.INF:
		_avoid[_target.snapped(Vector3(2, 8, 2))] = Time.get_ticks_msec() + 30000
	_done()

	# --- pick the next goal, most urgent first ---
	if p.thirst < 45.0:
		if _at_water():
			p.drink_lake()
			p.fill_bottles()
			_inc("drink")
			if p.thirst > 80.0:
				chat("Drunk my fill.")
			return
		_start("drink", _water_edge())
		chat("Getting a drink.")
		return

	if cold:
		if _fire_plan():
			return

	if p.hunger < 55.0:
		if p.food_count() > 0:
			var kind := p.eat()
			if kind != "":
				_inc("eat")
				chat("Ate %s." % Items.label(kind))
			return
		var cooked := _cook_step()
		if cooked:
			return
		# Fishing is the reliable meal; the work queue only gets a look in
		# while there's a margin before starving.
		if p.hunger > 30.0 and _work_goal():
			return
		if _goal != "fish":
			_start("fish", Vector3.INF)
			chat("Going fishing.")
		_do_goal()
		return

	# Comfortable: keep the base going, then roam. Roaming in the rain or
	# the cold drains warmth faster than the walk home can restore it.
	var pleasant: bool = p.env_rain < 0.3 and (p.warmth > 70.0 or world.night_factor < 0.3)
	if _work_goal():
		return
	if pleasant:
		var site: Dictionary = world.ruins.nearest_unexplored(p.global_position)
		if not site.is_empty() and int(_site_fails.get(_site_key(site.center), 0)) < 3:
			_start("explore", site.center, 30.0)
			_site = site.center
			_sprint = true
			chat("Checking out the ruins.")
			return
	_start("idle", _wander_point(), 6.0)


## Execute one step of the committed goal.
func _do_goal() -> void:
	match _goal:
		"drink":
			if _at_water():
				player.drink_lake()
				player.fill_bottles()
				_inc("drink")
				if player.thirst > 80.0:
					chat("Drunk my fill.")
					_done()
				return
			# Keep chasing the shoreline.
			_target = _water_edge()
		"rock":
			if _arrived():
				_face(_target)
				if _prompt_has("pick up rock"):
					world._interact()
					_inc("pickup")
					chat("Picked up a rock.")
					if int(player.inv.rock) >= 3:
						_done()
				else:
					_done()
		"branch":
			if _arrived():
				_face(_target)
				_equip_rock()
				if _prompt_has("knock off branches"):
					if _prompt_has("(0 left)"):
						_done()
						return
					world._use_tool()
					_inc("gather")
				else:
					_done()
		"log":
			if _arrived():
				_face(_target)
				_equip_weapon()
				if _prompt_has("chop"):
					world._use_tool()
					_inc("chop")
				elif _prompt_has("Hold an axe to chop"):
					_done()
				else:
					_done()
		"fish":
			_fish_step()
		"cook":
			if _arrived():
				_face(_target)
				if _prompt_has("cook your raw food"):
					world._interact()
					_inc("cook")
					chat("Cooked supper over the fire.")
					_done()
				else:
					_done()
		"fire":
			_fire_plan()
		"sleep":
			if _arrived():
				_face(_target)
				if _prompt_has("sleep until morning"):
					world._interact()
					_inc("sleep")
					chat("Sleeping until dawn.")
				else:
					_done()
		"explore":
			var crate: Structure = _nearest_crate_near(_target, 14.0)
			if crate == null:
				# Every crate here is looted or out of reach - don't keep
				# coming back to this site.
				var k: Vector3 = _site_key(_site)
				_site_fails[k] = int(_site_fails.get(k, 0)) + 1
				chat("Ruins stripped.")
				_done()
			elif player.global_position.distance_to(crate.global_position) < ARRIVE:
				_face(crate.global_position)
				if _prompt_has("search the crate"):
					world._interact()
					_inc("loot")
					chat("Searched a crate.")
			else:
				_target = crate.global_position
		"go home", "build":
			_build_step()
		"idle":
			if _arrived():
				_done()


## Horizontal distance - targets sit a metre up trunks, which is irrelevant.
func _flat_dist(pos: Vector3) -> float:
	var to := pos - player.global_position
	to.y = 0.0
	return to.length()


func _site_key(pos: Vector3) -> Vector3:
	return pos.snapped(Vector3(8, 8, 8))


func _arrived() -> bool:
	if _target == Vector3.INF:
		return true
	return _flat_dist(_target) < ARRIVE


# --- fire ---------------------------------------------------------------------

## Returns true when it committed to a warmth goal.
func _fire_plan() -> bool:
	var p: PlayerController = player
	var lit := _nearest_fire(true)
	if lit != null and lit.fuel > 20.0:
		if p.global_position.distance_to(lit.global_position) > 3.0:
			_start("fire", lit.global_position)
			_target = lit.global_position + Vector3(0, 0.5, 0)
			chat("Warming up by the fire.")
		else:
			_start("fire", lit.global_position, 20.0)
			_target = lit.global_position
			player.touch_move = Vector2.ZERO
		return true
	var unlit := _nearest_fire(false)
	if unlit != null and int(p.inv.branch) > 0:
		if p.global_position.distance_to(unlit.global_position) < 3.0:
			_face(unlit.global_position)
			if _prompt_has("relight"):
				world._interact()
				_inc("fuel")
				chat("Relit the fire.")
				return true
		else:
			_start("fire", unlit.global_position)
			chat("Going to relight the fire.")
			return true
	var burning := _nearest_fire(true)
	if burning != null and burning.fuel < 40.0 and (int(p.inv.branch) > 0 or int(p.inv.log) > 0):
		if p.global_position.distance_to(burning.global_position) < 3.0:
			_face(burning.global_position)
			if _prompt_has("add fuel"):
				world._interact()
				_inc("fuel")
				chat("Fed the fire.")
				return true
		else:
			_start("fire", burning.global_position)
			chat("The fire needs fuel.")
			return true
	if world.build.can_afford("campfire", p.inv):
		_start("build", _home)
		chat("Building a campfire.")
		return true
	if world.night_factor > 0.55 and world.build.can_afford("leanto", p.inv):
		_start("build", _home)
		chat("Building a lean-to for the night.")
		return true
	# No fire possible yet: gather toward one.
	return _work_goal()


# --- work ---------------------------------------------------------------------

## Commits to one gathering/building goal, or runs an instant job and
## returns true either way when something was done.
func _work_goal() -> bool:
	var p: PlayerController = player
	var inv: Dictionary = p.inv

	if not p.tools.has("axe") and int(inv.rock) >= 1 and int(inv.branch) >= 3:
		world._craft(0)
		_inc("craft")
		chat("Crafted a stone axe.")
		return true
	if int(inv.log) >= 1 and int(inv.plank) < 10 and (p.tools.has("axe") or p.tools.has("hatchet")):
		world._craft(1)
		_inc("craft")
		chat("Sawed planks.")
		return true

	# Rocks: branches, arrows and campfires all need them.
	if int(inv.rock) < 3:
		var rock := _nearest_rock()
		if rock != Vector3.INF:
			_start("rock", rock + Vector3(0, 0.35, 0))
			return true
		if _forage():
			return true

	# Branches for fires, lean-tos and crafting - knocked off with a rock.
	if int(inv.branch) < 8 and int(inv.rock) > 0:
		var t := _nearest_tree(true)
		if t != Vector3.INF:
			_start("branch", t + Vector3(0, 1.0, 0))
			return true
		if _forage():
			return true

	# Fire before lumber: cooked food beats raw.
	if world.build.can_afford("campfire", p.inv) and _structure_of_kind("campfire") == null:
		_start("build", _home)
		chat("Building a campfire.")
		return true
	if world.build.can_afford("leanto", p.inv) and _structure_of_kind("leanto") == null:
		_start("build", _home)
		chat("Building a lean-to.")
		return true

	# Logs with an axe - but not while starving.
	if (p.tools.has("axe") or p.tools.has("hatchet")) and int(inv.log) < 8 and p.hunger > 20.0:
		var t2 := _nearest_tree(false)
		if t2 != Vector3.INF:
			_start("log", t2 + Vector3(0, 1.0, 0))
			return true

	if world.build.can_afford("bedroll", p.inv) and _structure_of_kind("bedroll") == null:
		_start("build", _home)
		chat("Making a bedroll.")
		return true
	if world.build.can_afford("wall", p.inv) and int(inv.plank) >= 12 and _walls() < 6:
		_start("build", _home)
		chat("Raising a wall.")
		return true
	return false


# --- fishing ------------------------------------------------------------------

func _fish_step() -> void:
	var rod: FishingRod = player.rod
	if _fish_spot == Vector3.INF:
		_fish_spot = _fishing_spot(_fish_tries)
		if _fish_spot == Vector3.INF:
			chat("Can't find a fishing spot.")
			_done()
			return
	if player.global_position.distance_to(_fish_spot) > ARRIVE:
		_target = _fish_spot
		_equip("rod")
		return
	_sprint = false
	_target = Vector3.INF
	_face(_fish_look)
	if player.held != "rod":
		_equip("rod")
		return
	match rod.state:
		FishingRod.State.IDLE:
			_cast_t = 0.0
			if rod.cast_spot() == Vector3.INF:
				_fish_tries += 1
				_fish_spot = Vector3.INF
				return
			world._interact()
			_inc("cast")
		FishingRod.State.BITE:
			world._interact()
			_inc("catch")
			chat("Caught a fish!")
			_fish_tries += 1
			_fish_spot = Vector3.INF
			_done()
		FishingRod.State.CAST, FishingRod.State.WAIT:
			_cast_t += THINK
			if _cast_t > 30.0:
				world._interact()
				_cast_t = 0.0
				_fish_tries += 1
				_fish_spot = Vector3.INF
				chat("Nothing's biting here - trying another spot.")


func _fishing_spot(tries := 0) -> Vector3:
	# A waist-dry patch of shore with open water in front, not far from here.
	# `tries` walks around the lake so a dead spot gets abandoned.
	var lake: Vector2 = world.terrain.lake_center
	var from: Vector3 = player.global_position
	var base: float = atan2(from.z - lake.y, from.x - lake.x) + float(tries) * 0.9
	var best := Vector3.INF
	var best_score := 1e9
	for k in 16:
		var a: float = base + float(k % 2) * PI + float(k) * 0.4
		var dir := Vector2(cos(a), sin(a))
		for r in range(int(world.terrain.lake_radius * 0.55), int(world.terrain.lake_radius * 1.15), 2):
			var q: Vector2 = lake + dir * float(r)
			var depth: float = world.terrain.water_depth(q.x, q.y)
			if depth > -0.5 and depth < 0.4 and world.terrain.in_bounds(q.x, q.y):
				var bob: Vector2 = q - dir * 6.0
				if world.terrain.water_depth(bob.x, bob.y) > 1.2:
					var bob3 := Vector3(bob.x, ForestTerrain.WATER_LEVEL, bob.y)
					var score: float = _nearest_school_dist(bob3) \
						+ _home.distance_to(Vector3(q.x, 0.0, q.y)) * 0.3
					if score < best_score:
						best_score = score
						_fish_look = bob3
						best = Vector3(q.x, world.terrain.sample_height(q.x, q.y), q.y)
	return best


## Distance from a point to the nearest drifting school of fish.
func _nearest_school_dist(p: Vector3) -> float:
	var wm = world.wildlife
	var best := 1e9
	for sid in wm._schools.size():
		var d: float = p.distance_to(wm.school_anchor(sid))
		if d < best:
			best = d
	return best


func _water_edge() -> Vector3:
	var lake: Vector2 = world.terrain.lake_center
	var dir: Vector2 = (Vector2(lake.x, lake.y) - Vector2(player.global_position.x, player.global_position.z))
	if dir.length() < 1.0:
		dir = Vector2(1, 0)
	dir = dir.normalized()
	for r in range(2, 120, 4):
		var q: Vector2 = Vector2(player.global_position.x, player.global_position.z) + dir * float(r)
		if world.terrain.water_depth(q.x, q.y) > -0.3 and world.terrain.in_bounds(q.x, q.y):
			return Vector3(q.x, world.terrain.sample_height(q.x, q.y), q.y)
	return Vector3(lake.x, ForestTerrain.WATER_LEVEL, lake.y)


# --- cooking & ruins ----------------------------------------------------------

## Returns true when it handled cooking this tick.
func _cook_step() -> bool:
	if _raw_count() <= 0:
		return false
	var fire := _nearest_fire(true)
	if fire == null:
		return false
	if player.global_position.distance_to(fire.global_position) > ARRIVE:
		if _goal != "cook":
			_start("cook", fire.global_position)
		return true
	_face(fire.global_position)
	if _prompt_has("cook your raw food"):
		world._interact()
		_inc("cook")
		chat("Cooked supper over the fire.")
	return true


func _nearest_crate_near(pos: Vector3, radius: float) -> Structure:
	var best: Structure = null
	var bd := 1e9
	for s in world.build.slots.values():
		if s.kind != "crate" or s.looted:
			continue
		if _unreachable(s.global_position, player.global_position):
			continue
		var d: float = pos.distance_to(s.global_position)
		if d < radius and d < bd:
			bd = d
			best = s
	return best


# --- movement -----------------------------------------------------------------

func _walk_toward(pos: Vector3) -> void:
	var to: Vector3 = pos - player.global_position
	to.y = 0.0
	var d: float = to.length()
	if d < ARRIVE:
		player.touch_move = Vector2.ZERO
		player.touch_keys[KEY_SHIFT] = false
		return
	var dt: float = get_physics_process_delta_time()
	var yaw: float = atan2(-to.x, -to.z)
	if _detour > 0.0:
		_detour -= dt
		yaw += _detour_dir * 1.1
	player.rotation.y = lerp_angle(player.rotation.y, yaw, clampf(dt * 8.0, 0.0, 1.0))
	player.touch_move = Vector2(0, -1)
	player.touch_keys[KEY_SHIFT] = _sprint and d > 9.0 and player.stamina > 25.0


func _face(pos: Vector3) -> void:
	# Aim from the eye, not from the feet - prompts are ray-based.
	var eye := player.global_position + Vector3(0, 1.6, 0)
	var to := pos - eye
	var flat := Vector2(to.x, to.z).length()
	player.rotation.y = atan2(-to.x, -to.z)
	player.pitch = clampf(atan2(to.y, maxf(flat, 0.4)), -1.45, 1.45)
	player.head.rotation.x = player.pitch


func _wander_point() -> Vector3:
	var a := randf() * TAU
	var r := randf_range(10.0, 30.0)
	var p: Vector3 = _home + Vector3(cos(a) * r, 0.0, sin(a) * r)
	p.x = clampf(p.x, -ForestTerrain.HALF + 6.0, ForestTerrain.HALF - 6.0)
	p.z = clampf(p.z, -ForestTerrain.HALF + 6.0, ForestTerrain.HALF - 6.0)
	p.y = world.terrain.sample_height(p.x, p.z)
	return p


# --- helpers ------------------------------------------------------------------

func _prompt_has(what: String) -> bool:
	return world._prompt().contains(what)


func _at_water() -> bool:
	var t: ForestTerrain = world.terrain
	var pp: Vector3 = player.global_position
	return t.water_depth(pp.x, pp.z) > -1.0 and t.water_depth(pp.x, pp.z) <= 0.0 \
		or t.water_depth(pp.x + 1.5, pp.z) > 0.0 or t.water_depth(pp.x - 1.5, pp.z) > 0.0 \
		or t.water_depth(pp.x, pp.z + 1.5) > 0.0 or t.water_depth(pp.x, pp.z - 1.5) > 0.0


func _raw_count() -> int:
	var n := 0
	for k in Items.COOKS_TO:
		n += int(player.inv[k])
	return n


func _equip(item: String) -> void:
	if player.held != item:
		player.equip(item)


func _equip_rock() -> void:
	if int(player.inv.rock) > 0:
		_equip("rock")


func _equip_weapon() -> void:
	for w in WEAPONS:
		if player.tools.has(w):
			_equip(w)
			return


func _nearest_rock() -> Vector3:
	var rocks: LooseRocks = world.rocks
	var best := Vector3.INF
	var bd := 1e9
	var pp: Vector3 = player.global_position
	for i in rocks.positions.size():
		if rocks.taken[i] != 0:
			continue
		var rp: Vector3 = rocks.positions[i]
		if _unreachable(rp, pp):
			continue
		var d: float = pp.distance_to(rp)
		if d < bd and d > 0.5:
			bd = d
			best = rp
	return best


func _nearest_tree(need_branches := false) -> Vector3:
	var trees: TreeRegistry = world.trees
	var best := Vector3.INF
	var bd := 1e9
	var pp: Vector3 = player.global_position
	for id in range(trees.trees.size()):
		if float(trees.health_of(id)) <= 0.0:
			continue
		if need_branches and int(trees.trees[id].branches) <= 0:
			continue
		var tp: Vector3 = trees.position_of(id)
		if _unreachable(tp, pp):
			continue
		var d: float = pp.distance_to(tp)
		if d < bd and d > 1.2:
			bd = d
			best = tp
	return best


func _nearest_fire(want_lit: bool) -> Structure:
	var best: Structure = null
	var bd := 1e9
	for s in world.build.slots.values():
		if s.kind != "campfire" or s.is_lit() != want_lit:
			continue
		var d: float = player.global_position.distance_to(s.global_position)
		if d < bd:
			bd = d
			best = s
	return best


func _structure_of_kind(kind: String) -> Structure:
	for s in world.build.slots.values():
		if s.kind == kind:
			return s
	return null


func _walls() -> int:
	var n := 0
	for s in world.build.slots.values():
		if s.kind == "wall":
			n += 1
	return n


## Too high above or below the player to walk to, or blacklisted recently,
## or too close to a prowling bear.
func _unreachable(pos: Vector3, from: Vector3) -> bool:
	if absf(pos.y - from.y) > 4.0:
		return true
	var bear := _bear()
	if bear != null and pos.distance_to(bear.global_position) < 40.0:
		return true
	var key := pos.snapped(Vector3(2, 8, 2))
	if _avoid.has(key):
		if Time.get_ticks_msec() < int(_avoid[key]):
			return true
		_avoid.erase(key)
	return false


## Nothing useful within reach - roam somewhere new, then search again.
func _forage() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var p: Vector3 = world.terrain.random_walkable_point(rng, 60)
	if p == Vector3.ZERO:
		return false
	_start("idle", p, 25.0)
	_sprint = true
	chat("Exploring for resources.")
	return true


# --- building -----------------------------------------------------------------

## Committed to building: walk home, aim at the ground, place the ghost.
func _build_step() -> void:
	var kind := _wanted_piece()
	if kind == "":
		_done()
		return
	if player.global_position.distance_to(_home) > 3.0:
		_target = _home
		return
	var kinds: Array = BuildSystem.PIECES.keys()
	if not world.build.active:
		world._set_build(true)
	world.build.select(kinds.find(kind))
	var ahead: Vector3 = player.global_position + Vector3(0, -0.3, 0) \
		- player.global_transform.basis.z * 2.5
	_face(ahead)
	if world.build.plan.is_empty():
		return
	if world.build.plan.ok:
		world._place_piece()
		_inc("build")
		world._set_build(false)
		_build_fails = 0
		chat("Built: %s." % BuildSystem.PIECES[kind].label)
		_done()
		return
	_build_fails += 1
	world._set_build(false)
	if _build_fails > 6:
		_build_fails = 0
		_build_angle += 1.1
		_home = _home + Vector3(cos(_build_angle), 0.0, sin(_build_angle)) * 4.0
		_home.y = world.terrain.sample_height(_home.x, _home.z)


func _wanted_piece() -> String:
	var inv: Dictionary = player.inv
	if world.build.can_afford("campfire", inv) and _structure_of_kind("campfire") == null:
		return "campfire"
	if world.build.can_afford("leanto", inv) and _structure_of_kind("leanto") == null:
		return "leanto"
	if world.build.can_afford("bedroll", inv) and _structure_of_kind("bedroll") == null:
		return "bedroll"
	if world.build.can_afford("wall", inv) and int(inv.plank) >= 12 and _walls() < 6:
		return "wall"
	return ""
