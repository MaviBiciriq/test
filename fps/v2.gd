extends "res://map.gd"

# ad, hasar, aralik, sarjor, dolum, oto, tepme, boy, sacma, ses, renk, sarjor tipi, durbun, dipcik
const GUNS = [
	["Bicak",55,0.5,0,0.0,false,0.0,0.3,1,1.0,"c8ced6",0,false,false],
	["Glock-18",22,0.15,20,1.6,false,0.012,0.3,1,1.4,"2b2b2e",0,false,false],
	["Deagle",55,0.35,7,2.0,false,0.05,0.4,1,0.8,"a9adb5",0,false,false],
	["MP5",24,0.08,30,2.2,true,0.012,0.5,1,1.3,"26282c",2,false,true],
	["AK-47",34,0.1,30,2.5,true,0.024,0.85,1,1.0,"303034",2,false,true],
	["M4A1",30,0.09,30,2.6,true,0.018,0.8,1,1.1,"25272b",1,false,true],
	["AWP",110,1.4,5,3.2,false,0.09,1.15,1,0.55,"3d5a3d",1,true,true],
	["USP-S",32,0.17,12,1.8,false,0.015,0.42,1,1.6,"1d1e22",0,false,false],
	["P90",23,0.066,50,3.0,true,0.01,0.55,1,1.5,"3a3f36",4,false,true],
	["UMP-45",30,0.1,25,2.4,true,0.018,0.55,1,0.95,"33353a",1,false,true],
	["FAMAS",28,0.09,25,2.7,true,0.017,0.7,1,1.15,"4a4d52",1,false,true],
	["AUG",31,0.095,30,2.8,true,0.016,0.75,1,1.05,"56624a",2,true,true],
	["Nova",14,0.9,8,3.0,false,0.07,0.85,8,0.6,"222226",0,false,true],
	["XM1014",12,0.3,7,3.2,true,0.05,0.8,8,0.7,"2e2a26",0,false,true],
	["Scout",75,1.1,10,2.8,false,0.06,1.05,1,0.75,"5a5142",1,true,true],
	["M249",32,0.085,100,4.5,true,0.022,0.95,1,0.9,"3b3d36",3,false,true]]
const ACCENT = Color("0078d4")

var gi = 4
var mags = []
var picker: Control
var pages = []
var tabs = []

# ---------- yukseklik ----------
func stairs(a, b, width):
	var d = b - a
	var flat = Vector3(d.x, 0, d.z)
	var body = StaticBody3D.new()
	var cs = CollisionShape3D.new()
	var s = BoxShape3D.new()
	s.size = Vector3(width, 0.3, d.length())
	cs.shape = s
	body.add_child(cs)
	body.basis = Basis.looking_at(d.normalized(), Vector3.UP)
	body.position = (a + b) / 2 - body.basis.y * 0.15
	add_child(body)
	var n = int(d.y / 0.3) + 1
	for i in n:
		var h = d.y * (i + 1) / n
		var size = Vector3(flat.length() / n, h, width) if abs(d.x) > abs(d.z) else Vector3(width, h, flat.length() / n)
		mesh(size, a + flat * (i + 0.5) / n + Vector3(0, h / 2, 0), TRIM if i % 2 else WALL, self)

func build_map():
	super()
	var stone = Color("9b8a70")
	# orta kopru ve iki merdiveni
	solid(Vector3(12,0.4,8), Vector3(0,3.3,8), WOOD)
	for z in [4.1, 11.9]:
		mesh(Vector3(6,0.12,0.12), Vector3(0,4.5,z), TRIM, self)
	stairs(Vector3(4.5,0,22), Vector3(4.5,3.5,12), 3.0)
	stairs(Vector3(-4.5,0,-6), Vector3(-4.5,3.5,4), 3.0)
	for s in [-1, 1]:
		# bolge arkasi yuksek teras + merdiven
		solid(Vector3(16,3,12), Vector3(38*s,1.5,-40), stone)
		stairs(Vector3(33*s,0,-27), Vector3(33*s,3,-34), 4.0)
		# koridor boyunca balkon
		var end = 6.0 if s > 0 else -6.0
		solid(Vector3(3,0.3,end + 34), Vector3(40.5*s,2.85,(end - 34) / 2), WOOD)
		mesh(Vector3(0.1,0.1,end + 34), Vector3(39.1*s,4.0,(end - 34) / 2), TRIM, self)
		for z in range(-33, int(end), 9):
			solid(Vector3(0.35,2.7,0.35), Vector3(39.2*s,1.35,z), TRIM)
			mesh(Vector3(0.12,1.1,0.12), Vector3(39.1*s,3.5,z), TRIM, self)
		stairs(Vector3(40.5*s,0,end + 7), Vector3(40.5*s,3,end), 3.0)
	# dogus noktalarinda nisanci balkonlari
	solid(Vector3(8,3,6), Vector3(14,1.5,43), stone)
	stairs(Vector3(14,0,33), Vector3(14,3,40), 4.0)
	solid(Vector3(6,2,8), Vector3(-11,1,-41), stone)
	stairs(Vector3(-11,0,-32), Vector3(-11,2,-37), 4.0)

# ---------- silahlar ----------
func start(online):
	if player:
		return
	for g in GUNS:
		mags.append(g[3])
	super(online)
	player.floor_snap_length = 0.6

func equip(i):
	gi = i
	var d = GUNS[i]
	wi = 0 if i == 0 else (4 if d[5] else 1)
	reloading = false
	if gun:
		gun.queue_free()
	gun = Node3D.new()
	cam.add_child(gun)
	var n = d[7]
	var c = Color(d[10])
	var dark = Color("1c1d20")
	var skin = Color("e0aa7a")
	if i == 0:
		mesh(Vector3(0.015,0.06,n), Vector3(0,0,-0.18), c, gun)
		mesh(Vector3(0.05,0.07,0.13), Vector3(0,-0.01,0.03), dark, gun)
	else:
		mesh(Vector3(0.07,0.1,n * 0.75), Vector3(0,0,-n * 0.38), c, gun)
		cyl(0.018, n * 0.4, Vector3(0,0.02,-n * 0.9), dark, gun).rotation.x = PI / 2
		mesh(Vector3(0.045,0.16,0.07), Vector3(0,-0.11,-0.02), dark, gun).rotation.x = -0.25
		mesh(Vector3(0.015,0.04,0.02), Vector3(0,0.07,-n * 0.7), dark, gun)
		if d[13]:
			mesh(Vector3(0.06,0.09,0.22), Vector3(0,-0.02,0.11), Color("6b4a2b") if i == 4 else c, gun)
		match d[11]:
			1: mesh(Vector3(0.045,0.2,0.09), Vector3(0,-0.13,-n * 0.42), dark, gun)
			2:
				mesh(Vector3(0.045,0.12,0.09), Vector3(0,-0.09,-n * 0.42), dark, gun)
				mesh(Vector3(0.045,0.12,0.09), Vector3(0,-0.18,-n * 0.47), dark, gun).rotation.x = 0.5
			3: mesh(Vector3(0.14,0.16,0.18), Vector3(0,-0.12,-n * 0.4), Color("3f5236"), gun)
			4: mesh(Vector3(0.06,0.05,n * 0.55), Vector3(0,0.075,-n * 0.35), Color("8a6a35"), gun)
		if d[12]:
			cyl(0.035, 0.28, Vector3(0,0.11,-n * 0.35), dark, gun).rotation.x = PI / 2
		if d[8] > 1:
			mesh(Vector3(0.075,0.07,0.22), Vector3(0,-0.05,-n * 0.6), Color("6b4a2b"), gun)
	mesh(Vector3(0.09,0.09,0.11), Vector3(0.02,-0.1,0), skin, gun)
	mesh(Vector3(0.11,0.11,0.45), Vector3(0.07,-0.19,0.24), Color("4a5a3a"), gun).rotation = Vector3(0.35,0.15,0)
	if n > 0.45:
		mesh(Vector3(0.09,0.08,0.1), Vector3(-0.05,-0.08,-n * 0.6), skin, gun)
	gun.position = Vector3(0.25,-0.6,-0.4)
	gun.create_tween().tween_property(gun, "position:y", -0.25, 0.25).set_trans(Tween.TRANS_BACK)
	cool = 0.3

func reload():
	var i = gi
	if reloading or i == 0 or mags[i] == GUNS[i][3]:
		return
	reloading = true
	var g = gun
	var time = GUNS[i][4]
	var t = g.create_tween()
	t.tween_property(g, "rotation", Vector3(-0.6,0,0.5), time * 0.3)
	t.tween_interval(time * 0.4)
	t.tween_property(g, "rotation", Vector3.ZERO, time * 0.3)
	await t.finished
	if g == gun:
		mags[i] = GUNS[i][3]
		reloading = false

func shoot():
	if cool > 0 or reloading:
		return
	var d = GUNS[gi]
	if gi > 0 and mags[gi] <= 0:
		reload()
		return
	cool = d[2]
	if gi > 0:
		mags[gi] -= 1
		cam.rotation.x = clamp(cam.rotation.x + d[6], -1.4, 1.4)
		bang(-6, d[9])
		var flash = mesh(Vector3.ONE * 0.09, Vector3(0,0.02,-d[7] - 0.1), Color("ffd54a"), gun)
		get_tree().create_timer(0.05).timeout.connect(flash.queue_free)
		gun.position.z = -0.3
		gun.rotation.x = d[6] * 4
	else:
		gun.rotation = Vector3(-0.5,0.9,0)
	gun.create_tween().tween_property(gun, "rotation", Vector3.ZERO, 0.15)
	var from = cam.global_position
	var damage_total = 0
	for i in d[8]:
		var dir = -cam.global_basis.z
		if d[8] > 1:
			dir = (dir + Vector3(randf_range(-1,1), randf_range(-1,1), randf_range(-1,1)) * 0.05).normalized()
		var q = PhysicsRayQueryParameters3D.create(from, from + dir * (2.5 if gi == 0 else 200.0))
		q.exclude = [player.get_rid()]
		var hit = get_world_3d().direct_space_state.intersect_ray(q)
		if not hit:
			continue
		if hit.collider == enemy:
			damage_total += d[1]
		if gi > 0:
			var puff = mesh(Vector3.ONE * 0.1, hit.position, Color("c0392b") if hit.collider == enemy else Color("5a4a38"), self)
			var t = puff.create_tween()
			t.tween_property(puff, "scale", Vector3.ONE * 2.2, 0.12)
			t.tween_property(puff, "scale", Vector3.ZERO, 0.2)
			t.tween_callback(puff.queue_free)
	if damage_total == 0:
		return
	marker.modulate.a = 1
	marker.create_tween().tween_property(marker, "modulate:a", 0.0, 0.25)
	if enemy.get_meta("online"):
		damage.rpc(damage_total)
	else:
		enemy.set_meta("hp", enemy.get_meta("hp") - damage_total)
		if enemy.get_meta("hp") <= 0:
			kills += 1
			enemy.set_meta("hp", 100)

func build_hud():
	super()
	picker = PanelContainer.new()
	picker.add_theme_stylebox_override("panel", style(Color(0.1,0.11,0.14,0.94), 16))
	var grid = GridContainer.new()
	grid.columns = 4
	picker.add_child(grid)
	for i in GUNS.size():
		var b = button(GUNS[i][0], grid, func(): equip(i); picker.hide())
		b.custom_minimum_size = Vector2(170,80)
	hud.add_child(picker)
	picker.position = (get_viewport().get_visible_rect().size - Vector2(720,370)) / 2
	picker.hide()

func _input(e):
	if player and e is InputEventScreenTouch and e.pressed and btn.next.has_point(e.position):
		picker.visible = not picker.visible
		move = Vector2.ZERO
		fire_id = -1
		return
	if picker and picker.visible:
		return
	super(e)

func _physics_process(dt):
	super(dt)
	if player:
		hud.get_node("stat").text = "CAN %d   %s  %s   SKOR %d" % [hp, GUNS[gi][0], "" if gi == 0 else str(mags[gi]), kills]

# ---------- Fluent menu ----------
func show_page(i):
	for k in pages.size():
		pages[k].visible = k == i
		var s = style(Color(1,1,1,0.09 if k == i else 0.0), 6)
		s.set_border_width_all(0)
		s.border_width_left = 4 if k == i else 0
		s.border_color = Color("60cdff")
		tabs[k].add_theme_stylebox_override("normal", s)
	pages[i].modulate.a = 0
	pages[i].create_tween().tween_property(pages[i], "modulate:a", 1.0, 0.2)

func build_menu():
	menu_cam = Camera3D.new()
	add_child(menu_cam)
	menu_cam.make_current()
	menu = Control.new()
	ui.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var size = Vector2(1060,640)
	var win = ColorRect.new()
	win.size = size
	win.position = (get_viewport().get_visible_rect().size - size) / 2
	var sh = Shader.new()
	sh.code = "shader_type canvas_item; uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap; uniform vec2 size; void fragment(){ vec3 c = textureLod(screen, SCREEN_UV, 4.5).rgb; float n = fract(sin(dot(FRAGCOORD.xy, vec2(12.9,78.2)))*43758.5); c = mix(c, vec3(0.11,0.12,0.14), 0.76) + n*0.025; vec2 q = abs(UV*size - size*0.5) - size*0.5 + 18.0; COLOR = vec4(c, 1.0 - smoothstep(-1.0, 1.0, length(max(q, 0.0)) - 18.0)); }"
	var sm = ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("size", size)
	win.material = sm
	menu.add_child(win)
	var nav = VBoxContainer.new()
	nav.position = Vector2(20,24)
	nav.size = Vector2(250,590)
	nav.add_theme_constant_override("separation", 6)
	win.add_child(nav)
	label("POLY FPS", 34, nav)
	label("1v1 peer to peer", 18, nav, Color(1,1,1,0.55))
	var names = ["Oyna", "Çok oyunculu", "Ayarlar"]
	for i in 3:
		var tab = button(names[i], nav, func(): show_page(i))
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tabs.append(tab)
		var page = VBoxContainer.new()
		page.position = Vector2(310,30)
		page.size = Vector2(720,580)
		page.add_theme_constant_override("separation", 14)
		win.add_child(page)
		pages.append(page)
		label(names[i], 40, page)
	label("Antrenman: haritada hareketli hedefe karşı", 22, pages[0], Color(1,1,1,0.7))
	var play = button("Antrenmanı başlat", pages[0], func(): start(false))
	play.add_theme_stylebox_override("normal", style(ACCENT, 6))
	play.custom_minimum_size.y = 90
	var r = row(pages[1])
	button("Oda kur", r, func(): net(true)).add_theme_stylebox_override("normal", style(ACCENT, 6))
	button("Katıl", r, func(): net(false))
	box = TextEdit.new()
	box.custom_minimum_size.y = 200
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.placeholder_text = "Bağlantı kodu"
	box.add_theme_stylebox_override("normal", style(Color(0,0,0,0.3), 6))
	pages[1].add_child(box)
	r = row(pages[1])
	button("Yapıştır", r, func(): box.text = DisplayServer.clipboard_get())
	button("Kodu uygula", r, apply_code)
	info = label("Oda kur veya katıl", 22, pages[1], Color("60cdff"))
	var g = CheckButton.new()
	g.text = "Jiroskop"
	g.button_pressed = gyro
	g.toggled.connect(func(on): gyro = on)
	pages[2].add_child(g)
	var inv = CheckButton.new()
	inv.text = "Jiroskop yönünü çevir"
	inv.toggled.connect(func(on): gyro_dir = -1.0 if on else 1.0)
	pages[2].add_child(inv)
	for c in [g, inv]:
		c.add_theme_font_size_override("font_size", 26)
		c.custom_minimum_size.y = 64
	label("Jiroskop hassasiyeti", 24, pages[2])
	var sl = HSlider.new()
	sl.min_value = 0.5
	sl.max_value = 4.0
	sl.step = 0.1
	sl.value = sens
	sl.custom_minimum_size.y = 44
	sl.add_theme_stylebox_override("grabber_area", style(ACCENT, 4))
	sl.value_changed.connect(func(x): sens = x)
	pages[2].add_child(sl)
	show_page(0)
	win.modulate.a = 0
	win.create_tween().tween_property(win, "modulate:a", 1.0, 0.35)
