extends Node3D

# ad, hasar, atis araligi, sarjor, dolum, otomatik, tepme, namlu boyu
const W = [
	["Bicak",55,0.5,0,0.0,false,0.0,0.3],
	["Glock",22,0.15,20,1.6,false,0.012,0.3],
	["Deagle",55,0.35,7,2.0,false,0.05,0.4],
	["MP5",24,0.08,30,2.2,true,0.012,0.55],
	["AK-47",34,0.1,30,2.5,true,0.024,0.85],
	["M4A1",30,0.09,30,2.6,true,0.018,0.8],
	["AWP",110,1.4,5,3.2,false,0.09,1.15]]

var ui: CanvasLayer
var menu: Control
var hud: Control
var info: Label
var box: TextEdit
var conn: WebRTCPeerConnection
var cands = []
var player: CharacterBody3D
var player_collision: CollisionShape3D
var cam: Camera3D
var gun: Node3D
var is_crouching = false
var camera_target_y = 1.6
var camera_fov = 75.0
var jump_buffer_timer = 0.0
var coyote_timer = 0.0
var was_on_floor = false
var landing_offset = 0.0
var touch_sensitivity = 1.0
var joystick_radius = 100.0
var invert_touch_y = false
var enemy: StaticBody3D
var online_match = false
var wi = 4
var ammo = []
var hp = 100
var kills = 0
var cool = 0.0
var reloading = false
var gyro = true
var gyro_dir = 1.0
var move_id = -1
var look_id = -1
var fire_id = -1
var origin = Vector2.ZERO
var move = Vector2.ZERO
var btn = {}
var bob = 0.0

func _ready():
	for w in W:
		ammo.append(w[3])
	build_map()
	ui = CanvasLayer.new()
	add_child(ui)
	build_menu()
	multiplayer.peer_connected.connect(func(_id): start(true))
	multiplayer.peer_disconnected.connect(func(_id): info.text = "Rakip ayrildi")

func mat(c):
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	return m

func mesh(size, pos, c, parent):
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat(c)
	mi.position = pos
	parent.add_child(mi)
	return mi

func solid(size, pos, c):
	var body = StaticBody3D.new()
	var cs = CollisionShape3D.new()
	var s = BoxShape3D.new()
	s.size = size
	cs.shape = s
	body.add_child(cs)
	mesh(size, Vector3.ZERO, c, body)
	body.position = pos
	add_child(body)

func build_map():
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var we = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("8fc4e8")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("9098a8")
	we.environment = e
	add_child(we)
	var sand = Color("c9a66b")
	var wall = Color("a9784f")
	solid(Vector3(100,1,100), Vector3(0,-0.5,0), sand)
	for s in [-1, 1]:
		solid(Vector3(100,8,1), Vector3(0,4,50*s), wall)
		solid(Vector3(1,8,100), Vector3(50*s,4,0), wall)
		# koridor duvarlari, arada gecitler
		for z in [-30, 0, 30]:
			solid(Vector3(2,5,18), Vector3(18*s,2.5,z), wall)
		solid(Vector3(12,5,2), Vector3(34*s,2.5,15*s), wall)
		solid(Vector3(10,4,2), Vector3(0,2,20*s), Color("8d9aa5"))
	var r = RandomNumberGenerator.new()
	r.seed = 7
	for i in 45:
		var h = r.randf_range(1.0, 2.6)
		solid(Vector3(2,h,2), Vector3(r.randf_range(-45,45), h/2, r.randf_range(-38,38)), Color("7a5a3a"))

func style(c, radius = 14):
	var s = StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(14)
	s.border_color = Color(1,1,1,0.15)
	s.set_border_width_all(1)
	return s

func button(text, parent, fn):
	var b = Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_stylebox_override("normal", style(Color(1,1,1,0.08), 8))
	b.add_theme_stylebox_override("hover", style(Color(1,1,1,0.14), 8))
	b.add_theme_stylebox_override("pressed", style(Color("0078d4"), 8))
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func build_menu():
	menu = PanelContainer.new()
	menu.add_theme_stylebox_override("panel", style(Color(0.12,0.12,0.14,0.92)))
	ui.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	menu.add_child(v)
	info = Label.new()
	info.text = "POLY FPS"
	info.add_theme_font_size_override("font_size", 30)
	v.add_child(info)
	var row = HBoxContainer.new()
	v.add_child(row)
	button("Antrenman", row, func(): start(false))
	button("Oda kur", row, func(): net(true))
	button("Katil", row, func(): net(false))
	button("Yapistir", row, func(): box.text = DisplayServer.clipboard_get())
	button("Kodu uygula", row, apply_code)
	button("Jiroskop ters", row, func(): gyro_dir *= -1)
	box = TextEdit.new()
	box.custom_minimum_size.y = 260
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(box)
	menu.modulate.a = 0
	create_tween().tween_property(menu, "modulate:a", 1.0, 0.4)

func net(host):
	if conn:
		return
	var rtc = WebRTCMultiplayerPeer.new()
	if host:
		rtc.create_server()
	else:
		rtc.create_client(2)
	conn = WebRTCPeerConnection.new()
	var err = conn.initialize({"iceServers":[{"urls":["stun:stun.l.google.com:19302"]}]})
	if err != OK:
		info.text = "WebRTC baslatilamadi"
		return
	conn.ice_candidate_created.connect(func(m, i, n): cands.append([m, i, n]))
	conn.session_description_created.connect(on_desc)
	rtc.add_peer(conn, 2 if host else 1)
	multiplayer.multiplayer_peer = rtc
	if host:
		info.text = "Kod hazirlaniyor..."
		conn.create_offer()
	else:
		info.text = "Kurucunun kodunu yapistir, sonra uygula"

func on_desc(type, sdp):
	conn.set_local_description(type, sdp)
	await get_tree().create_timer(4.0).timeout
	var raw = JSON.stringify({"t":type,"s":sdp,"c":cands}).to_utf8_buffer()
	box.text = Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
	DisplayServer.clipboard_set(box.text)
	info.text = "Kod kopyalandi, arkadasina gonder"

func apply_code():
	if not conn:
		info.text = "Once Oda kur veya Katil"
		return
	var raw = Marshalls.base64_to_raw(box.text.strip_edges())
	var d = JSON.parse_string(raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	if d == null:
		info.text = "Kod hatali"
		return
	conn.set_remote_description(d.t, d.s)
	for c in d.c:
		conn.add_ice_candidate(c[0], int(c[1]), c[2])
	info.text = "Baglaniliyor..."

func capsule(body):
	var cs = CollisionShape3D.new()
	var s = CapsuleShape3D.new()
	s.radius = 0.4
	s.height = 1.8
	cs.shape = s
	cs.position.y = 0.9
	body.add_child(cs)

func spawn_point():
	return Vector3(randf_range(-40,40), 0.1, [-44, 44].pick_random())

func start(online):
	if player:
		return
	online_match = online
	menu.hide()
	player = CharacterBody3D.new()
	player.collision_mask = 3
	capsule(player)
	player_collision = player.get_node("CollisionShape3D") as CollisionShape3D
	is_crouching = false
	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = camera_fov
	player.add_child(cam)
	add_child(player)
	respawn()
	cam.make_current()
	enemy = null
	if online:
		enemy = StaticBody3D.new()
		capsule(enemy)
		mesh(Vector3(0.7,1.2,0.4), Vector3(0,0.7,0), Color("c0392b"), enemy)
		mesh(Vector3(0.4,0.4,0.4), Vector3(0,1.55,0), Color("f1c27d"), enemy)
		add_child(enemy)
		enemy.position = spawn_point()
		enemy.set_meta("online", true)
		enemy.set_meta("hp", 100)
	build_hud()
	equip(4)

func build_hud():
	hud = Control.new()
	ui.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var size = get_viewport().get_visible_rect().size
	for d in [["ATES",Vector2(200,230),"fire"],["ZIPLA",Vector2(360,130),"jump"],["DOLDUR",Vector2(200,100),"reload"],["SILAH",Vector2(200,420),"next"],["JIRO",Vector2(200,690),"gyro"]]:
		var p = Panel.new()
		p.add_theme_stylebox_override("panel", style(Color(0,0,0,0.35), 60))
		p.position = size - d[1]
		p.size = Vector2(140,90)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(p)
		var l = Label.new()
		l.text = d[0]
		l.position = Vector2(30,30)
		p.add_child(l)
		btn[d[2]] = p.get_rect()
	var cross = Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 32)
	cross.position = size / 2 - Vector2(9,22)
	hud.add_child(cross)
	var s = Label.new()
	s.name = "stat"
	s.position = Vector2(30,20)
	s.add_theme_font_size_override("font_size", 28)
	hud.add_child(s)

func equip(i):
	wi = i
	reloading = false
	if gun:
		gun.queue_free()
	gun = Node3D.new()
	cam.add_child(gun)
	var n = W[i][7]
	var dark = Color("2b2b2e")
	if i == 0:
		mesh(Vector3(0.02,0.07,n), Vector3(0,0,-0.15), Color("c8ced6"), gun)
	else:
		mesh(Vector3(0.07,0.11,n), Vector3(0,0,-n/2), dark, gun)
		mesh(Vector3(0.05,0.18,0.08), Vector3(0,-0.12,-0.05), Color("6b4a2b") if i == 4 else dark, gun)
		if n > 0.5:
			mesh(Vector3(0.05,0.22,0.09), Vector3(0,-0.14,-n*0.5), dark, gun)
		if i == 6:
			mesh(Vector3(0.07,0.07,0.35), Vector3(0,0.11,-0.4), Color("3d5a3d"), gun)
	gun.position = Vector3(0.25,-0.6,-0.4)
	gun.create_tween().tween_property(gun, "position:y", -0.25, 0.25).set_trans(Tween.TRANS_BACK)
	cool = 0.3

func reload():
	var i = wi
	if reloading or i == 0 or ammo[i] == W[i][3]:
		return
	reloading = true
	var g = gun
	var t = g.create_tween()
	t.tween_property(g, "rotation:x", -0.9, W[i][4] * 0.3)
	t.tween_interval(W[i][4] * 0.4)
	t.tween_property(g, "rotation:x", 0.0, W[i][4] * 0.3)
	await t.finished
	if g == gun:
		ammo[i] = W[i][3]
		reloading = false

func shoot():
	if cool > 0 or reloading:
		return
	if wi > 0 and ammo[wi] <= 0:
		reload()
		return
	var w = W[wi]
	cool = w[2]
	var from = cam.global_position
	var to = from - cam.global_basis.z * (2.5 if wi == 0 else 200.0)
	var q = PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [player.get_rid()]
	var hit = get_world_3d().direct_space_state.intersect_ray(q)
	if wi > 0:
		ammo[wi] -= 1
		cam.rotation.x = clamp(cam.rotation.x + w[6], -1.4, 1.4)
		var flash = mesh(Vector3(0.1,0.1,0.1), Vector3(0,0,-w[7]-0.05), Color("ffd54a"), gun)
		get_tree().create_timer(0.05).timeout.connect(flash.queue_free)
	gun.position.z = -0.3 if wi > 0 else -0.7
	if hit and hit.collider == enemy:
		if enemy.get_meta("online"):
			damage.rpc(w[1])
		else:
			enemy.set_meta("hp", enemy.get_meta("hp") - w[1])
			if enemy.get_meta("hp") <= 0:
				kills += 1
				enemy.set_meta("hp", 100)
				enemy.position = Vector3(randf_range(-15,15), 0, randf_range(-15,15))

@rpc("any_peer")
func damage(amount):
	if hp <= 0:
		return
	hp -= amount
	if hp <= 0:
		scored.rpc()
		respawn()

@rpc("any_peer")
func scored():
	kills += 1

@rpc("any_peer", "unreliable_ordered")
func state(pos, yaw):
	if enemy != null:
		enemy.position = pos
		enemy.rotation.y = yaw

func respawn():
	hp = 100
	player.position = spawn_point()
	player.rotation.y = 0.0 if player.position.z > 0 else PI

func look(x, y):
	player.rotation.y += x
	cam.rotation.x = clamp(cam.rotation.x + y, -1.4, 1.4)

func _input(e):
	if not player:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if btn.fire.has_point(e.position):
				fire_id = e.index
				shoot()
			elif btn.jump.has_point(e.position):
				jump_buffer_timer = 0.14
			elif btn.reload.has_point(e.position):
				reload()
			elif btn.next.has_point(e.position):
				equip((wi + 1) % W.size())
			elif btn.gyro.has_point(e.position):
				gyro = not gyro
			elif e.position.x < get_viewport().get_visible_rect().size.x / 2:
				move_id = e.index
				origin = e.position
			else:
				look_id = e.index
		else:
			if e.index == move_id:
				move_id = -1
				move = Vector2.ZERO
			if e.index == fire_id:
				fire_id = -1
			if e.index == look_id:
				look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == move_id:
			move = ((e.position - origin) / maxf(joystick_radius, 1.0)).limit_length(1.0)
		elif e.index == look_id or e.index == fire_id:
			var look_y = -e.relative.y * 0.004 * touch_sensitivity
			if invert_touch_y:
				look_y = -look_y
			look(-e.relative.x * 0.004 * touch_sensitivity, look_y)

func _physics_process(dt):
	if not player:
		return
	cool -= dt
	if gyro:
		var g = Input.get_gyroscope()
		look(g.x * dt * gyro_dir, -g.y * dt * gyro_dir)
	if fire_id >= 0 and W[wi][5]:
		shoot()

	jump_buffer_timer = maxf(jump_buffer_timer - dt, 0.0)
	var grounded_before_move = player.is_on_floor()
	if grounded_before_move:
		coyote_timer = 0.12
	else:
		coyote_timer = maxf(coyote_timer - dt, 0.0)

	if jump_buffer_timer > 0.0 and coyote_timer > 0.0 and not is_crouching:
		player.velocity.y = 5.2
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
	elif grounded_before_move and player.velocity.y < 0.0:
		player.velocity.y = -0.5
	else:
		player.velocity.y -= 18.0 * dt

	var input_vector = Vector3(move.x, 0.0, move.y)
	if input_vector.length_squared() > 1.0:
		input_vector = input_vector.normalized()
	var wish_direction = player.global_basis * input_vector
	wish_direction.y = 0.0
	if wish_direction.length_squared() > 0.0001:
		wish_direction = wish_direction.normalized()

	var top_speed = 3.4 if is_crouching else 6.4
	var target_horizontal = wish_direction * top_speed
	var horizontal_velocity = Vector3(player.velocity.x, 0.0, player.velocity.z)
	var has_move_input = input_vector.length_squared() > 0.0025
	var acceleration = 22.0 if grounded_before_move else 7.0
	var deceleration = 19.0 if grounded_before_move else 1.8
	horizontal_velocity = horizontal_velocity.move_toward(
		target_horizontal if has_move_input else Vector3.ZERO,
		(acceleration if has_move_input else deceleration) * dt
	)
	player.velocity.x = horizontal_velocity.x
	player.velocity.z = horizontal_velocity.z

	var vertical_speed_before_slide = player.velocity.y
	player.move_and_slide()
	var grounded_after_move = player.is_on_floor()
	if not was_on_floor and grounded_after_move and vertical_speed_before_slide < -1.0:
		landing_offset = minf(absf(vertical_speed_before_slide) * 0.012, 0.12)
	was_on_floor = grounded_after_move

	var horizontal_speed = Vector2(player.velocity.x, player.velocity.z).length()
	var move_amount = clampf(horizontal_speed / 6.4, 0.0, 1.0)
	if grounded_after_move and horizontal_speed > 0.12:
		bob += dt * horizontal_speed * 1.65
	var target_bob_y = absf(sin(bob * 2.0)) * 0.026 * move_amount if grounded_after_move else 0.0
	var target_bob_x = cos(bob) * 0.014 * move_amount if grounded_after_move else 0.0
	landing_offset = move_toward(landing_offset, 0.0, dt * 0.55)

	cam.position.y = lerpf(cam.position.y, camera_target_y + target_bob_y - landing_offset, minf(dt * 12.0, 1.0))
	cam.position.x = lerpf(cam.position.x, target_bob_x, minf(dt * 10.0, 1.0))
	var strafe_speed = player.velocity.dot(player.global_basis.x)
	var target_roll = clampf(-strafe_speed * 0.0035, -0.025, 0.025)
	cam.rotation.z = lerp_angle(cam.rotation.z, target_roll, minf(dt * 8.0, 1.0))

	gun.position.x = lerpf(gun.position.x, 0.25 + target_bob_x * 0.65, minf(dt * 10.0, 1.0))
	gun.position.z = lerpf(gun.position.z, -0.4, minf(dt * 12.0, 1.0))
	hud.get_node("stat").text = "CAN %d   %s  %s   SKOR %d" % [hp, W[wi][0], "" if wi == 0 else str(ammo[wi]), kills]
	if online_match and enemy != null and multiplayer.get_peers().size() > 0:
		state.rpc(player.position, player.rotation.y)
