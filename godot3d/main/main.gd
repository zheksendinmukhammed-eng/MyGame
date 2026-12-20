extends Node3D

const LANE_X := [-2.2, 0.0, 2.2]
const SEGMENT_LEN := 12.0
const SEGMENT_COUNT := 14
const ROAD_WIDTH := 7.2
const SPAWN_Z := -90.0
const KILL_Z := 14.0

var speed := 10.0
var lane := 1
var running := true
var score := 0.0
var coins := 0
var spawn_acc := 5.0

var segments: Array = []
var coins_nodes: Array = []

var road_mat: StandardMaterial3D
var ground_mat: StandardMaterial3D
var metal_mat: StandardMaterial3D
var coin_mat: StandardMaterial3D

var movers: Node3D
var player: Area3D
var score_label: Label
var coins_label: Label
var hint_label: Label
var over_panel: Control
var over_score: Label
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	movers = Node3D.new()
	add_child(movers)
	_build_environment()
	_build_materials()
	_build_road()
	_build_player()
	_build_ui()


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.5, 0.92)
	sky_mat.sky_horizon_color = Color(0.78, 0.86, 0.95)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.32)
	sky_mat.ground_horizon_color = Color(0.7, 0.75, 0.8)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.87, 0.95)
	env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -28.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 3.4, 7.0)
	cam.rotation_degrees = Vector3(-19.0, 0.0, 0.0)
	cam.fov = 78.0
	add_child(cam)


func _build_materials() -> void:
	road_mat = StandardMaterial3D.new()
	road_mat.albedo_texture = load("res://assets/textures/road.jpg")
	road_mat.uv1_triplanar = true
	road_mat.uv1_scale = Vector3(0.25, 0.25, 0.25)
	road_mat.roughness = 0.95

	ground_mat = StandardMaterial3D.new()
	ground_mat.albedo_texture = load("res://assets/textures/ground.jpg")
	ground_mat.uv1_triplanar = true
	ground_mat.uv1_scale = Vector3(0.16, 0.16, 0.16)
	ground_mat.roughness = 1.0

	metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_texture = load("res://assets/textures/metal.jpg")
	metal_mat.uv1_triplanar = true
	metal_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	metal_mat.metallic = 0.35
	metal_mat.roughness = 0.55

	coin_mat = StandardMaterial3D.new()
	coin_mat.albedo_color = Color(1.0, 0.8, 0.1)
	coin_mat.metallic = 0.85
	coin_mat.roughness = 0.25
	coin_mat.emission_enabled = true
	coin_mat.emission = Color(0.5, 0.35, 0.05)
	coin_mat.emission_energy_multiplier = 0.5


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

		var white := StandardMaterial3D.new()
		white.albedo_color = Color(0.95, 0.95, 0.88)
		for lx in [-1.1, 1.1]:
			var stripe := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.14, 0.02, SEGMENT_LEN - 2.4)
			sm.material = white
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


func _build_player() -> void:
	player = Area3D.new()
	add_child(player)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 1.7, 0.9)
	cs.shape = shape
	cs.position = Vector3(0, 0.85, 0)
	player.add_child(cs)

	var mesh := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.42
	cap.height = 1.5
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(1.0, 0.45, 0.1)
	pm.roughness = 0.4
	cap.material = pm
	mesh.mesh = cap
	mesh.position = Vector3(0, 0.85, 0)
	player.add_child(mesh)

	player.area_entered.connect(_on_player_hit)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	score_label = Label.new()
	score_label.position = Vector2(24, 18)
	score_label.text = "Счёт: 0"
	score_label.add_theme_font_size_override("font_size", 36)
	score_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	score_label.add_theme_constant_override("outline_size", 10)
	ui.add_child(score_label)

	coins_label = Label.new()
	coins_label.position = Vector2(24, 64)
	coins_label.text = "Монеты: 0"
	coins_label.add_theme_font_size_override("font_size", 28)
	coins_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	coins_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	coins_label.add_theme_constant_override("outline_size", 8)
	ui.add_child(coins_label)

	hint_label = Label.new()
	hint_label.text = "Касайтесь левой или правой половины экрана,\nчтобы менять полосу"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 22)
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hint_label.add_theme_constant_override("outline_size", 8)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	ui.add_child(hint_label)
	hint_label.offset_top -= 130
	hint_label.offset_bottom -= 130

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(cc)

	over_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.12, 0.82)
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
	if not running:
		return

	score += speed * delta
	speed = minf(speed + delta * 0.4, 32.0)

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
			_spawn_obstacle(lanes[i])
		for i in range(blocked, 3):
			if rng.randf() < 0.35:
				_spawn_coin(lanes[i], SPAWN_Z - rng.randf() * 3.0)
	else:
		var l := rng.randi_range(0, 2)
		for j in 4:
			_spawn_coin(l, SPAWN_Z - j * 2.2)


func _spawn_obstacle(l: int) -> void:
	var ob := Area3D.new()
	ob.add_to_group("obstacle")
	ob.position = Vector3(LANE_X[l], 0, SPAWN_Z)
	movers.add_child(ob)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.5, 1.9, 1.5)
	cs.shape = shape
	cs.position = Vector3(0, 0.95, 0)
	ob.add_child(cs)

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.7, 1.9, 1.7)
	bm.material = metal_mat
	mesh.mesh = bm
	mesh.position = Vector3(0, 0.95, 0)
	ob.add_child(mesh)


func _spawn_coin(l: int, z: float) -> void:
	var coin := Area3D.new()
	coin.add_to_group("coin")
	coin.position = Vector3(LANE_X[l], 1.1, z)
	movers.add_child(coin)
	coins_nodes.append(coin)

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


func _on_player_hit(area: Area3D) -> void:
	if not running:
		return
	if area.is_in_group("coin"):
		coins += 1
		area.queue_free()
	elif area.is_in_group("obstacle"):
		_game_over()


func _game_over() -> void:
	running = false
	over_score.text = "Счёт: %d   Монеты: %d" % [int(score), coins]
	over_panel.visible = true
	hint_label.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		if not running:
			get_tree().reload_current_scene()
			return
		var vp := get_viewport().get_visible_rect().size
		if event.position.x < vp.x * 0.5:
			lane = maxi(lane - 1, 0)
		else:
			lane = mini(lane + 1, 2)
	elif event is InputEventKey and event.pressed and not event.echo:
		if not running:
			get_tree().reload_current_scene()
			return
		if event.keycode == KEY_LEFT or event.keycode == KEY_A:
			lane = maxi(lane - 1, 0)
		elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
			lane = mini(lane + 1, 2)
