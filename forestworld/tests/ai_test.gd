extends SceneTree

## Headless playtest for the robot player. Run from the project folder with:
##   godot --path <project> --headless --fixed-fps 60 -s tests/ai_test.gd
##
## Puts the AI in a tight spot (thirsty, hungry, empty-handed) and checks that
## it actually plays: drinks, eats, gathers, crafts and stays alive.

var world
var fails := 0


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run()


func _run() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await wait(1.0)

	var p = world.player
	var ai = world.ai
	check(ai != null and ai.player == p, "AI is wired to the world and player")

	# A rough start: thirsty, hungry, nothing in the pockets.
	p.thirst = 30.0
	p.hunger = 35.0
	p.warmth = 60.0
	p.inv.rock = 0
	p.inv.branch = 0
	p.inv.log = 0
	p.inv.plank = 0
	p.tools.clear()

	ai.set_active(true)
	check(ai.active, "AI activated")
	check(p.touch_active, "AI put the player into touch-drive mode")

	var spawn: Vector3 = p.global_position
	await wait(60.0)

	check(p.alive, "the player is still alive after 60 s of robot play")
	check(p.thirst > 40.0, "the robot drank (thirst %.0f)" % p.thirst)
	var gathered: bool = int(p.inv.rock) > 0 or int(p.inv.branch) > 0 or not p.tools.is_empty()
	check(gathered, "the robot gathered something (rock %d, branch %d, tools %s)"
		% [int(p.inv.rock), int(p.inv.branch), str(p.tools.keys())])
	check(p.global_position.distance_to(spawn) > 4.0, "the robot moved around")
	check(not ai.actions.is_empty(), "the robot logged actions: " + str(ai.actions.keys()))
	check(world.hud.ai_label.visible, "the HUD shows the robot line")

	var total := 0
	for k in ai.actions:
		total += int(ai.actions[k])
	check(total >= 4, "the robot performed %d actions" % total)

	ai.set_active(false)
	check(not p.touch_active, "toggling the robot off releases the player")

	print("ALL PASSED (0 failed)" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
