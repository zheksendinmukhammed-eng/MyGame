extends Node3D

const LANE_X := [-2.2, 0.0, 2.2]
const SEGMENT_LEN := 12.0
const SEGMENT_COUNT := 14
const ROAD_WIDTH := 7.2
const SPAWN_Z := -90.0
const KILL_Z := 14.0

const GRAVITY := 28.0
const JUMP_V := 10.0
const SLIDE_TIME := 0.8

var speed := 10.0
var lane := 1
var started := false
var running := false
var crashed := false
var grounded := true
var sliding := false
var slide_time := 0.0
var vel_y := 0.0
var score := 0.0
var coins := 0
var spawn_acc := 5.0
var shake := 0.0

var touch_start := Vector2.ZERO
var touch_active := false

var segments: Array = []

var road_mat: StandardMaterial3D
var ground_mat: StandardMaterial3D
var metal_mat: StandardMaterial3D
var coin_mat: StandardMaterial3D
var building_mat: StandardMaterial3D
var stripe_mat: StandardMaterial3D
var low_mat: StandardMaterial3D
var high_mat: StandardMaterial3D

var movers: Node3D
var player: Area3D
var player_cs: CollisionShape3D
var player_mesh: MeshInstance3D
var cam: Camera3D
var score_label: Label
var coins_label: Label
var hint_label: Label
var over_panel: Control
var over_score: Label
var rng := RandomNumberGenerator.new()

var snd_coin: AudioStreamPlayer
var snd_jump: AudioStreamPlayer
var snd_slide: AudioStreamPlayer
var snd_crash: AudioStreamPlayer


func _ready() -> void:
	rng.randomize()
	movers = Node3D.new()
	add_child(movers)
	_build_environment()
	_build_materials()
	_build_sounds()
	_build_road()
	_build_player()
	_build_ui()


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.03, 0.09)
	sky_mat.sky_horizon_color = Color(0.09, 0.11, 0.24)
	sky_mat.ground_bottom_color = Color(0.01, 0.01, 0.03)
	sky_mat.ground_horizon_color = Color(0.07, 0.08, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_light_color = Color(0.04, 0.05, 0.11)
	env.fog_density = 0.009
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.55
	moon.shadow_enabled = true
	add_child(moon)

	cam = Camera3D.new()
	cam.position = Vector3(0, 3.4, 7.0)
	cam.rotation_degrees = Vector3(-19.0, 0.0, 0.0)
	cam.fov = 78.0
	add_child(cam)


func _build_materials() -> void:
	road_mat = StandardMaterial3D.new()
	road_mat.albedo_texture = load("res://assets/textures/road.jpg")
	road_mat.albedo_color = Color(0.5, 0.5, 0.6)
	road_mat.uv1_triplanar = true
	road_mat.uv1_scale = Vector3(0.25, 0.25, 0.25)
	road_mat.roughness = 0.85

	ground_mat = StandardMaterial3D.new()
	ground_mat.albedo_texture = load("res://assets/textures/ground.jpg")
	ground_mat.albedo_color = Color(0.28, 0.28, 0.36)
	ground_mat.uv1_triplanar = true
	ground_mat.uv1_scale = Vector3(0.16, 0.16, 0.16)
	ground_mat.roughness = 1.0

	metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_texture = load("res://assets/textures/metal.jpg")
	metal_mat.albedo_color = Color(0.45, 0.5, 0.65)
	metal_mat.uv1_triplanar = true
	metal_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	metal_mat.metallic = 0.4
	metal_mat.roughness = 0.5

	building_mat = StandardMaterial3D.new()
	var windows: Texture2D = load("res://assets/textures/windows.jpg")
	building_mat.albedo_texture = windows
	building_mat.emission_enabled = true
	building_mat.emission_texture = windows
	building_mat.emission = Color(1, 1, 1)
	building_mat.emission_energy_multiplier = 0.85
	building_mat.uv1_triplanar = true
	building_mat.uv1_scale = Vector3(0.22, 0.22, 0.22)
	building_mat.roughness = 0.9

	stripe_mat = StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.02, 0.05, 0.08)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(0.0, 0.75, 1.0)
	stripe_mat.emission_energy_multiplier = 2.0

	low_mat = StandardMaterial3D.new()
	low_mat.albedo_texture = load("res://assets/textures/metal.jpg")
	low_mat.albedo_color = Color(1.0, 0.5, 0.45)
	low_mat.uv1_triplanar = true
	low_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	low_mat.emission_enabled = true
	low_mat.emission = Color(0.45, 0.04, 0.02)
	low_mat.emission_energy_multiplier = 0.8
	low_mat.metallic = 0.3
	low_mat.roughness = 0.5

	high_mat = StandardMaterial3D.new()
	high_mat.albedo_texture = load("res://assets/textures/metal.jpg")
	high_mat.albedo_color = Color(0.95, 0.75, 0.35)
	high_mat.uv1_triplanar = true
	high_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	high_mat.emission_enabled = true
	high_mat.emission = Color(0.5, 0.3, 0.0)
	high_mat.emission_energy_multiplier = 0.8
	high_mat.metallic = 0.3
	high_mat.roughness = 0.5

	coin_mat = StandardMaterial3D.new()
	coin_mat.albedo_color = Color(1.0, 0.8, 0.1)
	coin_mat.metallic = 0.85
	coin_mat.roughness = 0.25
	coin_mat.emission_enabled = true
	coin_mat.emission = Color(0.7, 0.45, 0.05)
	coin_mat.emission_energy_multiplier = 1.4


func _build_sounds() -> void:
	snd_coin = _make_snd("res://assets/sounds/coin.wav", -4.0)
	snd_jump = _make_snd("res://assets/sounds/jump.wav", -8.0)
	snd_slide = _make_snd("res://assets/sounds/slide.wav", -8.0)
	snd_crash = _make_snd("res://assets/sounds/crash.wav", -3.0)


func _make_snd(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


func _build_road() -> void:
	for i in SEGMENT_COUNT:
		var seg := Node3D.new()
		seg.position = Vector3(0, 0, 4.0 - i * SEGMENT_LEN)
		add_child(seg)
		segments.append(seg)

		var road := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(ROAD_WIDTH, 0.2, SEGMENT_LEN)
		rm.material = road_mat
		road.mesh = rm
		road.position = Vector3(0, -0.1, 0)
		seg.add_child(road)

		for lx in [-1.1, 1.1]:
			var stripe := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.16, 0.02, SEGMENT_LEN - 2.4)
			sm.material = stripe_mat
			stripe.mesh = sm
			stripe.position = Vector3(lx, 0.02, 0)
			seg.add_child(stripe)

		for bx in [-4.1, 4.1]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, 1.0, SEGMENT_LEN)
			bm.material = metal_mat
			bar.mesh = bm
			bar.position = Vector3(bx, 0.5, 0)
			seg.add_child(bar)

		var ground := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(60.0, 0.2, SEGMENT_LEN)
		gm.material = ground_mat
		ground.mesh = gm
		ground.position = Vector3(0, -0.16, 0)
		seg.add_child(ground)

		for side in [-1.0, 1.0]:
			for b in 2:
				var bl := MeshInstance3D.new()
				var bm2 := BoxMesh.new()
				var w := rng.randf_range(4.0, 7.0)
				var h := rng.randf_range(6.0, 16.0)
				bm2.size = Vector3(w, h, 5.0)
				bm2.material = building_mat
				bl.mesh = bm2
				bl.position = Vector3(
					side * rng.randf_range(8.0, 12.0),
					h / 2.0 - 0.1,
					-3.0 + b * 6.0 + rng.randf_range(-1.0, 1.0)
				)
				seg.add_child(bl)


func _build_player() -> void:
	player = Area3D.new()
	add_child(player)

	player_cs = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 1.7, 0.9)
	player_cs.shape = shape
	player_cs.position = Vector3(0, 0.85, 0)
	player.add_child(player_cs)

	player_mesh = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.42
	cap.height = 1.5
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(1.0, 0.5, 0.15)
	pm.roughness = 0.4
	pm.emission_enabled = true
	pm.emission = Color(0.6, 0.2, 0.02)
	pm.emission_energy_multiplier = 0.6
	cap.material = pm
	player_mesh.mesh = cap
	player_mesh.position = Vector3(0, 0.85, 0)
	player.add_child(player_mesh)

	player.area_entered.connect(_on_player_hit)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	score_label = Label.new()
	score_label.position = Vector2(24, 18)
	score_label.text = "Счёт: 0"
	score_label.add_theme_font_size_override("font_size", 36)
	score_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	score_label.add_theme_constant_override("outline_size", 10)
	ui.add_child(score_label)

	coins_label = Label.new()
	coins_label.position = Vector2(24, 64)
	coins_label.text = "Монеты: 0"
	coins_label.add_theme_font_size_override("font_size", 28)
	coins_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	coins_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	coins_label.add_theme_constant_override("outline_size", 8)
	ui.add_child(coins_label)

	hint_label = Label.new()
	hint_label.text = "Свайп ←/→ — полоса   Свайп ↑ — прыжок   Свайп ↓ — подкат\n\nНАЖМИ, ЧТОБЫ НАЧАТЬ"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 24)
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint_label.add_theme_constant_override("outline_size", 8)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	ui.add_child(hint_label)
	hint_label.offset_top -= 150
	hint_label.offset_bottom -= 150

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(cc)

	over_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.02, 0.1, 0.85)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 28
	sb.content_margin_bottom = 28
	over_panel.add_theme_stylebox_override("panel", sb)
	cc.add_child(over_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	over_panel.add_child(vbox)

	var over_title := Label.new()
	over_title.text = "Игра окончена"
	over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_title.add_theme_font_size_override("font_size", 44)
	over_title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	vbox.add_child(over_title)

	over_score = Label.new()
	over_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_score.add_theme_font_size_override("font_size", 28)
	vbox.add_child(over_score)

	var over_hint := Label.new()
	over_hint.text = "Коснитесь экрана, чтобы сыграть ещё раз"
	over_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_hint.add_theme_font_size_override("font_size", 20)
	over_hint.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
	vbox.add_child(over_hint)

	over_panel.visible = false


func _process(delta: float) -> void:
	if shake > 0.0:
		shake = maxf(shake - delta, 0.0)
		cam.h_offset = rng.randf_range(-0.2, 0.2) * shake / 0.4
		cam.v_offset = rng.randf_range(-0.2, 0.2) * shake / 0.4
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0

	if not running:
		return

	score += speed * delta
	speed = minf(speed + delta * 0.45, 34.0)
	cam.fov = clampf(78.0 + (speed - 10.0) * 0.5, 78.0, 95.0)

	for seg in segments:
		seg.position.z += speed * delta
		if seg.position.z > KILL_Z - 2.0:
			seg.position.z -= SEGMENT_COUNT * SEGMENT_LEN

	for child in movers.get_children():
		child.position.z += speed * delta
		if child.is_in_group("coin"):
			child.rotate_y(delta * 4.0)
		if child.position.z > KILL_Z:
			child.queue_free()

	if not grounded:
		vel_y -= GRAVITY * delta
		player.position.y += vel_y * delta
		if player.position.y <= 0.0:
			player.position.y = 0.0
			vel_y = 0.0
			grounded = true

	if sliding:
		slide_time -= delta
		if slide_time <= 0.0:
			_end_slide()

	var target_x: float = LANE_X[lane]
	player.position.x = lerpf(player.position.x, target_x, minf(12.0 * delta, 1.0))
	player.rotation.z = clampf(-(target_x - player.position.x) * 0.4, -0.4, 0.4)

	spawn_acc += speed * delta
	if spawn_acc >= 9.0:
		spawn_acc = 0.0
		_spawn_pattern()

	score_label.text = "Счёт: %d" % int(score)
	coins_label.text = "Монеты: %d" % coins


func _spawn_pattern() -> void:
	if rng.randf() < 0.6:
		var lanes := [0, 1, 2]
		lanes.shuffle()
		var blocked := 1
		if rng.randf() < 0.45:
			blocked = 2
		for i in blocked:
			var z := SPAWN_Z - rng.randf() * 3.0
			var t := rng.randf()
			if t < 0.4:
				_spawn_obstacle(lanes[i], z, "full")
			elif t < 0.7:
				_spawn_obstacle(lanes[i], z, "low")
				if rng.randf() < 0.5:
					_spawn_coin_arc(lanes[i], z)
			else:
				_spawn_obstacle(lanes[i], z, "high")
		for i in range(blocked, 3):
			if rng.randf() < 0.35:
				_spawn_coin(lanes[i], 1.1, SPAWN_Z - rng.randf() * 3.0)
	else:
		var l := rng.randi_range(0, 2)
		for j in 4:
			_spawn_coin(l, 1.1, SPAWN_Z - j * 2.2)


func _spawn_obstacle(l: int, z: float, type: String) -> void:
	var ob := Area3D.new()
	ob.add_to_group("obstacle")
	ob.position = Vector3(LANE_X[l], 0, z)
	movers.add_child(ob)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()

	if type == "low":
		shape.size = Vector3(1.6, 0.8, 1.4)
		bm.size = Vector3(1.8, 0.8, 1.6)
		bm.material = low_mat
		cs.position = Vector3(0, 0.4, 0)
		mesh.position = Vector3(0, 0.4, 0)
	elif type == "high":
		shape.size = Vector3(1.6, 1.3, 1.2)
		bm.size = Vector3(1.8, 1.3, 1.4)
		bm.material = high_mat
		cs.position = Vector3(0, 1.75, 0)
		mesh.position = Vector3(0, 1.75, 0)
	else:
		shape.size = Vector3(1.6, 1.9, 1.6)
		bm.size = Vector3(1.8, 1.9, 1.8)
		bm.material = metal_mat
		cs.position = Vector3(0, 0.95, 0)
		mesh.position = Vector3(0, 0.95, 0)

	cs.shape = shape
	ob.add_child(cs)
	mesh.mesh = bm
	ob.add_child(mesh)


func _spawn_coin(l: int, y: float, z: float) -> void:
	var coin := Area3D.new()
	coin.add_to_group("coin")
	coin.position = Vector3(LANE_X[l], y, z)
	movers.add_child(coin)

	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.6
	cs.shape = shape
	coin.add_child(cs)

	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 0.14
	cm.material = coin_mat
	mesh.mesh = cm
	mesh.rotation_degrees = Vector3(90, 0, 0)
	coin.add_child(mesh)


func _spawn_coin_arc(l: int, z: float) -> void:
	var ys := [0.9, 1.6, 1.6, 0.9]
	var zs := [2.4, 0.8, -0.8, -2.4]
	for i in 4:
		_spawn_coin(l, ys[i], z + zs[i])


func _burst(pos: Vector3, col: Color, count: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = count
	p.lifetime = 0.6
	p.explosiveness = 1.0
	p.direction = Vector3(0, 1, 0)
	p.spread = 75.0
	p.gravity = Vector3(0, -12, 0)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.14
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.5
	m.material = mat
	p.mesh = m
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func _on_player_hit(area: Area3D) -> void:
	if not running:
		return
	if area.is_in_group("coin"):
		coins += 1
		_burst(area.position, Color(1.0, 0.8, 0.1), 14)
		snd_coin.play()
		area.queue_free()
	elif area.is_in_group("obstacle"):
		_burst(player.position + Vector3(0, 0.9, 0), Color(1.0, 0.3, 0.1), 26)
		_game_over()


func _game_over() -> void:
	running = false
	crashed = true
	shake = 0.4
	snd_crash.play()
	over_score.text = "Счёт: %d   Монеты: %d" % [int(score), coins]
	over_panel.visible = true
	hint_label.visible = false


func _start_game() -> void:
	started = true
	running = true
	hint_label.visible = false


func _move_lane(dir: int) -> void:
	lane = clampi(lane + dir, 0, 2)


func _try_jump() -> void:
	if sliding:
		_end_slide()
	if grounded:
		vel_y = JUMP_V
		grounded = false
		snd_jump.play()


func _try_slide() -> void:
	if not grounded:
		vel_y = -16.0
		return
	if sliding:
		return
	sliding = true
	slide_time = SLIDE_TIME
	player_cs.shape.size = Vector3(0.9, 0.8, 0.9)
	player_cs.position = Vector3(0, 0.4, 0)
	player_mesh.scale = Vector3(1.0, 0.5, 1.0)
	player_mesh.position = Vector3(0, 0.45, 0)
	snd_slide.play()


func _end_slide() -> void:
	sliding = false
	player_cs.shape.size = Vector3(0.9, 1.7, 0.9)
	player_cs.position = Vector3(0, 0.85, 0)
	player_mesh.scale = Vector3(1.0, 1.0, 1.0)
	player_mesh.position = Vector3(0, 0.85, 0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_start = event.position
			touch_active = true
			if not running:
				_press_continue()
		elif touch_active:
			touch_active = false
			_handle_gesture(event.position - touch_start, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if not running:
			_press_continue()
			return
		var k: int = event.keycode
		if k == KEY_LEFT or k == KEY_A:
			_move_lane(-1)
		elif k == KEY_RIGHT or k == KEY_D:
			_move_lane(1)
		elif k == KEY_UP or k == KEY_W or k == KEY_SPACE:
			_try_jump()
		elif k == KEY_DOWN or k == KEY_S:
			_try_slide()


func _press_continue() -> void:
	if crashed:
		get_tree().reload_current_scene()
	elif not started:
		_start_game()


func _handle_gesture(d: Vector2, pos: Vector2) -> void:
	if not running:
		return
	if absf(d.y) > 70.0 and absf(d.y) > absf(d.x):
		if d.y < 0.0:
			_try_jump()
		else:
			_try_slide()
	elif absf(d.x) > 70.0:
		_move_lane(1 if d.x > 0.0 else -1)
	else:
		var vp := get_viewport().get_visible_rect().size
		_move_lane(1 if pos.x >= vp.x * 0.5 else -1)
