extends Node3D

const WORLD_HALF := 150.0
const PLAYER_SPEED := 6.0
const JUMP_V := 9.0
const GRAVITY := 24.0
const CRYSTAL_TOTAL := 12

var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := 0.35
var cam_dist := 6.5

var player_root: Node3D
var player_parts := {}
var player_pos := Vector3.ZERO
var vel_y := 0.0
var grounded := true
var walk_t := 0.0
var moving := false

var npcs := []
var birds := []
var crystals := []
var crystals_taken := 0
var time_acc := 0.0

var joy := Vector2.ZERO
var move_touch := -1
var look_touch := -1
var look_last := Vector2.ZERO
var started := false

var joy_base: Control
var joy_knob: Control
var jump_btn: Control
var hint_label: Label
var crystal_label: Label
var win_label: Label
var hint_pos := Vector2.ZERO

var snd_music: AudioStreamPlayer
var snd_pickup: AudioStreamPlayer
var snd_jump: AudioStreamPlayer
var snd_hello: AudioStreamPlayer

var rng := RandomNumberGenerator.new()


func terrain_height(x: float, z: float) -> float:
	return (
		2.2 * sin(x * 0.045) * cos(z * 0.04)
		+ 1.1 * sin(x * 0.1 + 1.3) * sin(z * 0.085 + 0.6)
		+ 0.5 * sin(x * 0.21 + 4.0) * cos(z * 0.19 + 2.1)
	)


func _ready() -> void:
	rng.randomize()
	_build_environment()
	_build_terrain()
	_build_scenery()
	_build_player()
	_build_npcs()
	_build_crystals()
	_build_ui()
	_build_audio()


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.55, 0.95)
	sky_mat.sky_horizon_color = Color(0.75, 0.85, 0.95)
	sky_mat.ground_bottom_color = Color(0.35, 0.4, 0.35)
	sky_mat.ground_horizon_color = Color(0.7, 0.78, 0.8)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.8, 0.9)
	env.fog_density = 0.0035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	cam = Camera3D.new()
	cam.fov = 75.0
	cam.far = 500.0
	add_child(cam)


func _build_terrain() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(WORLD_HALF * 2.2, WORLD_HALF * 2.2)
	plane.subdivide_width = 90
	plane.subdivide_depth = 90
	var arrays := plane.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		v.y = terrain_height(v.x, v.z)
		verts[i] = v
	arrays[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/ground.jpg")
	mat.albedo_color = Color(0.5, 0.62, 0.42)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.12, 0.12, 0.12)
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)

	var body := MeshInstance3D.new()
	body.mesh = mesh
	add_child(body)

	var cshape := CollisionShape3D.new()
	cshape.shape = mesh.create_trimesh_shape()
	var static_body := StaticBody3D.new()
	static_body.add_child(cshape)
	add_child(static_body)


func _build_scenery() -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.42, 0.28, 0.15)
	trunk_mat.roughness = 1.0
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.2, 0.55, 0.2)
	leaf_mat.roughness = 1.0
	var leaf_mat2 := StandardMaterial3D.new()
	leaf_mat2.albedo_color = Color(0.28, 0.62, 0.22)
	leaf_mat2.roughness = 1.0
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_texture = load("res://assets/textures/metal.jpg")
	rock_mat.albedo_color = Color(0.6, 0.6, 0.62)
	rock_mat.uv1_triplanar = true
	rock_mat.uv1_scale = Vector3(0.6, 0.6, 0.6)
	rock_mat.roughness = 0.95

	for i in 55:
		var x := rng.randf_range(-WORLD_HALF, WORLD_HALF)
		var z := rng.randf_range(-WORLD_HALF, WORLD_HALF)
		if Vector2(x, z).length() < 10.0:
			continue
		var tree := Node3D.new()
		tree.position = Vector3(x, terrain_height(x, z), z)
		add_child(tree)
		var trunk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.18
		tm.bottom_radius = 0.3
		tm.height = 2.4
		tm.material = trunk_mat
		trunk.mesh = tm
		trunk.position = Vector3(0, 1.2, 0)
		tree.add_child(trunk)
		for k in 3:
			var leaf := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = rng.randf_range(1.0, 1.7)
			lm.height = lm.radius * 2.0
			lm.material = leaf_mat if k % 2 == 0 else leaf_mat2
			leaf.mesh = lm
			leaf.position = Vector3(
				rng.randf_range(-0.7, 0.7),
				2.6 + k * 0.9 + rng.randf_range(-0.2, 0.2),
				rng.randf_range(-0.7, 0.7)
			)
			tree.add_child(leaf)

	for i in 28:
		var x := rng.randf_range(-WORLD_HALF, WORLD_HALF)
		var z := rng.randf_range(-WORLD_HALF, WORLD_HALF)
		if Vector2(x, z).length() < 8.0:
			continue
		var rock := MeshInstance3D.new()
		var rm := BoxMesh.new()
		var s := rng.randf_range(0.5, 1.8)
		rm.size = Vector3(s, s * rng.randf_range(0.6, 1.0), s * rng.randf_range(0.7, 1.2))
		rm.material = rock_mat
		rock.mesh = rm
		rock.position = Vector3(x, terrain_height(x, z) + s * 0.25, z)
		rock.rotation_degrees = Vector3(0, rng.randf_range(0, 360), rng.randf_range(-8, 8))
		add_child(rock)

	var flower_tex: Texture2D = load("res://assets/textures/flowers.png")
	for i in 70:
		var x := rng.randf_range(-WORLD_HALF, WORLD_HALF)
		var z := rng.randf_range(-WORLD_HALF, WORLD_HALF)
		var f := Sprite3D.new()
		f.texture = flower_tex
		f.pixel_size = 0.008
		f.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		f.flip_h = rng.randf() < 0.5
		f.position = Vector3(x, terrain_height(x, z) + 0.55, z)
		add_child(f)

	var bird_tex: Texture2D = load("res://assets/textures/bird.png")
	for i in 6:
		var b := Sprite3D.new()
		b.texture = bird_tex
		b.pixel_size = 0.035
		b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(b)
		birds.append({
			"node": b,
			"center": Vector3(rng.randf_range(-60, 60), rng.randf_range(12, 20), rng.randf_range(-60, 60)),
			"r": rng.randf_range(12.0, 30.0),
			"ang": rng.randf_range(0, TAU),
			"speed": rng.randf_range(0.3, 0.7),
			"ph": rng.randf_range(0, TAU)
		})


func _make_human(shirt: Color) -> Dictionary:
	var root := Node3D.new()
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.95, 0.78, 0.62)
	var shirt_m := StandardMaterial3D.new()
	shirt_m.albedo_color = shirt
	var pants_m := StandardMaterial3D.new()
	pants_m.albedo_color = Color(0.25, 0.28, 0.38)

	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.22
	tm.height = 0.85
	tm.material = shirt_m
	torso.mesh = tm
	torso.position = Vector3(0, 1.05, 0)
	root.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.2
	hm.height = 0.4
	hm.material = skin
	head.mesh = hm
	head.position = Vector3(0, 1.68, 0)
	root.add_child(head)

	var legs := []
	for sx in [-0.13, 0.13]:
		var hip := Node3D.new()
		hip.position = Vector3(sx, 0.72, 0)
		root.add_child(hip)
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.16, 0.72, 0.16)
		lm.material = pants_m
		leg.mesh = lm
		leg.position = Vector3(0, -0.36, 0)
		hip.add_child(leg)
		legs.append(hip)

	var arms := []
	for sx in [-0.3, 0.3]:
		var sh := Node3D.new()
		sh.position = Vector3(sx, 1.38, 0)
		root.add_child(sh)
		var arm := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.12, 0.62, 0.12)
		am.material = shirt_m
		arm.mesh = am
		arm.position = Vector3(0, -0.31, 0)
		sh.add_child(arm)
		arms.append(sh)

	return {"root": root, "legs": legs, "arms": arms}


func _build_player() -> void:
	var p := _make_human(Color(0.2, 0.55, 0.95))
	player_root = p["root"]
	player_parts = p
	add_child(player_root)
	player_pos = Vector3(0, terrain_height(0, 0), 0)
	player_root.position = player_pos


func _build_npcs() -> void:
	var names_colors := [
		Color(0.85, 0.3, 0.3), Color(0.9, 0.7, 0.2), Color(0.3, 0.75, 0.5),
		Color(0.7, 0.4, 0.85), Color(0.95, 0.5, 0.75), Color(0.4, 0.7, 0.9)
	]
	var greetings := ["Привет!", "Салам!", "Как дела?", "Хорошего дня!", "Привет, друг!", "Рад видеть!"]
	for i in 6:
		var hx := rng.randf_range(-60, 60)
		var hz := rng.randf_range(-60, 60)
		var h := _make_human(names_colors[i])
		var root: Node3D = h["root"]
		root.position = Vector3(hx, terrain_height(hx, hz), hz)
		add_child(root)

		var tag := Label3D.new()
		tag.text = ["Айдос", "Дамир", "Алия", "Марат", "Айгерим", "Ерасыл"][i]
		tag.font_size = 40
		tag.pixel_size = 0.004
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = Color(1, 1, 1)
		tag.outline_size = 8
		tag.position = Vector3(0, 2.15, 0)
		root.add_child(tag)

		var bubble := Label3D.new()
		bubble.text = greetings[i]
		bubble.font_size = 46
		bubble.pixel_size = 0.005
		bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bubble.modulate = Color(1.0, 0.95, 0.4)
		bubble.outline_size = 10
		bubble.position = Vector3(0, 2.55, 0)
		bubble.visible = false
		root.add_child(bubble)

		npcs.append({
			"parts": h,
			"home": Vector2(hx, hz),
			"target": Vector2(hx, hz),
			"speed": rng.randf_range(1.1, 1.8),
			"wait": rng.randf_range(1.0, 4.0),
			"walk_t": 0.0,
			"bubble": bubble,
			"bubble_timer": 0.0,
			"greetings": greetings
		})


func _build_crystals() -> void:
	var gem_mat := StandardMaterial3D.new()
	gem_mat.albedo_color = Color(0.2, 0.9, 1.0)
	gem_mat.emission_enabled = true
	gem_mat.emission = Color(0.1, 0.6, 0.9)
	gem_mat.emission_energy_multiplier = 1.6
	gem_mat.metallic = 0.4
	gem_mat.roughness = 0.2
	for i in CRYSTAL_TOTAL:
		var x := rng.randf_range(-120, 120)
		var z := rng.randf_range(-120, 120)
		var g := Node3D.new()
		g.position = Vector3(x, terrain_height(x, z) + 1.0, z)
		add_child(g)
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.4
		cm.height = 0.9
		cm.radial_segments = 6
		cm.material = gem_mat
		m.mesh = cm
		m.position = Vector3(0, 0, 0)
		g.add_child(m)
		crystals.append({"node": g, "base_y": g.position.y, "ph": rng.randf_range(0, TAU), "taken": false})


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	crystal_label = Label.new()
	crystal_label.position = Vector2(24, 18)
	crystal_label.text = "Кристаллы: 0/%d" % CRYSTAL_TOTAL
	crystal_label.add_theme_font_size_override("font_size", 32)
	crystal_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	crystal_label.add_theme_constant_override("outline_size", 10)
	ui.add_child(crystal_label)

	hint_label = Label.new()
	hint_label.text = "Слева — джойстик (ходьба)   Справа — камера   Кнопка — прыжок\nСобери все кристаллы! Найди людей — они поздороваются"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 20)
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint_label.add_theme_constant_override("outline_size", 8)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ui.add_child(hint_label)
	hint_label.offset_top = 14

	win_label = Label.new()
	win_label.text = "🎉 Все кристаллы собраны!"
	win_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_label.add_theme_font_size_override("font_size", 40)
	win_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	win_label.add_theme_constant_override("outline_size", 12)
	win_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ui.add_child(win_label)
	win_label.visible = false

	joy_base = Panel.new()
	var sb1 := StyleBoxFlat.new()
	sb1.bg_color = Color(1, 1, 1, 0.18)
	sb1.set_corner_radius_all(200)
	joy_base.add_theme_stylebox_override("panel", sb1)
	joy_base.size = Vector2(120, 120)
	joy_base.visible = false
	ui.add_child(joy_base)

	joy_knob = Panel.new()
	var sb2 := StyleBoxFlat.new()
	sb2.bg_color = Color(1, 1, 1, 0.45)
	sb2.set_corner_radius_all(200)
	joy_knob.add_theme_stylebox_override("panel", sb2)
	joy_knob.size = Vector2(54, 54)
	joy_knob.visible = false
	ui.add_child(joy_knob)

	jump_btn = Panel.new()
	var sb3 := StyleBoxFlat.new()
	sb3.bg_color = Color(1, 1, 1, 0.22)
	sb3.set_corner_radius_all(200)
	jump_btn.add_theme_stylebox_override("panel", sb3)
	jump_btn.size = Vector2(110, 110)
	ui.add_child(jump_btn)

	var jl := Label.new()
	jl.text = "⤒"
	jl.add_theme_font_size_override("font_size", 54)
	jl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	jl.add_theme_constant_override("outline_size", 8)
	jl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	jl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	jump_btn.add_child(jl)

	_update_jump_btn_pos()


func _update_jump_btn_pos() -> void:
	var vp := get_viewport().get_visible_rect().size
	jump_btn.position = Vector2(vp.x - 140, vp.y - 150)


func _build_audio() -> void:
	snd_music = AudioStreamPlayer.new()
	var mus: AudioStreamWAV = load("res://assets/sounds/music.wav")
	mus.loop_mode = AudioStreamWAV.LOOP_FORWARD
	mus.loop_begin = 0
	mus.loop_end = mus.data.size() / 2
	snd_music.stream = mus
	snd_music.volume_db = -9.0
	add_child(snd_music)
	snd_music.play()

	snd_pickup = _make_snd("res://assets/sounds/pickup.wav", -5.0)
	snd_jump = _make_snd("res://assets/sounds/jump.wav", -9.0)
	snd_hello = _make_snd("res://assets/sounds/hello.wav", -6.0)


func _make_snd(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


func _process(delta: float) -> void:
	time_acc += delta

	for b in birds:
		b["ang"] += b["speed"] * delta
		var c: Vector3 = b["center"]
		var r: float = b["r"]
		var n: Sprite3D = b["node"]
		n.position = Vector3(
			c.x + cos(b["ang"]) * r,
			c.y + sin(time_acc * 2.0 + b["ph"]) * 0.8,
			c.z + sin(b["ang"]) * r
		)

	for c in crystals:
		if c["taken"]:
			continue
		var n: Node3D = c["node"]
		n.rotate_y(delta * 2.0)
		n.position.y = c["base_y"] + sin(time_acc * 2.0 + c["ph"]) * 0.15
		if n.position.distance_to(player_pos + Vector3(0, 1, 0)) < 1.4:
			c["taken"] = true
			n.visible = false
			crystals_taken += 1
			crystal_label.text = "Кристаллы: %d/%d" % [crystals_taken, CRYSTAL_TOTAL]
			snd_pickup.play()
			if crystals_taken >= CRYSTAL_TOTAL:
				win_label.visible = true

	_update_player(delta)
	_update_npcs(delta)
	_update_camera()

	if not started and (joy.length() > 0.1):
		started = true
		hint_label.visible = false


func _update_player(delta: float) -> void:
	var dir := Vector3.ZERO
	if joy.length() > 0.05:
		var fwd := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
		var right := fwd.cross(Vector3.UP)
		dir = (fwd * -joy.y + right * joy.x).normalized() * minf(joy.length(), 1.0)

	moving = dir.length() > 0.05
	if moving:
		var step: float = PLAYER_SPEED * delta
		var np: Vector3 = player_pos + dir * step
		np.x = clampf(np.x, -WORLD_HALF, WORLD_HALF)
		np.z = clampf(np.z, -WORLD_HALF, WORLD_HALF)
		player_pos = np
		player_root.rotation.y = lerp_angle(
			player_root.rotation.y,
			atan2(-dir.x, -dir.z),
			minf(10.0 * delta, 1.0)
		)
		walk_t += delta * PLAYER_SPEED * 1.6
	else:
		walk_t = 0.0

	var gh := terrain_height(player_pos.x, player_pos.z)
	if grounded:
		player_pos.y = gh
	else:
		vel_y -= GRAVITY * delta
		player_pos.y += vel_y * delta
		if player_pos.y <= gh:
			player_pos.y = gh
			vel_y = 0.0
			grounded = true

	player_root.position = player_pos

	var sw := sin(walk_t) if moving else 0.0
	var legs: Array = player_parts["legs"]
	legs[0].rotation.x = sw * 0.55
	legs[1].rotation.x = -sw * 0.55
	var arms: Array = player_parts["arms"]
	arms[0].rotation.x = -sw * 0.4
	arms[1].rotation.x = sw * 0.4


func _update_npcs(delta: float) -> void:
	for npc in npcs:
		var root: Node3D = npc["parts"]["root"]
		var home: Vector2 = npc["home"]
		var target: Vector2 = npc["target"]
		var pos := Vector2(root.position.x, root.position.z)

		if npc["wait"] > 0.0:
			npc["wait"] -= delta
		else:
			var d := target - pos
			if d.length() < 0.5:
				npc["wait"] = rng.randf_range(2.0, 6.0)
				npc["target"] = home + Vector2(rng.randf_range(-25, 25), rng.randf_range(-25, 25))
			else:
				var dirv := d.normalized()
				var stepv: Vector2 = dirv * npc["speed"] * delta
				var nx := clampf(pos.x + stepv.x, -WORLD_HALF, WORLD_HALF)
				var nz := clampf(pos.y + stepv.y, -WORLD_HALF, WORLD_HALF)
				root.position.x = nx
				root.position.z = nz
				root.position.y = terrain_height(nx, nz)
				root.rotation.y = lerp_angle(
					root.rotation.y,
					atan2(-dirv.x, -dirv.y),
					minf(8.0 * delta, 1.0)
				)
				npc["walk_t"] += delta * npc["speed"] * 2.2
				var sw := sin(npc["walk_t"])
				var legs: Array = npc["parts"]["legs"]
				legs[0].rotation.x = sw * 0.5
				legs[1].rotation.x = -sw * 0.5
				var arms: Array = npc["parts"]["arms"]
				arms[0].rotation.x = -sw * 0.35
				arms[1].rotation.x = sw * 0.35

		if npc["bubble_timer"] > 0.0:
			npc["bubble_timer"] -= delta
			if npc["bubble_timer"] <= 0.0:
				npc["bubble"].visible = false

		var pd: float = Vector2(player_pos.x - root.position.x, player_pos.z - root.position.z).length()
		if pd < 3.5 and npc["bubble_timer"] <= 0.0:
			var gs: Array = npc["greetings"]
			npc["bubble"].text = gs[rng.randi_range(0, gs.size() - 1)]
			npc["bubble"].visible = true
			npc["bubble_timer"] = 2.5
			snd_hello.play()


func _update_camera() -> void:
	var cp := cos(cam_pitch)
	var offset := Vector3(sin(cam_yaw) * cp, sin(cam_pitch), cos(cam_yaw) * cp) * cam_dist
	var target := player_pos + Vector3(0, 1.6, 0)
	cam.position = target + offset
	cam.look_at(target)


func _jump() -> void:
	if grounded:
		vel_y = JUMP_V
		grounded = false
		snd_jump.play()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var vp := get_viewport().get_visible_rect().size
		if event.pressed:
			if _in_rect(event.position, Vector2(vp.x - 140, vp.y - 150), Vector2(110, 110)):
				_jump()
				return
			if event.position.x < vp.x * 0.45 and move_touch == -1:
				move_touch = event.index
				joy = Vector2.ZERO
				_show_joy(event.position)
			elif look_touch == -1:
				look_touch = event.index
				look_last = event.position
		else:
			if event.index == move_touch:
				move_touch = -1
				joy = Vector2.ZERO
				joy_base.visible = false
				joy_knob.visible = false
			elif event.index == look_touch:
				look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == move_touch:
			_move_joy(event.position)
		elif event.index == look_touch:
			var rel: Vector2 = event.position - look_last
			look_last = event.position
			cam_yaw -= rel.x * 0.006
			cam_pitch = clampf(cam_pitch + rel.y * 0.004, 0.08, 1.15)
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		var v := Vector2.ZERO
		if k == KEY_W or k == KEY_UP:
			v.y = -1
		elif k == KEY_S or k == KEY_DOWN:
			v.y = 1
		elif k == KEY_A or k == KEY_LEFT:
			v.x = -1
		elif k == KEY_D or k == KEY_RIGHT:
			v.x = 1
		elif k == KEY_SPACE:
			_jump()
		if v != Vector2.ZERO:
			joy = v
		elif (k == KEY_W or k == KEY_A or k == KEY_S or k == KEY_D or k == KEY_UP or k == KEY_DOWN or k == KEY_LEFT or k == KEY_RIGHT):
			joy = Vector2.ZERO


func _in_rect(p: Vector2, pos: Vector2, size: Vector2) -> bool:
	return p.x >= pos.x and p.x <= pos.x + size.x and p.y >= pos.y and p.y <= pos.y + size.y


func _show_joy(pos: Vector2) -> void:
	joy_base.visible = true
	joy_knob.visible = true
	joy_base.position = pos - Vector2(60, 60)
	joy_knob.position = pos - Vector2(27, 27)


func _move_joy(pos: Vector2) -> void:
	var base_center: Vector2 = joy_base.position + Vector2(60, 60)
	var d: Vector2 = pos - base_center
	if d.length() > 55.0:
		joy_base.position = pos - d.normalized() * 55.0 - Vector2(60, 60)
		base_center = joy_base.position + Vector2(60, 60)
		d = pos - base_center
	joy = d / 55.0
	if joy.length() > 1.0:
		joy = joy.normalized()
	joy_knob.position = base_center + joy * 38.0 - Vector2(27, 27)
