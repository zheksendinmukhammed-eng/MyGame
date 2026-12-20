extends Node3D

const CHUNK := 64.0
const CRES := 16
const CELL := CHUNK / CRES
const LOAD_RADIUS := 3
const KEEP_RADIUS := 5

const PLAYER_SPEED := 6.0
const JUMP_V := 9.0
const GRAVITY := 24.0
const WATER_Y := -0.9
const CRYSTAL_TOTAL := 12
const REACH := 9.0
const EDIT_RADIUS := 5.0
const VIEW_HIDE := 230.0

var human_scene: PackedScene
var edits := {}
var chunks := {}
var chunk_queue := []
var chunk_mats := {}

var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := 0.35
var cam_dist := 6.5

var player_root: Node3D
var player_anim: AnimationPlayer
var player_anim_name := ""
var player_pos := Vector3.ZERO
var vel_y := 0.0
var grounded := true

var npcs := []
var birds := []
var clouds := []
var crystals := []
var crystals_taken := 0
var portal: Node3D
var portal_active := false
var won := false
var time_acc := 0.0

var joy := Vector2.ZERO
var move_touch := -1
var look_touch := -1
var look_last := Vector2.ZERO
var look_start := Vector2.ZERO
var look_t0 := 0
var look_dist := 0.0
var selected := "dig"

var hotbar := {}
var marker: MeshInstance3D
var crosshair: Label
var hint_label: Label
var crystal_label: Label
var win_label: Label
var joy_base: Control
var joy_knob: Control
var jump_btn: Control

var snd_pickup: AudioStreamPlayer
var snd_jump: AudioStreamPlayer
var snd_hello: AudioStreamPlayer
var snd_dig: AudioStreamPlayer
var snd_place: AudioStreamPlayer

var stats: SurvivalStats
var clock: DayNightClock
var inv: Inventory
var content: LiteContent
var gathered := {}
var env_ref: Environment
var sky_mat_ref: ProceduralSkyMaterial
var sun_ref: DirectionalLight3D

var bar_bgs := {}
var bars := {}
var inv_label: Label
var toast_label: Label
var toast_t := 0.0
var tool_buttons := {}

var rng := RandomNumberGenerator.new()


func _noise_base(x: float, z: float) -> float:
	return (
		2.2 * sin(x * 0.045) * cos(z * 0.04)
		+ 1.1 * sin(x * 0.1 + 1.3) * sin(z * 0.085 + 0.6)
		+ 0.5 * sin(x * 0.21 + 4.0) * cos(z * 0.19 + 2.1)
	)


func corner_height(gx: int, gz: int) -> float:
	var h := _noise_base(gx * CELL, gz * CELL)
	h += edits.get(Vector2i(gx, gz), 0.0)
	return h


func terrain_height(x: float, z: float) -> float:
	var fx := x / CELL
	var fz := z / CELL
	var ix := int(floor(fx))
	var iz := int(floor(fz))
	var tx := fx - ix
	var tz := fz - iz
	var h00 := corner_height(ix, iz)
	var h10 := corner_height(ix + 1, iz)
	var h01 := corner_height(ix, iz + 1)
	var h11 := corner_height(ix + 1, iz + 1)
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _ready() -> void:
	rng.randomize()
	_build_environment()
	_build_terrain_materials()
	human_scene = load("res://assets/models/CesiumMan.glb")
	_build_survival()
	_build_player()
	_build_npcs()
	_build_crystals()
	_build_ui()
	_build_audio()
	_update_chunks(true)


func _build_survival() -> void:
	stats = SurvivalStats.new()
	stats.hunger_per_sec = 0.9
	stats.thirst_per_sec = 1.2
	add_child(stats)
	stats.died.connect(_on_died)

	clock = DayNightClock.new()
	clock.day_length_sec = 240.0
	add_child(clock)

	inv = Inventory.new(10, 50)
	content = LiteContent.load_file("res://survival/data/content.json")


func _on_died() -> void:
	_toast("Ты умер... Возрождение у начала мира")
	stats.health = 100.0
	stats.hunger = 80.0
	stats.thirst = 80.0
	stats.is_dead = false
	player_pos = Vector3(0, terrain_height(0, 0), 0)
	grounded = true
	vel_y = 0.0
	snd_dig.play()


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.5, 0.92)
	sky_mat.sky_horizon_color = Color(0.78, 0.87, 0.96)
	sky_mat.ground_bottom_color = Color(0.3, 0.38, 0.32)
	sky_mat.ground_horizon_color = Color(0.72, 0.8, 0.82)
	sky_mat_ref = sky_mat
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.82, 0.92)
	env.fog_density = 0.0022
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env_ref = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.87)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun_ref = sun
	add_child(sun)

	cam = Camera3D.new()
	cam.fov = 75.0
	cam.far = 600.0
	add_child(cam)

	var water := MeshInstance3D.new()
	var wm := PlaneMesh.new()
	wm.size = Vector2(4000, 4000)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.12, 0.38, 0.62, 0.78)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness = 0.08
	wmat.metallic = 0.2
	wmat.emission_enabled = true
	wmat.emission = Color(0.02, 0.1, 0.2)
	wmat.emission_energy_multiplier = 0.3
	wm.material = wmat
	water.mesh = wm
	water.position = Vector3(0, WATER_Y, 0)
	add_child(water)

	var cloud_tex: Texture2D = load("res://assets/textures/cloud.png")
	for i in 10:
		var c := Sprite3D.new()
		c.texture = cloud_tex
		c.pixel_size = 0.35
		c.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		c.modulate = Color(1, 1, 1, 0.85)
		c.no_depth_test = false
		add_child(c)
		clouds.append({
			"node": c,
			"pos": Vector3(rng.randf_range(-300, 300), rng.randf_range(45, 70), rng.randf_range(-300, 300)),
			"speed": rng.randf_range(1.0, 2.5)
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


func _build_terrain_materials() -> void:
	chunk_mats["ground"] = StandardMaterial3D.new()
	chunk_mats["ground"].albedo_texture = load("res://assets/textures/ground.jpg")
	chunk_mats["ground"].albedo_color = Color(0.5, 0.62, 0.42)
	chunk_mats["ground"].uv1_triplanar = true
	chunk_mats["ground"].uv1_scale = Vector3(0.14, 0.14, 0.14)
	chunk_mats["ground"].roughness = 1.0
	chunk_mats["rock"] = StandardMaterial3D.new()
	chunk_mats["rock"].albedo_texture = load("res://assets/textures/metal.jpg")
	chunk_mats["rock"].albedo_color = Color(0.6, 0.6, 0.62)
	chunk_mats["rock"].uv1_triplanar = true
	chunk_mats["rock"].uv1_scale = Vector3(0.6, 0.6, 0.6)
	chunk_mats["rock"].roughness = 0.95
	chunk_mats["trunk"] = StandardMaterial3D.new()
	chunk_mats["trunk"].albedo_color = Color(0.42, 0.28, 0.15)
	chunk_mats["leaf1"] = StandardMaterial3D.new()
	chunk_mats["leaf1"].albedo_color = Color(0.2, 0.55, 0.2)
	chunk_mats["leaf2"] = StandardMaterial3D.new()
	chunk_mats["leaf2"].albedo_color = Color(0.28, 0.62, 0.22)
	chunk_mats["log"] = StandardMaterial3D.new()
	chunk_mats["log"].albedo_color = Color(0.45, 0.3, 0.16)


func _build_chunk_mesh(cx: int, cz: int) -> Node3D:
	var body := StaticBody3D.new()
	body.position = Vector3(cx * CHUNK, 0, cz * CHUNK)

	var verts := PackedVector3Array()
	verts.resize((CRES + 1) * (CRES + 1))
	for iz in CRES + 1:
		for ix in CRES + 1:
			var gx := cx * CRES + ix
			var gz := cz * CRES + iz
			verts[iz * (CRES + 1) + ix] = Vector3(ix * CELL, corner_height(gx, gz), iz * CELL)

	var indices := PackedInt32Array()
	for iz in CRES:
		for ix in CRES:
			var a := iz * (CRES + 1) + ix
			var b := a + 1
			var c := a + CRES + 1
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
	mesh.surface_set_material(0, chunk_mats["ground"])

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	return body


func _decorate_chunk(chunk: Node3D, cx: int, cz: int) -> void:
	var crng := RandomNumberGenerator.new()
	crng.seed = hash(Vector2i(cx, cz))
	var flower_tex: Texture2D = load("res://assets/textures/flowers.png")
	var glist: Array = []

	for i in 4:
		var lx := crng.randf_range(4.0, CHUNK - 4.0)
		var lz := crng.randf_range(4.0, CHUNK - 4.0)
		var wx := cx * CHUNK + lx
		var wz := cz * CHUNK + lz
		var h := terrain_height(wx, wz)
		if h < WATER_Y + 0.5:
			continue
		var gkey := "%d_%d_%d" % [cx, cz, i]
		if gathered.has(gkey):
			continue
		var tree := Node3D.new()
		tree.position = Vector3(lx, h, lz)
		chunk.add_child(tree)
		var trunk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.18
		tm.bottom_radius = 0.3
		tm.height = 2.4
		tm.material = chunk_mats["trunk"]
		trunk.mesh = tm
		trunk.position = Vector3(0, 1.2, 0)
		tree.add_child(trunk)
		for k in 3:
			var leaf := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = crng.randf_range(1.0, 1.7)
			lm.height = lm.radius * 2.0
			lm.material = chunk_mats["leaf1"] if k % 2 == 0 else chunk_mats["leaf2"]
			leaf.mesh = lm
			leaf.position = Vector3(
				crng.randf_range(-0.7, 0.7),
				2.6 + k * 0.9 + crng.randf_range(-0.2, 0.2),
				crng.randf_range(-0.7, 0.7)
			)
			tree.add_child(leaf)
		glist.append({"key": gkey, "node": tree, "type": "tree", "pos": Vector2(wx, wz), "hits": 3, "max_hits": 3})

	for i in 2:
		var lx := crng.randf_range(3.0, CHUNK - 3.0)
		var lz := crng.randf_range(3.0, CHUNK - 3.0)
		var wx := cx * CHUNK + lx
		var wz := cz * CHUNK + lz
		var h := terrain_height(wx, wz)
		if h < WATER_Y:
			continue
		var rkey := "r%d_%d_%d" % [cx, cz, i]
		if gathered.has(rkey):
			continue
		var rock := MeshInstance3D.new()
		var rm := BoxMesh.new()
		var s := crng.randf_range(0.5, 1.6)
		rm.size = Vector3(s, s * crng.randf_range(0.6, 1.0), s * crng.randf_range(0.7, 1.2))
		rm.material = chunk_mats["rock"]
		rock.mesh = rm
		rock.position = Vector3(lx, h + s * 0.25, lz)
		rock.rotation_degrees = Vector3(0, crng.randf_range(0, 360), crng.randf_range(-8, 8))
		chunk.add_child(rock)
		glist.append({"key": rkey, "node": rock, "type": "rock", "pos": Vector2(wx, wz), "hits": 2, "max_hits": 2})

	for i in 3:
		var lx := crng.randf_range(3.0, CHUNK - 3.0)
		var lz := crng.randf_range(3.0, CHUNK - 3.0)
		var wx := cx * CHUNK + lx
		var wz := cz * CHUNK + lz
		var h := terrain_height(wx, wz)
		if h < WATER_Y + 0.3:
			continue
		var bkey := "b%d_%d_%d" % [cx, cz, i]
		if gathered.has(bkey):
			continue
		var bush := Node3D.new()
		bush.position = Vector3(lx, h, lz)
		chunk.add_child(bush)
		var bm := MeshInstance3D.new()
		var bsm := SphereMesh.new()
		bsm.radius = 0.55
		bsm.height = 1.1
		var bush_mat := StandardMaterial3D.new()
		bush_mat.albedo_color = Color(0.16, 0.42, 0.18)
		bsm.material = bush_mat
		bm.mesh = bsm
		bm.position = Vector3(0, 0.5, 0)
		bush.add_child(bm)
		for k in 5:
			var berry := MeshInstance3D.new()
			var ym := SphereMesh.new()
			ym.radius = 0.09
			ym.height = 0.18
			var ymat := StandardMaterial3D.new()
			ymat.albedo_color = Color(0.85, 0.15, 0.25)
			ymat.emission_enabled = true
			ymat.emission = Color(0.4, 0.02, 0.05)
			ym.material = ymat
			berry.mesh = ym
			berry.position = Vector3(
				crng.randf_range(-0.45, 0.45),
				0.5 + crng.randf_range(-0.3, 0.4),
				crng.randf_range(-0.45, 0.45)
			)
			bush.add_child(berry)
		glist.append({"key": bkey, "node": bush, "type": "bush", "pos": Vector2(wx, wz), "hits": 2, "max_hits": 2})

	for i in 7:
		var lx := crng.randf_range(2.0, CHUNK - 2.0)
		var lz := crng.randf_range(2.0, CHUNK - 2.0)
		var wx := cx * CHUNK + lx
		var wz := cz * CHUNK + lz
		var h := terrain_height(wx, wz)
		if h < WATER_Y:
			continue
		var f := Sprite3D.new()
		f.texture = flower_tex
		f.pixel_size = 0.008
		f.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		f.flip_h = crng.randf() < 0.5
		f.position = Vector3(lx, h + 0.55, lz)
		chunk.add_child(f)

	if glist.size() > 0:
		chunk.set_meta("gather", glist)


func _update_chunks(force: bool) -> void:
	var pcx := int(floor(player_pos.x / CHUNK))
	var pcz := int(floor(player_pos.z / CHUNK))

	var keys := chunks.keys()
	for k in keys:
		if maxi(absi(k.x - pcx), absi(k.y - pcz)) > KEEP_RADIUS:
			chunks[k].queue_free()
			chunks.erase(k)

	for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var k := Vector2i(pcx + dx, pcz + dz)
			if not chunks.has(k) and not chunk_queue.has(k):
				chunk_queue.append(k)

	chunk_queue.sort_custom(func(a, b):
		var da := Vector2(a.x - pcx, a.y - pcz).length_squared()
		var db := Vector2(b.x - pcx, b.y - pcz).length_squared()
		return da < db)

	var budget := 49 if force else 2
	while budget > 0 and chunk_queue.size() > 0:
		var k: Vector2i = chunk_queue.pop_front()
		if chunks.has(k):
			continue
		var ch := _build_chunk_mesh(k.x, k.y)
		_decorate_chunk(ch, k.x, k.y)
		add_child(ch)
		chunks[k] = ch
		budget -= 1


func _make_human(scale_f: float) -> Dictionary:
	var root := Node3D.new()
	var wrap := Node3D.new()
	wrap.rotation.y = PI
	wrap.scale = Vector3(scale_f, scale_f, scale_f)
	root.add_child(wrap)
	var anim: AnimationPlayer = null
	var anim_name := ""
	if human_scene != null:
		var model := human_scene.instantiate()
		wrap.add_child(model)
		var aps := model.find_children("*", "AnimationPlayer", true, false)
		if aps.size() > 0:
			anim = aps[0]
			var list := anim.get_animation_list()
			if list.size() > 0:
				anim_name = list[0]
				anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
				anim.play(anim_name)
				anim.speed_scale = 0.0
	return {"root": root, "anim": anim, "anim_name": anim_name}


func _set_walk(h: Dictionary, moving: bool, rate: float) -> void:
	var anim: AnimationPlayer = h["anim"]
	if anim == null or h["anim_name"] == "":
		return
	anim.speed_scale = rate if moving else 0.0


func _build_player() -> void:
	var p := _make_human(1.15)
	player_root = p["root"]
	player_anim = p["anim"]
	player_anim_name = p["anim_name"]
	add_child(player_root)
	player_pos = Vector3(0, terrain_height(0, 0), 0)
	player_root.position = player_pos


func _build_npcs() -> void:
	var name_tags := ["Айдос", "Дамир", "Алия", "Марат", "Айгерим", "Ерасыл"]
	var greetings := ["Привет!", "Салам!", "Как дела?", "Хорошего дня!", "Привет, друг!", "Рад видеть!"]
	for i in 6:
		var hx := rng.randf_range(-45, 45)
		var hz := rng.randf_range(-45, 45)
		var h := _make_human(1.0 + rng.randf_range(-0.06, 0.08))
		var root: Node3D = h["root"]
		root.position = Vector3(hx, terrain_height(hx, hz), hz)
		add_child(root)

		var tag := Label3D.new()
		tag.text = name_tags[i]
		tag.font_size = 40
		tag.pixel_size = 0.004
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.outline_size = 8
		tag.position = Vector3(0, 2.3, 0)
		root.add_child(tag)

		var bubble := Label3D.new()
		bubble.text = greetings[i]
		bubble.font_size = 46
		bubble.pixel_size = 0.005
		bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bubble.modulate = Color(1.0, 0.95, 0.4)
		bubble.outline_size = 10
		bubble.position = Vector3(0, 2.75, 0)
		bubble.visible = false
		root.add_child(bubble)

		npcs.append({
			"h": h,
			"home": Vector2(hx, hz),
			"target": Vector2(hx, hz),
			"speed": rng.randf_range(1.1, 1.8),
			"wait": rng.randf_range(1.0, 4.0),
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
		var ang := TAU * i / CRYSTAL_TOTAL + 0.7
		var dist := 60.0 + 40.0 * ((i * 7) % 8)
		var x := cos(ang) * dist
		var z := sin(ang) * dist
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


func _spawn_portal() -> void:
	portal = Node3D.new()
	portal.position = Vector3(4, terrain_height(4, 4) + 2.0, 4)
	add_child(portal)
	var t := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.4
	tm.outer_radius = 2.2
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.7, 0.2, 1.0)
	pmat.emission_enabled = true
	pmat.emission = Color(0.6, 0.1, 0.9)
	pmat.emission_energy_multiplier = 2.2
	tm.material = pmat
	t.mesh = tm
	portal.add_child(t)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.8, 0.3, 1.0)
	glow.light_energy = 3.0
	glow.omni_range = 12.0
	portal.add_child(glow)
	portal_active = true


func _make_action_btn(text: String, bg: Color, key: String) -> void:
	var b := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(3)
	sb.border_color = Color(1, 1, 1, 0.15)
	b.add_theme_stylebox_override("panel", sb)
	b.size = Vector2(92, 58)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 16)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(l)
	hotbar[key] = b


func _select(key: String) -> void:
	selected = key
	var colors := {
		"dig": Color(0.75, 0.45, 0.2, 0.6),
		"hill": Color(0.3, 0.65, 0.3, 0.6),
		"rock": Color(0.45, 0.48, 0.55, 0.6),
		"log": Color(0.55, 0.38, 0.2, 0.6)
	}
	for k in hotbar:
		var b: Panel = hotbar[k]
		var sb := StyleBoxFlat.new()
		sb.bg_color = colors[k]
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(3)
		sb.border_color = Color(1, 1, 1, 0.95) if k == selected else Color(1, 1, 1, 0.15)
		b.add_theme_stylebox_override("panel", sb)


func _layout_hotbar() -> void:
	var vp := get_viewport().get_visible_rect().size
	var keys := ["dig", "hill", "rock", "log"]
	var total_w := keys.size() * 92 + (keys.size() - 1) * 8
	var x0 := vp.x / 2.0 - total_w / 2.0
	for i in keys.size():
		hotbar[keys[i]].position = Vector2(x0 + i * 100, vp.y - 72)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	crystal_label = Label.new()
	crystal_label.position = Vector2(24, 18)
	crystal_label.text = "Кристаллы: 0/%d" % CRYSTAL_TOTAL
	crystal_label.add_theme_font_size_override("font_size", 30)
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
	hint_label.text = "ЦЕЛЬ: собери 12 кристаллов и войди в портал!\nСлева — ходьба, справа — камера, тап по миру — действие (выбери в панели внизу)"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint_label.add_theme_constant_override("outline_size", 8)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ui.add_child(hint_label)
	hint_label.offset_top = 10

	win_label = Label.new()
	win_label.text = "ПОБЕДА! Ты собрал все кристаллы и вошёл в портал!"
	win_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_label.add_theme_font_size_override("font_size", 34)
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
	jl.add_theme_font_size_override("font_size", 15)
	jl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	jl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	jump_btn.add_child(jl)

	_make_action_btn("КОПАТЬ", Color(0.75, 0.45, 0.2, 0.6), "dig")
	_make_action_btn("ХОЛМ", Color(0.3, 0.65, 0.3, 0.6), "hill")
	_make_action_btn("КАМЕНЬ", Color(0.45, 0.48, 0.55, 0.6), "rock")
	_make_action_btn("БРЕВНО", Color(0.55, 0.38, 0.2, 0.6), "log")
	for k in hotbar:
		ui.add_child(hotbar[k])
	_layout_hotbar()
	_select("dig")

	_make_tool_btn("ДОБЫТЬ", Color(0.8, 0.65, 0.2, 0.7), "gather")
	_make_tool_btn("ЕДА", Color(0.75, 0.3, 0.35, 0.7), "eat")
	_make_tool_btn("ПИТЬ", Color(0.25, 0.5, 0.85, 0.7), "drink")
	_make_tool_btn("КОСТЁР", Color(0.9, 0.55, 0.1, 0.7), "campfire")
	for k in tool_buttons:
		ui.add_child(tool_buttons[k])
	_layout_tool_buttons()

	for need in ["health", "hunger", "thirst"]:
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.5)
		bg.position = Vector2(24, 62 if need == "hunger" else (92 if need == "thirst" else 62))
		ui.add_child(bg)
		bar_bgs[need] = bg
		var bar := ColorRect.new()
		bar.color = Color(0.9, 0.25, 0.2) if need == "health" else (Color(0.95, 0.6, 0.15) if need == "hunger" else Color(0.25, 0.55, 0.95))
		ui.add_child(bar)
		bars[need] = bar
	bar_bgs["hunger"].position.y = 62
	bar_bgs["thirst"].position.y = 76
	bars["health"].position = Vector2(26, 64)
	bars["hunger"].position = Vector2(26, 78)
	bars["thirst"].position = Vector2(26, 92)
	for b in [bar_bgs["health"], bar_bgs["hunger"], bar_bgs["thirst"]]:
		b.size = Vector2(184, 10)
	for b in [bars["health"], bars["hunger"], bars["thirst"]]:
		b.size = Vector2(180, 6)

	inv_label = Label.new()
	inv_label.position = Vector2(24, 106)
	inv_label.text = ""
	inv_label.add_theme_font_size_override("font_size", 18)
	inv_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	inv_label.add_theme_constant_override("outline_size", 8)
	ui.add_child(inv_label)

	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 24)
	toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	toast_label.add_theme_constant_override("outline_size", 10)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ui.add_child(toast_label)
	toast_label.offset_top = 120
	toast_label.offset_bottom = 160
	toast_label.visible = false


func _make_tool_btn(text: String, bg: Color, key: String) -> void:
	var b := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("panel", sb)
	b.size = Vector2(104, 52)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 15)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(l)
	tool_buttons[key] = b


func _layout_tool_buttons() -> void:
	var vp := get_viewport().get_visible_rect().size
	var keys := ["gather", "eat", "drink", "campfire"]
	for i in keys.size():
		tool_buttons[keys[i]].position = Vector2(vp.x - 132, vp.y - 150 - (keys.size() - i) * 62)


func _build_audio() -> void:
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
	_update_chunks(false)

	for c in clouds:
		var n: Sprite3D = c["node"]
		var p: Vector3 = c["pos"]
		p.x += c["speed"] * delta
		if p.x - player_pos.x > 400.0:
			p.x -= 800.0
		elif p.x - player_pos.x < -400.0:
			p.x += 800.0
		if p.z - player_pos.z > 400.0:
			p.z -= 800.0
		elif p.z - player_pos.z < -400.0:
			p.z += 800.0
		n.position = p

	for b in birds:
		b["ang"] += b["speed"] * delta
		var bc: Vector3 = b["center"]
		var r: float = b["r"]
		var n: Sprite3D = b["node"]
		n.position = Vector3(
			bc.x + cos(b["ang"]) * r,
			bc.y + sin(time_acc * 2.0 + b["ph"]) * 0.8,
			bc.z + sin(b["ang"]) * r
		)

	for c in crystals:
		var n: Node3D = c["node"]
		if not c["taken"]:
			n.rotate_y(delta * 2.0)
			n.position.y = c["base_y"] + sin(time_acc * 2.0 + c["ph"]) * 0.15
		var far: bool = n.position.distance_to(player_pos) > VIEW_HIDE
		n.visible = not c["taken"] and not far
		if not c["taken"] and not far and n.position.distance_to(player_pos + Vector3(0, 1, 0)) < 1.4:
			c["taken"] = true
			crystals_taken += 1
			crystal_label.text = "Кристаллы: %d/%d" % [crystals_taken, CRYSTAL_TOTAL]
			snd_pickup.play()
			if crystals_taken >= CRYSTAL_TOTAL and not portal_active:
				_spawn_portal()
				hint_label.text = "Портал открыт у начала мира! Иди к фиолетовому свечению!"

	if portal_active and not won:
		portal.rotate_y(delta * 1.5)
		if Vector2(portal.position.x - player_pos.x, portal.position.z - player_pos.z).length() < 2.2:
			won = true
			win_label.visible = true
			_burst(player_pos + Vector3(0, 1, 0), Color(0.8, 0.3, 1.0), 40)

	_update_player(delta)
	_update_npcs(delta)
	_update_camera()
	_update_marker()
	_update_survival(delta)


func _update_survival(delta: float) -> void:
	if toast_t > 0.0:
		toast_t -= delta
		if toast_t <= 0.0:
			toast_label.visible = false

	var light: float = clampf(clock.light_level(), 0.0, 1.0)
	sun_ref.light_energy = 0.12 + light * 1.2
	var elev := -8.0 - 55.0 * light
	sun_ref.rotation_degrees.x = elev
	var day_top := Color(0.25, 0.5, 0.92)
	var night_top := Color(0.02, 0.03, 0.08)
	var day_hor := Color(0.78, 0.87, 0.96)
	var night_hor := Color(0.06, 0.08, 0.16)
	sky_mat_ref.sky_top_color = night_top.lerp(day_top, light)
	sky_mat_ref.sky_horizon_color = night_hor.lerp(day_hor, light)
	env_ref.fog_light_color = Color(0.05, 0.07, 0.14).lerp(Color(0.72, 0.82, 0.92), light)
	env_ref.glow_intensity = 0.35 + (1.0 - light) * 0.5

	bars["health"].size.x = 180.0 * clampf(stats.health / 100.0, 0.0, 1.0)
	bars["hunger"].size.x = 180.0 * clampf(stats.hunger / 100.0, 0.0, 1.0)
	bars["thirst"].size.x = 180.0 * clampf(stats.thirst / 100.0, 0.0, 1.0)

	inv_label.text = "Дерево: %d   Камень: %d   Ягоды: %d   День %d" % [
		inv.count(&"wood"), inv.count(&"stone"), inv.count(&"berries"), clock.day
	]


func _toast(msg: String) -> void:
	toast_label.text = msg
	toast_label.visible = true
	toast_t = 2.5


func _gather() -> void:
	var best: Dictionary = {}
	var best_d := 3.5
	for k in chunks:
		if not chunks[k].has_meta("gather"):
			continue
		for g in chunks[k].get_meta("gather"):
			if not is_instance_valid(g["node"]):
				continue
			var d: float = Vector2(g["pos"].x - player_pos.x, g["pos"].y - player_pos.z).length()
			if d < best_d:
				best_d = d
				best = g
	if best.is_empty():
		_toast("Рядом нет ресурсов. Подойди к дереву, камню или кусту")
		return

	best["hits"] -= 1
	snd_dig.play()
	var node: Node3D = best["node"]
	node.scale = Vector3(1.08, 1.08, 1.08)
	get_tree().create_timer(0.1).timeout.connect(func():
		if is_instance_valid(node):
			node.scale = Vector3.ONE)

	var item := ""
	match best["type"]:
		"tree": item = &"wood"
		"rock": item = &"stone"
		"bush": item = &"berries"

	if best["hits"] <= 0:
		gathered[best["key"]] = true
		node.create_tween().tween_property(node, "scale", Vector3(0.05, 0.05, 0.05), 0.35)
		get_tree().create_timer(0.4).timeout.connect(func():
			if is_instance_valid(node):
				node.queue_free())
		inv.add(item, 2)
		_toast("Собрано: %s x2" % content.items[String(item)]["name"])
	else:
		inv.add(item, 1)
		_toast("%s: %s (+1)" % [content.items[String(item)]["name"], best["hits"]])


func _eat() -> void:
	var best_id := &""
	var best_val := -1.0
	for id in [&"berries", &"trail_mix"]:
		if inv.count(id) > 0:
			var f: Dictionary = content.items[String(id)].get("food", {})
			var v: float = f.get("hunger", 0.0) + f.get("thirst", 0.0)
			if v > best_val:
				best_val = v
				best_id = id
	if best_id == &"":
		_toast("Нет еды! Собери ягоды с кустов")
		return
	var f2: Dictionary = content.items[String(best_id)].get("food", {})
	inv.remove_all({best_id: 1})
	for need in f2:
		stats.restore(StringName(need), f2[need])
	_toast("Съел: %s" % content.items[String(best_id)]["name"])
	snd_pickup.play()


func _drink() -> void:
	var ahead := player_pos + Vector3(-sin(player_root.rotation.y), 0, -cos(player_root.rotation.y)) * 2.0
	if terrain_height(ahead.x, ahead.z) < WATER_Y + 0.25 or terrain_height(player_pos.x, player_pos.z) < WATER_Y + 0.25:
		stats.restore(&"thirst", 45.0)
		_toast("Напился воды")
		snd_pickup.play()
	else:
		_toast("Подойди к озеру, чтобы напиться")


func _campfire() -> void:
	if not inv.remove_all({&"wood": 2, &"stone": 1}):
		_toast("Нужно: 2 дерева + 1 камень")
		return
	var fire := Node3D.new()
	fire.position = Vector3(player_pos.x, terrain_height(player_pos.x, player_pos.z), player_pos.z)
	add_child(fire)
	var logs := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.25
	lm.bottom_radius = 0.3
	lm.height = 0.5
	lm.material = chunk_mats["log"]
	logs.mesh = lm
	logs.rotation_degrees = Vector3(0, 0, 90)
	logs.position = Vector3(0, 0.15, 0)
	fire.add_child(logs)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.light_energy = 2.5
	light.omni_range = 10.0
	light.position = Vector3(0, 1.0, 0)
	fire.add_child(light)
	var fl := CPUParticles3D.new()
	fl.amount = 14
	fl.lifetime = 0.7
	fl.direction = Vector3(0, 1, 0)
	fl.spread = 12.0
	fl.initial_velocity_min = 1.2
	fl.initial_velocity_max = 2.2
	fl.gravity = Vector3.ZERO
	fl.scale_amount_min = 0.08
	fl.scale_amount_max = 0.16
	var fm := SphereMesh.new()
	fm.radius = 0.5
	fm.height = 1.0
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.5, 0.1)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.4, 0.05)
	fmat.emission_energy_multiplier = 2.0
	fm.material = fmat
	fl.mesh = fm
	fl.position = Vector3(0, 0.4, 0)
	fl.emitting = true
	fire.add_child(fl)
	_toast("Костёр готов! Тепло и светло")
	snd_place.play()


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
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.2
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
		_burst(pos, Color(0.45, 0.33, 0.2), 14)
		snd_dig.play()
	elif mode == "hill":
		_edit_terrain(pos, false)
		_burst(pos, Color(0.45, 0.33, 0.2), 14)
		snd_place.play()
	elif mode == "rock":
		_place_object(pos, "rock")
	elif mode == "log":
		_place_object(pos, "log")


func _edit_terrain(p: Vector3, dig: bool) -> void:
	var strength := -1.6 if dig else 1.2
	var cgx := int(round((p.x - 0.0) / CELL))
	var cgz := int(round(p.z / CELL))
	var rad := int(EDIT_RADIUS / CELL) + 1
	var touched := {}
	for gz in range(cgz - rad, cgz + rad + 1):
		for gx in range(cgx - rad, cgx + rad + 1):
			var wx := gx * CELL
			var wz := gz * CELL
			var d := Vector2(wx - p.x, wz - p.z).length()
			if d < EDIT_RADIUS:
				var fall := 1.0 - d / EDIT_RADIUS
				var key := Vector2i(gx, gz)
				edits[key] = clampf(edits.get(key, 0.0) + strength * fall * fall, -10.0, 12.0)
				touched[Vector2i(int(floor(float(gx) / CRES)), int(floor(float(gz) / CRES)))] = true
	for k in touched:
		if chunks.has(k):
			var old: Node3D = chunks[k]
			chunks.erase(k)
			old.queue_free()
			var ch := _build_chunk_mesh(k.x, k.y)
			_decorate_chunk(ch, k.x, k.y)
			add_child(ch)
			chunks[k] = ch


func _place_object(pos: Vector3, kind: String) -> void:
	var cost: Dictionary = {&"stone": 1} if kind == "rock" else {&"wood": 1}
	if not inv.remove_all(cost):
		_toast("Нужно: %s" % ("1 камень" if kind == "rock" else "1 дерево (ДОБЫТЬ по дереву)"))
		return
	var body := StaticBody3D.new()
	body.set_meta("placed", true)
	var hx := pos.x
	var hz := pos.z
	body.position = Vector3(hx, terrain_height(hx, hz), hz)
	add_child(body)

	var cs := CollisionShape3D.new()
	var mesh := MeshInstance3D.new()

	if kind == "rock":
		var sm := SphereMesh.new()
		sm.radius = 0.75
		sm.height = 1.3
		sm.material = chunk_mats["rock"]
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
		cm.material = chunk_mats["log"]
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
		player_pos = np
		player_root.rotation.y = lerp_angle(
			player_root.rotation.y,
			atan2(-dir.x, -dir.z),
			minf(10.0 * delta, 1.0)
		)
	else:
		pass
	_set_walk({"anim": player_anim, "anim_name": player_anim_name}, moving, 1.5)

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


func _update_npcs(delta: float) -> void:
	for npc in npcs:
		var h: Dictionary = npc["h"]
		var root: Node3D = h["root"]
		var far: bool = root.position.distance_to(player_pos) > VIEW_HIDE
		root.visible = not far
		if far:
			continue

		var home: Vector2 = npc["home"]
		var target: Vector2 = npc["target"]
		var pos := Vector2(root.position.x, root.position.z)

		var moving := false
		if npc["wait"] > 0.0:
			npc["wait"] -= delta
		else:
			var d := target - pos
			if d.length() < 0.5:
				npc["wait"] = rng.randf_range(2.0, 6.0)
				npc["target"] = home + Vector2(rng.randf_range(-25, 25), rng.randf_range(-25, 25))
			else:
				moving = true
				var dirv := d.normalized()
				var stepv: Vector2 = dirv * npc["speed"] * delta
				var nx := pos.x + stepv.x
				var nz := pos.y + stepv.y
				root.position.x = nx
				root.position.z = nz
				root.position.y = terrain_height(nx, nz)
				root.rotation.y = lerp_angle(
					root.rotation.y,
					atan2(-dirv.x, -dirv.y),
					minf(8.0 * delta, 1.0)
				)
		_set_walk(h, moving, 1.2)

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
			for k in tool_buttons:
				var tb: Control = tool_buttons[k]
				if _in_rect(event.position, tb.position, tb.size):
					match k:
						"gather": _gather()
						"eat": _eat()
						"drink": _drink()
						"campfire": _campfire()
					return
			for k in hotbar:
				var b: Control = hotbar[k]
				if _in_rect(event.position, b.position, b.size):
					_select(k)
					return
			if event.position.x < vp.x * 0.45 and move_touch == -1:
				move_touch = event.index
				joy = Vector2.ZERO
				_show_joy(event.position)
			elif look_touch == -1:
				look_touch = event.index
				look_last = event.position
				look_start = event.position
				look_t0 = Time.get_ticks_msec()
				look_dist = 0.0
		else:
			if event.index == move_touch:
				move_touch = -1
				joy = Vector2.ZERO
				joy_base.visible = false
				joy_knob.visible = false
			elif event.index == look_touch:
				look_touch = -1
				var held := Time.get_ticks_msec() - look_t0
				if held < 300 and look_dist < 15.0 and not won:
					_do_action(selected)
	elif event is InputEventScreenDrag:
		if event.index == move_touch:
			_move_joy(event.position)
		elif event.index == look_touch:
			var rel: Vector2 = event.position - look_last
			look_last = event.position
			look_dist += rel.length()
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
			_do_action(selected)
		elif k == KEY_Q:
			_do_action("dig")
		elif k == KEY_1:
			_select("dig")
		elif k == KEY_2:
			_select("hill")
		elif k == KEY_3:
			_select("rock")
		elif k == KEY_4:
			_select("log")
		elif k == KEY_G:
			_gather()
		elif k == KEY_R:
			_eat()
		elif k == KEY_T:
			_drink()
		elif k == KEY_C:
			_campfire()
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
