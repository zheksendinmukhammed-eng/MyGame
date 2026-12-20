extends Node3D

const WORLD_HALF := 150.0
const GRID := 121
const WORLD_SIZE := 330.0
const CELL := WORLD_SIZE / float(GRID - 1)
const ORIGIN := -WORLD_SIZE / 2.0

const PLAYER_SPEED := 6.0
const JUMP_V := 9.0
const GRAVITY := 24.0
const CRYSTAL_TOTAL := 12
const REACH := 9.0
const EDIT_RADIUS := 5.0

var heights := PackedFloat32Array()
var terrain_mesh_inst: MeshInstance3D
var terrain_col: CollisionShape3D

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

var npcs := []
var birds := []
var crystals := []
var crystals_taken := 0
var time_acc := 0.0

var joy := Vector2.ZERO
var move_touch := -1
var look_touch := -1
var look_last := Vector2.ZERO

var joy_base: Control
var joy_knob: Control
var jump_btn: Control
var action_buttons := {}
var marker: MeshInstance3D
var crosshair: Label
var hint_label: Label
var crystal_label: Label
var win_label: Label

var snd_music: AudioStreamPlayer
var snd_pickup: AudioStreamPlayer
var snd_jump: AudioStreamPlayer
var snd_hello: AudioStreamPlayer
var snd_dig: AudioStreamPlayer
var snd_place: AudioStreamPlayer

var rng := RandomNumberGenerator.new()


func _base_height(x: float, z: float) -> float:
	return (
		2.2 * sin(x * 0.045) * cos(z * 0.04)
		+ 1.1 * sin(x * 0.1 + 1.3) * sin(z * 0.085 + 0.6)
		+ 0.5 * sin(x * 0.21 + 4.0) * cos(z * 0.19 + 2.1)
	)


func terrain_height(x: float, z: float) -> float:
	var fx := clampf((x - ORIGIN) / CELL, 0.0, GRID - 1.0)
	var fz := clampf((z - ORIGIN) / CELL, 0.0, GRID - 1.0)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var ix2 := mini(ix + 1, GRID - 1)
	var iz2 := mini(iz + 1, GRID - 1)
	var h00 := heights[iz * GRID + ix]
	var h10 := heights[iz * GRID + ix2]
	var h01 := heights[iz2 * GRID + ix]
	var h11 := heights[iz2 * GRID + ix2]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _ready() -> void:
	rng.randomize()
	heights.resize(GRID * GRID)
	for iz in GRID:
		for ix in GRID:
			heights[iz * GRID + ix] = _base_height(ORIGIN + ix * CELL, ORIGIN + iz * CELL)
	_build_environment()
	_rebuild_terrain()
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


func _rebuild_terrain() -> void:
	var verts := PackedVector3Array()
	verts.resize(GRID * GRID)
	for iz in GRID:
		for ix in GRID:
			verts[iz * GRID + ix] = Vector3(
				ORIGIN + ix * CELL,
				heights[iz * GRID + ix],
				ORIGIN + iz * CELL
			)
	var indices := PackedInt32Array()
	for iz in GRID - 1:
		for ix in GRID - 1:
			var a := iz * GRID + ix
			var b := a + 1
			var c := a + GRID
			var d := c + 1
			indices.append(a)
			indices.append(c)
			indices.append(b)
			indices.append(b)
			indices.append(c)
			indices.append(d)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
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

	if terrain_mesh_inst == null:
		terrain_mesh_inst = MeshInstance3D.new()
		add_child(terrain_mesh_inst)
	terrain_mesh_inst.mesh = mesh

	if terrain_col == null:
		terrain_col = CollisionShape3D.new()
		var sb := StaticBody3D.new()
		sb.add_child(terrain_col)
		add_child(sb)
	terrain_col.shape = mesh.create_trimesh_shape()


func _edit_terrain(p: Vector3, dig: bool) -> void:
	var strength := -1.8 if dig else 1.4
	var cx := int((p.x - ORIGIN) / CELL)
	var cz := int((p.z - ORIGIN) / CELL)
	var rad := int(EDIT_RADIUS / CELL) + 1
	for iz in range(maxi(cz - rad, 0), mini(cz + rad + 1, GRID)):
		for ix in range(maxi(cx - rad, 0), mini(cx + rad + 1, GRID)):
			var wx := ORIGIN + ix * CELL
			var wz := ORIGIN + iz * CELL
			var d := Vector2(wx - p.x, wz - p.z).length()
			if d < EDIT_RADIUS:
				var fall := 1.0 - d / EDIT_RADIUS
				var i := iz * GRID + ix
				heights[i] = clampf(heights[i] + strength * fall * fall, -8.0, 14.0)
	_rebuild_terrain()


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

	var mm := SphereMesh.new()
	mm.radius = 0.18
	mm.height = 0.36
	var mm_mat := StandardMaterial3D.new()
	mm_mat.albedo_color = Color(1.0, 0.9, 0.2)
	mm_mat.emission_enabled = true
	mm_mat.emission = Color(1.0, 0.85, 0.2)
	mm_mat.emission_energy_multiplier = 1.5
	mm.material = mm_mat
	marker = MeshInstance3D.new()
	marker.mesh = mm
	marker.visible = false
	add_child(marker)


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
	var name_tags := ["Айдос", "Дамир", "Алия", "Марат", "Айгерим", "Ерасыл"]
	var greetings := ["Привет!", "Салам!", "Как дела?", "Хорошего дня!", "Привет, друг!", "Рад видеть!"]
	for i in 6:
		var hx := rng.randf_range(-60, 60)
		var hz := rng.randf_range(-60, 60)
		var h := _make_human(names_colors[i])
		var root: Node3D = h["root"]
		root.position = Vector3(hx, terrain_height(hx, hz), hz)
		add_child(root)

		var tag := Label3D.new()
		tag.text = name_tags[i]
		tag.font_size = 40
		tag.pixel_size = 0.004
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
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
		g.add_child(m)
		crystals.append({"node": g, "base_y": g.position.y, "ph": rng.randf_range(0, TAU), "taken": false})


func _make_action_btn(text: String, bg: Color, key: String) -> void:
	var b := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(14)
	b.add_theme_stylebox_override("panel", sb)
	b.size = Vector2(96, 62)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 17)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(l)
	action_buttons[key] = b


func _layout_action_buttons() -> void:
	var vp := get_viewport().get_visible_rect().size
	var keys := ["dig", "hill", "rock", "log"]
	var total_w := keys.size() * 96 + (keys.size() - 1) * 10
	var x0 := vp.x / 2.0 - total_w / 2.0
	for i in keys.size():
		action_buttons[keys[i]].position = Vector2(x0 + i * 106, vp.y - 78)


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

	crosshair = Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", 34)
	crosshair.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	crosshair.add_theme_constant_override("outline_size", 6)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ui.add_child(crosshair)
	crosshair.offset_top -= 20
	crosshair.offset_bottom -= 20
	crosshair.offset_left -= 11
	crosshair.offset_right -= 11

	hint_label = Label.new()
	hint_label.text = "Слева — джойстик, справа — камера, справа внизу — прыжок\nКопай и насыпай землю, ставь камни и брёвна через прицел!"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 18)
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint_label.add_theme_constant_override("outline_size", 8)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ui.add_child(hint_label)
	hint_label.offset_top = 12

	win_label = Label.new()
	win_label.text = "Все кристаллы собраны!"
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
	jl.text = "ПРЫЖОК"
	jl.add_theme_font_size_override("font_size", 16)
	jl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	jl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	jump_btn.add_child(jl)

	_make_action_btn("КОПАТЬ", Color(0.75, 0.45, 0.2, 0.85), "dig")
	_make_action_btn("ХОЛМ", Color(0.3, 0.65, 0.3, 0.85), "hill")
	_make_action_btn("КАМЕНЬ", Color(0.45, 0.48, 0.55, 0.85), "rock")
	_make_action_btn("БРЕВНО", Color(0.55, 0.38, 0.2, 0.85), "log")
	for k in action_buttons:
		ui.add_child(action_buttons[k])
	_layout_action_buttons()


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
	snd_dig = _make_snd("res://assets/sounds/dig.wav", -4.0)
	snd_place = _make_snd("res://assets/sounds/place.wav", -5.0)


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
	_update_marker()


func _aim_hit() -> Dictionary:
	var from := cam.global_position
	var dir := -cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * REACH)
	return get_world_3d().direct_space_state.intersect_ray(q)


func _update_marker() -> void:
	var hit := _aim_hit()
	if hit.is_empty():
		marker.visible = false
	else:
		marker.visible = true
		marker.global_position = hit["position"]


func _burst(pos: Vector3, col: Color, count: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = count
	p.lifetime = 0.7
	p.explosiveness = 1.0
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.gravity = Vector3(0, -14, 0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.scale_amount_min = 0.07
	p.scale_amount_max = 0.16
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	m.material = mat
	p.mesh = m
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)


func _do_action(mode: String) -> void:
	var hit := _aim_hit()
	if hit.is_empty():
		return
	var pos: Vector3 = hit["position"]
	var collider: Object = hit.get("collider")

	if collider is StaticBody3D and collider.has_meta("placed"):
		if mode == "dig":
			_burst(pos, Color(0.55, 0.5, 0.45), 16)
			snd_dig.play()
			collider.queue_free()
			return

	if mode == "dig":
		_edit_terrain(pos, true)
		_burst(pos, Color(0.45, 0.33, 0.2), 18)
		snd_dig.play()
	elif mode == "hill":
		_edit_terrain(pos, false)
		_burst(pos, Color(0.45, 0.33, 0.2), 18)
		snd_place.play()
	elif mode == "rock":
		_place_object(pos, "rock")
	elif mode == "log":
		_place_object(pos, "log")


func _place_object(pos: Vector3, kind: String) -> void:
	var body := StaticBody3D.new()
	body.set_meta("placed", true)
	var hx := pos.x
	var hz := pos.z
	body.position = Vector3(hx, terrain_height(hx, hz), hz)
	add_child(body)

	var cs := CollisionShape3D.new()
	var mesh := MeshInstance3D.new()
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_texture = load("res://assets/textures/metal.jpg")
	rock_mat.albedo_color = Color(0.6, 0.6, 0.62)
	rock_mat.uv1_triplanar = true
	rock_mat.uv1_scale = Vector3(0.6, 0.6, 0.6)

	if kind == "rock":
		var sm := SphereMesh.new()
		sm.radius = 0.75
		sm.height = 1.3
		sm.material = rock_mat
		mesh.mesh = sm
		mesh.position = Vector3(0, 0.5, 0)
		var shape := SphereShape3D.new()
		shape.radius = 0.8
		cs.shape = shape
		cs.position = Vector3(0, 0.5, 0)
	else:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.28
		cm.bottom_radius = 0.34
		cm.height = 1.9
		var log_mat := StandardMaterial3D.new()
		log_mat.albedo_color = Color(0.45, 0.3, 0.16)
		log_mat.roughness = 1.0
		cm.material = log_mat
		mesh.mesh = cm
		mesh.position = Vector3(0, 0.95, 0)
		var shape2 := CylinderShape3D.new()
		shape2.radius = 0.32
		shape2.height = 1.9
		cs.shape = shape2
		cs.position = Vector3(0, 0.95, 0)

	body.add_child(cs)
	body.add_child(mesh)
	snd_place.play()
	_burst(pos + Vector3(0, 0.5, 0), Color(0.7, 0.7, 0.7), 12)


func _update_player(delta: float) -> void:
	var dir := Vector3.ZERO
	if joy.length() > 0.05:
		var fwd := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
		var right := fwd.cross(Vector3.UP)
		dir = (fwd * -joy.y + right * joy.x).normalized() * minf(joy.length(), 1.0)

	var moving := dir.length() > 0.05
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
			for k in action_buttons:
				var b: Control = action_buttons[k]
				if _in_rect(event.position, b.position, b.size):
					_do_action(k)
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
		elif k == KEY_E:
			_do_action("rock")
		elif k == KEY_Q:
			_do_action("dig")
		if v != Vector2.ZERO:
			joy = v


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
