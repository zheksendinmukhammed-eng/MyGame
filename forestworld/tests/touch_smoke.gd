extends SceneTree

## Headless smoke test for the touch overlay. Run from the project folder with:
##   godot --path <project> --headless --fixed-fps 60 -s tests/touch_smoke.gd -- --touch
##
## Touch positions are driven through the handlers directly: in headless mode
## parse_input_event runs stretch-transform math against a fake window size.

var fails := 0


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run()


func _drag(idx: int, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.relative = rel
	world_touch_controls()._input(ev)


func world_touch_controls():
	return _world.touch_controls


var _world


func _run() -> void:
	_world = load("res://scenes/main.tscn").instantiate()
	root.add_child(_world)
	await wait(1.0)

	var tc = _world.touch_controls
	var p = _world.player
	check(tc != null, "touch overlay created (--touch)")
	check(p.touch_active, "player is in touch mode")
	if tc == null:
		quit(1 if fails > 0 else 0)
		return

	# Left thumb: the stick engages and drives the player's move vector.
	tc._touch_started(0, Vector2(120, 560))
	check(tc._stick_touch == 0, "stick takes the lower-left touch")
	_drag(0, Vector2(0, -60))
	tc._stick_move(Vector2(120, 500))
	await wait(0.2)
	check(p.touch_move.length() > 0.5, "stick drag moves the player (fwd)")
	check(p.velocity.length() > 0.5, "the player actually walks")

	# Right thumb: dragging elsewhere looks around.
	var yaw0: float = p.rotation.y
	tc._touch_started(1, Vector2(900, 300))
	check(tc._look_touch == 1, "right-side touch becomes the look finger")
	_drag(1, Vector2(40, 0))
	await wait(0.3)
	check(absf(p.rotation.y - yaw0) > 0.05, "right-side drag turns the view")
	tc._touch_ended(1)
	await wait(0.1)

	tc._touch_ended(0)
	await wait(0.2)
	check(tc._stick_touch == -1 and p.touch_move == Vector2.ZERO, "releasing the stick stops walking")

	# Injected keys drive the menus.
	tc._tap_key(KEY_TAB)
	await wait(0.2)
	check(_world.craft_open, "injected Tab opens the craft menu")
	tc._tap_key(KEY_TAB)
	await wait(0.2)
	check(not _world.craft_open, "injected Tab closes the craft menu")

	# The use button swings the held tool.
	check(p.alive, "player alive before use")
	tc._on_use()
	await wait(0.3)
	check(p.alive, "player still alive after use")

	print("ALL PASSED (0 failed)" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
