class_name TouchControls
extends CanvasLayer

## On-screen controls for phones and tablets. Left thumb: floating stick to
## walk (tap the lower-left of the screen). Right thumb: drag anywhere else to
## look around. Buttons stand in for the keyboard actions: use/attack, jump,
## sneak, sprint, interact, craft, build and the number menus.
##
## Movement, jump, sneak and sprint are pushed straight onto the player; menu
## keys are injected as InputEventKey so the existing handlers run unchanged.

const STICK_RADIUS := 76.0
const STICK_ZONE_X := 0.45        # fraction of screen width for the stick side
const STICK_ZONE_Y := 0.30        # ...and how low the touch must start
const LOOK_SENS := 0.0062
const BTN := 58.0
const BTN_BIG := 74.0

var world: Node3D
var player: PlayerController

var _stick_touch := -1
var _stick_center := Vector2.ZERO
var _stick_base: Control
var _stick_knob: Control
var _look_touch := -1
var _look_accum := Vector2.ZERO
var _move := Vector2.ZERO

var _num_row: HBoxContainer
var _wheel_row: HBoxContainer
var _restart: Button
var _sprint: Button
var _sneak: Button


func setup(w: Node3D, p: PlayerController) -> void:
	world = w
	player = p
	layer = 10

	_stick_base = _circle(Color(0.9, 0.9, 0.9, 0.16), Color(0.9, 0.9, 0.9, 0.35))
	_stick_knob = _circle(Color(1, 1, 1, 0.30), Color(1, 1, 1, 0.55))
	_stick_base.visible = false
	_stick_knob.visible = false

	var right := Vector2(1, 1)
	var left := Vector2(0, 1)

	_use(_mk("USE", BTN_BIG), right, Vector2(-BTN_BIG - 16, -BTN_BIG - 16), _on_use)

	# The robot button: top-right, under the day/stats panel.
	var robot := RobotButton.new()
	_place(robot, Vector2(1, 0), Vector2(-BTN - 14, 108))
	robot.toggled.connect(func(on: bool) -> void: world.ai.set_active(on))
	add_child(robot)
	_hold(_mk("JUMP", BTN), right, Vector2(-BTN_BIG - 16 - BTN - 14, -BTN_BIG - 10), KEY_SPACE)
	_sneak = _toggle(_mk("SNEAK", BTN), right, Vector2(-BTN_BIG - 16, -BTN_BIG - 16 - BTN - 14), KEY_C)
	_key(_mk("E", BTN), right, Vector2(-BTN_BIG - 16 - BTN - 14, -BTN_BIG - 16 - BTN - 14 + 8), KEY_E)
	_key(_mk("BAG", BTN), right, Vector2(-BTN - 10, -BTN * 2 - 40), KEY_TAB)
	_key(_mk("BLD", BTN), right, Vector2(-BTN * 2 - 20, -BTN * 2 - 40), KEY_B)

	_sprint = _toggle(_mk("RUN", BTN), left, Vector2(STICK_RADIUS * 2.0 + 26, -BTN - 26), KEY_SHIFT)
	_key(_mk("Q", 46), left, Vector2(STICK_RADIUS * 2.0 + 26, -BTN - 26 - 52), KEY_Q)
	_key(_mk("X", 46), left, Vector2(STICK_RADIUS * 2.0 + 26 + 52, -BTN - 26), KEY_X)
	_key(_mk("Z", 46), left, Vector2(STICK_RADIUS * 2.0 + 26 + 104, -BTN - 26), KEY_Z)
	_key(_mk("R", 46), left, Vector2(STICK_RADIUS * 2.0 + 26 + 52, -BTN - 26 - 52), KEY_R)

	_num_row = HBoxContainer.new()
	_num_row.add_theme_constant_override("separation", 8)
	_num_row.anchor_left = 0.5
	_num_row.anchor_right = 0.5
	_num_row.anchor_top = 1.0
	_num_row.anchor_bottom = 1.0
	_num_row.offset_left = -150
	_num_row.offset_right = 150
	_num_row.offset_top = -BTN - 16
	_num_row.offset_bottom = -16
	_num_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_num_row)
	for n in 6:
		var b := _mk(str(n + 1), 46)
		b.pressed.connect(_tap_key.bind(KEY_1 + n))
		_num_row.add_child(b)
	_num_row.visible = false

	_wheel_row = HBoxContainer.new()
	_wheel_row.add_theme_constant_override("separation", 8)
	_wheel_row.anchor_left = 0.5
	_wheel_row.anchor_right = 0.5
	_wheel_row.anchor_top = 1.0
	_wheel_row.anchor_bottom = 1.0
	_wheel_row.offset_left = -100
	_wheel_row.offset_right = 100
	_wheel_row.offset_top = -BTN - 16 - 58
	_wheel_row.offset_bottom = -16 - 58
	_wheel_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wheel_row)
	var wl := _mk("<", 46)
	wl.pressed.connect(func() -> void: world.build.cycle(-1))
	_wheel_row.add_child(wl)
	var wr := _mk(">", 46)
	wr.pressed.connect(func() -> void: world.build.cycle(1))
	_wheel_row.add_child(wr)
	_wheel_row.visible = false

	_restart = _mk("TRY AGAIN", BTN)
	_restart.anchor_left = 0.5
	_restart.anchor_right = 0.5
	_restart.anchor_top = 0.5
	_restart.anchor_bottom = 0.5
	_restart.offset_left = -110
	_restart.offset_right = 110
	_restart.offset_top = 90
	_restart.offset_bottom = 90 + BTN
	_restart.pressed.connect(func() -> void: _tap_key(KEY_ENTER))
	add_child(_restart)
	_restart.visible = false


func _process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	player.touch_move = _move
	if _look_accum != Vector2.ZERO:
		if player.alive:
			player.apply_look(_look_accum, LOOK_SENS)
		_look_accum = Vector2.ZERO
	var menu_open: bool = world.craft_open or world.build.active
	_num_row.visible = menu_open
	_wheel_row.visible = world.build.active
	_restart.visible = world.game_over


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_started(event.index, event.position)
		else:
			_touch_ended(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_touch:
			_stick_move(event.position)
		elif event.index == _look_touch:
			_look_accum += event.relative


func _touch_started(index: int, pos: Vector2) -> void:
	if _over_button(pos):
		return
	var vs := get_viewport().get_visible_rect().size
	if pos.x < vs.x * STICK_ZONE_X and pos.y > vs.y * STICK_ZONE_Y and _stick_touch == -1:
		_stick_touch = index
		_stick_center = pos
		_stick_base.position = pos - Vector2.ONE * STICK_RADIUS
		_stick_base.visible = true
		_stick_knob.position = pos - Vector2.ONE * 28.0
		_stick_knob.visible = true
	elif _look_touch == -1:
		_look_touch = index


func _touch_ended(index: int) -> void:
	if index == _stick_touch:
		_stick_touch = -1
		_move = Vector2.ZERO
		_stick_base.visible = false
		_stick_knob.visible = false
	elif index == _look_touch:
		_look_touch = -1


func _stick_move(pos: Vector2) -> void:
	var v := pos - _stick_center
	if v.length() > STICK_RADIUS:
		v = v.normalized() * STICK_RADIUS
	_stick_knob.position = _stick_center + v - Vector2.ONE * 28.0
	var n := v / STICK_RADIUS
	if n.length() < 0.16:
		n = Vector2.ZERO
	_move = n


func _over_button(pos: Vector2) -> bool:
	for c in get_children():
		if c is BaseButton and c.visible and (c as Control).get_global_rect().has_point(pos):
			return true
	return false


func _circle(fill: Color, ring: Color) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		c.draw_circle(Vector2.ONE * STICK_RADIUS, STICK_RADIUS, fill)
		c.draw_arc(Vector2.ONE * STICK_RADIUS, STICK_RADIUS, 0.0, TAU, 40, ring, 2.0, true))
	c.custom_minimum_size = Vector2.ONE * STICK_RADIUS * 2.0
	add_child(c)
	return c


func _mk(text: String, size := BTN) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2.ONE * size
	b.add_theme_font_size_override("font_size", 17 if size >= BTN else 15)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.05, 0.42)
	sb.set_corner_radius_all(12)
	b.add_theme_stylebox_override("normal", sb)
	var sb2 := sb.duplicate()
	sb2.bg_color = Color(0.25, 0.38, 0.22, 0.55)
	b.add_theme_stylebox_override("pressed", sb2)
	var sb3 := sb.duplicate()
	sb3.bg_color = Color(0.14, 0.22, 0.12, 0.5)
	b.add_theme_stylebox_override("hover", sb3)
	return b


## Anchor a control to a screen corner with a pixel offset.
func _place(c: Control, corner: Vector2, off: Vector2) -> void:
	c.anchor_left = corner.x
	c.anchor_right = corner.x
	c.anchor_top = corner.y
	c.anchor_bottom = corner.y
	c.offset_left = off.x
	c.offset_right = off.x + c.custom_minimum_size.x
	c.offset_top = off.y
	c.offset_bottom = off.y + c.custom_minimum_size.y


func _use(b: Button, corner: Vector2, off: Vector2, cb: Callable) -> void:
	_place(b, corner, off)
	b.pressed.connect(cb)
	add_child(b)


## Hold-to-press key (jump).
func _hold(b: Button, corner: Vector2, off: Vector2, code: int) -> void:
	_place(b, corner, off)
	b.button_down.connect(func() -> void: player.touch_keys[code] = true)
	b.button_up.connect(func() -> void: player.touch_keys[code] = false)
	add_child(b)


## Toggle key (sprint, sneak).
func _toggle(b: Button, corner: Vector2, off: Vector2, code: int) -> Button:
	_place(b, corner, off)
	b.toggle_mode = true
	b.toggled.connect(func(on: bool) -> void: player.touch_keys[code] = on)
	add_child(b)
	return b


## One-shot key press (E, Tab, B, Q, X, Z, R, digits).
func _key(b: Button, corner: Vector2, off: Vector2, code: int) -> void:
	_place(b, corner, off)
	b.pressed.connect(_tap_key.bind(code))
	add_child(b)


func _on_use() -> void:
	if world.build.active:
		world._place_piece()
	else:
		world._use_tool()


func _tap_key(code: int) -> void:
	var down := InputEventKey.new()
	down.keycode = code as Key
	down.physical_keycode = code as Key
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventKey.new()
	up.keycode = code as Key
	up.physical_keycode = code as Key
	up.pressed = false
	Input.parse_input_event(up)


## A little robot face drawn in code - no icon fonts needed.
class RobotButton extends Button:

	func _init() -> void:
		custom_minimum_size = Vector2.ONE * 58
		toggle_mode = true
		flat = true
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.07, 0.05, 0.35)
		sb.set_corner_radius_all(12)
		add_theme_stylebox_override("normal", sb)
		var sb2 := sb.duplicate()
		sb2.bg_color = Color(0.16, 0.32, 0.14, 0.55)
		add_theme_stylebox_override("pressed", sb2)
		var sb3 := sb.duplicate()
		sb3.bg_color = Color(0.10, 0.16, 0.09, 0.45)
		add_theme_stylebox_override("hover", sb3)

	func _draw() -> void:
		var c := Color(0.45, 0.95, 0.55) if button_pressed else Color(0.92, 0.92, 0.92, 0.85)
		var cx := size.x * 0.5
		var head := Rect2(cx - 13.0, 16.0, 26.0, 20.0)
		draw_rect(head, c, false, 2.2)
		draw_circle(Vector2(cx - 6.0, 26.0), 2.4, c)
		draw_circle(Vector2(cx + 6.0, 26.0), 2.4, c)
		draw_line(Vector2(cx, 16.0), Vector2(cx, 8.0), c, 2.2)
		draw_circle(Vector2(cx, 6.5), 2.2, c)
		draw_line(Vector2(cx - 19.0, 42.0), Vector2(cx + 19.0, 42.0), c, 2.2)
		draw_line(Vector2(cx - 13.0, 48.0), Vector2(cx + 13.0, 48.0), c, 2.2)
