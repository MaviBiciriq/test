extends "res://main.gd"

var mats = {}
var menu_cam: Camera3D
var sens = 1.5
var spin = 0.0
var walk = 0.0
var last_hp = 100
var last_pos = Vector3.ZERO
var legs = []
var shot_sound: AudioStreamWAV
var hurt: ColorRect
var marker: Label
var gyro_bias := Vector3.ZERO
var gyro_filtered := Vector3.ZERO
var gyro_deadzone := 0.055
var gyro_still_threshold := 0.16

func read_stable_gyro(delta: float) -> Vector3:
	var raw = Input.get_gyroscope()
	if raw.length() < gyro_still_threshold:
		var bias_weight = clampf(delta * 1.4, 0.0, 1.0)
		gyro_bias = gyro_bias.lerp(raw, bias_weight)
		gyro_filtered = gyro_filtered.lerp(Vector3.ZERO, clampf(delta * 22.0, 0.0, 1.0))
		return Vector3.ZERO

	var corrected = raw - gyro_bias
	for axis in 3:
		var value = corrected[axis]
		if absf(value) <= gyro_deadzone:
			corrected[axis] = 0.0
		else:
			corrected[axis] = signf(value) * (absf(value) - gyro_deadzone)

	gyro_filtered = gyro_filtered.lerp(corrected, clampf(delta * 16.0, 0.0, 1.0))
	return gyro_filtered

func draw_brand_mark(canvas: Control) -> void:
	var size = canvas.size
	var center = size * 0.5
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color("101c29"), true, 14.0)
	canvas.draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color("263c50"), false, 2.0, true)
	var outer = PackedVector2Array([
		center + Vector2(0, -25),
		center + Vector2(22, -12),
		center + Vector2(22, 13),
		center + Vector2(0, 27),
		center + Vector2(-22, 13),
		center + Vector2(-22, -12)
	])
	canvas.draw_colored_polygon(outer, Color("2d8eae"))
	var inner = PackedVector2Array([
		center + Vector2(0, -16),
		center + Vector2(13, -8),
		center + Vector2(13, 8),
		center + Vector2(0, 16),
		center + Vector2(-13, 8),
		center + Vector2(-13, -8)
	])
	canvas.draw_colored_polygon(inner, Color("d8f4f5"))
	canvas.draw_line(center + Vector2(-8, 0), center + Vector2(8, 0), Color("173247"), 3.0, true)
	canvas.draw_line(center + Vector2(0, -8), center + Vector2(0, 8), Color("173247"), 3.0, true)

# prosedurel dokular: tugla, sandik, kum/tas
func mat(c):
	if not mats.has(c):
		var n = FastNoiseLite.new()
		n.frequency = 0.09
		var img = Image.create(64, 64, false, Image.FORMAT_RGB8)
		var brick = c == Color("a9784f")
		var wood = c == Color("7a5a3a")
		for x in 64:
			for y in 64:
				var v = 1.0 + n.get_noise_2d(x, y) * 0.22 + randf_range(-0.05, 0.05)
				if brick and (y % 16 < 2 or (x + (y / 16 % 2) * 16) % 32 < 2):
					v = 1.3
				if wood and (x < 6 or x > 57 or y < 6 or y > 57 or abs(x - y) < 4):
					v *= 0.65
				img.set_pixel(x, y, Color(c.r * v, c.g * v, c.b * v))
		img.generate_mipmaps()
		var m = StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.5
		m.uv1_offset = Vector3.ONE * 0.5
		m.roughness = 0.85
		mats[c] = m
	return mats[c]

func cyl(r, h, pos, c, parent):
	var mi = MeshInstance3D.new()
	var m = CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 10
	mi.mesh = m
	mi.material_override = mat(c)
	mi.position = pos
	parent.add_child(mi)
	return mi

func build_map():
	super()
	for n in get_children():
		if n is WorldEnvironment:
			var e = n.environment
			var sky = Sky.new()
			var sm = ProceduralSkyMaterial.new()
			sm.sky_top_color = Color("3b7fd1")
			sm.sky_horizon_color = Color("f2d7a6")
			sm.ground_horizon_color = Color("f2d7a6")
			sky.sky_material = sm
			e.sky = sky
			e.background_mode = Environment.BG_SKY
			e.fog_enabled = true
			e.fog_light_color = Color("e8d2a8")
			e.fog_density = 0.004
	var stone = Color("8d9aa5")
	var plaster = Color("d9c199")
	var red = Color("9c4a32")
	for s in [-1, 1]:
		# yuksek platform ve rampa
		solid(Vector3(12,2,10), Vector3(34*s,1,-30*s), stone)
		solid(Vector3(4,0.3,5.4), Vector3(34*s,0.86,-22.5*s), stone)
		get_child(get_child_count() - 1).rotation.x = 0.38 * s
		# binalar, cati, pencere, kapi
		for z in [-12, 30]:
			var p = Vector3(43*s, 0, z*s)
			solid(Vector3(10,7,12), p + Vector3(0,3.5,0), plaster)
			solid(Vector3(11,0.6,13), p + Vector3(0,7.3,0), red)
			for w in [-3.5, 0.0, 3.5]:
				mesh(Vector3(0.2,1.4,1.4), p + Vector3(-5.05*s,4.6,w), Color("2f4a63"), self)
				mesh(Vector3(0.4,0.15,1.8), p + Vector3(-5.1*s,3.8,w), red, self)
			mesh(Vector3(0.2,2.8,1.8), p + Vector3(-5.05*s,1.4,0), Color("5b3a22"), self)
		# gecit kemerleri
		for z in [-15, 15]:
			solid(Vector3(2.4,1.2,13), Vector3(18*s,5.4,z), red)
		# variller ve palmiyeler
		for i in 6:
			var b = Vector3((13 + i % 2)*s, 0.65, -40 + i*16)
			cyl(0.5, 1.3, b, Color("3f6b4f") if i % 2 else Color("b0452f"), self)
			var t = Vector3(27*s, 0, -40 + i*16)
			cyl(0.25, 6.0, t + Vector3(0,3,0), Color("8a6238"), self)
			for k in 6:
				var leaf = mesh(Vector3(0.5,0.08,2.6), t + Vector3(0,6,0), Color("3f8a3a"), self)
				leaf.rotation = Vector3(0.35, k * TAU / 6, 0)
				leaf.translate_object_local(Vector3(0,0,1.2))
		var l = Label3D.new()
		l.text = "A" if s > 0 else "B"
		l.font_size = 512
		l.modulate = Color("d83b01")
		l.position = Vector3(34*s, 4.5, -30*s)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(l)

func button(text, parent, fn):
	var b = super(text, parent, fn)
	b.custom_minimum_size.y = 58
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

func label(text, size, parent, c = Color.WHITE):
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	parent.add_child(l)
	return l

func row(parent):
	var r = HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	parent.add_child(r)
	return r

func build_menu():
	menu_cam = Camera3D.new()
	add_child(menu_cam)
	menu_cam.make_current()
	menu = Control.new()
	ui.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var viewport_size = get_viewport().get_visible_rect().size
	var card_size = Vector2(minf(viewport_size.x - 32.0, 540.0), minf(viewport_size.y - 32.0, 688.0))
	var card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", style(Color("0b121b"), 24))
	card.custom_minimum_size = card_size
	card.size = card_size
	card.position = (viewport_size - card_size) * 0.5
	menu.add_child(card)

	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	var brand = row(v)
	var mark = Control.new()
	mark.custom_minimum_size = Vector2(68, 68)
	mark.draw.connect(draw_brand_mark.bind(mark))
	brand.add_child(mark)
	var brand_text = VBoxContainer.new()
	brand_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand_text.add_theme_constant_override("separation", 0)
	brand.add_child(brand_text)
	label("POLY", 38, brand_text, Color("f2f7fb"))
	label("FIELD OPERATIONS", 14, brand_text, Color("60cdff"))
	label("1v1  •  Peer to peer", 18, v, Color("91a6b7"))

	var divider = ColorRect.new()
	divider.color = Color(1, 1, 1, 0.12)
	divider.custom_minimum_size.y = 1
	v.add_child(divider)

	var play_b = button("ANTRENMAN", v, func(): start(false))
	play_b.add_theme_stylebox_override("normal", style(Color("126b91"), 8))
	var r = row(v)
	button("Oda kur", r, func(): net(true))
	button("Katıl", r, func(): net(false))
	r = row(v)
	button("Yapıştır", r, func(): box.text = DisplayServer.clipboard_get())
	button("Kodu uygula", r, apply_code)
	info = label("Oynamak için bir mod seç", 20, v)
	box = TextEdit.new()
	box.custom_minimum_size.y = 90
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.placeholder_text = "Bağlantı kodu"
	v.add_child(box)
	label("Jiroskop hassasiyeti", 18, v)
	var sl = HSlider.new()
	sl.min_value = 0.5
	sl.max_value = 4.0
	sl.step = 0.1
	sl.value = sens
	sl.custom_minimum_size.y = 34
	sl.value_changed.connect(func(x): sens = x)
	v.add_child(sl)
	button("Jiroskop yönünü çevir", v, func():
		gyro_dir *= -1.0
		gyro_bias = Vector3.ZERO
		gyro_filtered = Vector3.ZERO
	)

	card.modulate.a = 0.0
	card.create_tween().tween_property(card, "modulate:a", 1.0, 0.35)

func start(online):
	if player:
		return
	super(online)
	menu_cam.queue_free()
	if enemy == null:
		return

	var cloth = Color("4a5a3a")
	var dark = Color("26282c")
	var skin = Color("e0aa7a")
	for s in [-1, 1]:
		var hip = Node3D.new()
		hip.position = Vector3(0.17*s, 0.85, 0)
		enemy.add_child(hip)
		mesh(Vector3(0.24,0.75,0.28), Vector3(0,-0.38,0), cloth, hip)
		mesh(Vector3(0.26,0.14,0.38), Vector3(0,-0.78,-0.05), dark, hip)
		legs.append(hip)
		var arm = mesh(Vector3(0.16,0.62,0.18), Vector3(0.38*s,1.18,-0.14), cloth, enemy)
		arm.rotation.x = 0.7
	mesh(Vector3(0.58,0.62,0.32), Vector3(0,1.17,0), cloth, enemy)
	mesh(Vector3(0.62,0.42,0.38), Vector3(0,1.18,0), dark, enemy)
	mesh(Vector3(0.32,0.3,0.32), Vector3(0,1.66,0), skin, enemy)
	cyl(0.21, 0.16, Vector3(0,1.85,0), Color("3d4a2e"), enemy)
	mesh(Vector3(0.26,0.08,0.04), Vector3(0,1.7,-0.17), dark, enemy)
	mesh(Vector3(0.08,0.12,0.8), Vector3(0.12,1.1,-0.45), dark, enemy)

func equip(i):
	super(i)
	var skin = Color("e0aa7a")
	var sleeve = Color("4a5a3a")
	var metal = Color("55585f")
	var n = W[i][7]
	for p in ([Vector3(0.02,-0.1,0.0)] if i < 3 else [Vector3(0.02,-0.1,0.0), Vector3(-0.07,-0.08,-n*0.6)]):
		mesh(Vector3(0.09,0.09,0.11), p, skin, gun)
		var a = mesh(Vector3(0.11,0.11,0.45), p + Vector3(0.04 if p.x > 0 else -0.08,-0.09,0.24), sleeve, gun)
		a.rotation = Vector3(0.35, 0.15 if p.x > 0 else -0.35, 0)
	if i > 0:
		var barrel = cyl(0.018, 0.16, Vector3(0,0.02,-n-0.07), metal, gun)
		barrel.rotation.x = PI / 2
		mesh(Vector3(0.02,0.04,0.03), Vector3(0,0.075,-n+0.05), metal, gun)
		mesh(Vector3(0.04,0.03,0.04), Vector3(0,0.07,-0.05), metal, gun)
		if n > 0.7:
			mesh(Vector3(0.06,0.09,0.22), Vector3(0,-0.02,0.1), Color("6b4a2b"), gun)
	else:
		mesh(Vector3(0.05,0.08,0.14), Vector3(0,-0.02,0.0), Color("26282c"), gun)

func build_hud():
	super()
	hurt = ColorRect.new()
	hurt.color = Color(0.8,0,0,0)
	hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hurt)
	hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marker = label("✕", 44, hud, Color("ff5a36"))
	marker.position = get_viewport().get_visible_rect().size / 2 - Vector2(18,30)
	marker.modulate.a = 0

func bang(vol, pitch):
	if not shot_sound:
		var data = PackedByteArray()
		for i in 5000:
			data.append(int(randf_range(-120,120) * exp(-i / 900.0)) & 255)
		shot_sound = AudioStreamWAV.new()
		shot_sound.data = data
		shot_sound.mix_rate = 22050
	var a = AudioStreamPlayer.new()
	a.stream = shot_sound
	a.volume_db = vol
	a.pitch_scale = pitch
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()

func shoot():
	var before = cool
	super()
	if cool <= before:
		return
	if wi == 0:
		var k = gun.create_tween()
		k.tween_property(gun, "rotation", Vector3(-0.5,0.9,0), 0.1)
		k.tween_property(gun, "rotation", Vector3.ZERO, 0.2)
	else:
		bang(-6, [1,1.4,0.8,1.3,1.0,1.1,0.55][wi])
		gun.rotation.x = W[wi][6] * 4
		gun.create_tween().tween_property(gun, "rotation:x", 0.0, 0.12)
	var from = cam.global_position
	var end = from - cam.global_basis.z * (2.5 if wi == 0 else 200.0)
	var q = PhysicsRayQueryParameters3D.create(from, end)
	q.exclude = [player.get_rid()]
	var hit = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit:
		return
	if hit.collider == enemy:
		marker.modulate.a = 1
		marker.create_tween().tween_property(marker, "modulate:a", 0.0, 0.25)
	if wi > 0:
		var puff = mesh(Vector3.ONE * 0.12, hit.position, Color("c0392b") if hit.collider == enemy else Color("5a4a38"), self)
		var t = puff.create_tween()
		t.tween_property(puff, "scale", Vector3.ONE * 2.5, 0.15)
		t.tween_property(puff, "scale", Vector3.ZERO, 0.2)
		t.tween_callback(puff.queue_free)

func _physics_process(dt):
	if not player:
		spin += dt * 0.12
		menu_cam.position = Vector3(sin(spin) * 36, 17, cos(spin) * 36)
		menu_cam.look_at(Vector3(0,2,0))
		return

	if gyro:
		var motion = read_stable_gyro(dt) * dt * gyro_dir * sens
		look(motion.y, motion.x)

	var keep_gyro = gyro
	gyro = false
	super(dt)
	gyro = keep_gyro

	if enemy != null:
		var moved = enemy.position.distance_to(last_pos)
		last_pos = enemy.position
		walk += moved * 3.0
		for i in legs.size():
			legs[i].rotation.x = sin(walk + i * PI) * 0.6 if moved > 0.005 else 0.0

	if hp < last_hp:
		hurt.color.a = 0.45
	last_hp = hp
	hurt.color.a = move_toward(hurt.color.a, 0.0, dt)
