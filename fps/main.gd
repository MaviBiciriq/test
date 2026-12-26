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
var cam: Camera3D
var gun: Node3D
var enemy: StaticBody3D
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
		info.text = "Bir baglanti zaten hazirlaniyor"
		return

	cands.clear()
	var rtc = WebRTCMultiplayerPeer.new()
	var peer_error = rtc.create_server() if host else rtc.create_client(2)
	if peer_error != OK:
		info.text = "Multiplayer baslatilamadi: %s" % error_string(peer_error)
		return

	var peer = WebRTCPeerConnection.new()
	var init_error = peer.initialize({"iceServers":[{"urls":["stun:stun.l.google.com:19302"]}]})
	if init_error != OK:
		peer.close()
		info.text = "WebRTC baslatilamadi: %s" % error_string(init_error)
		return

	var add_error = rtc.add_peer(peer, 2 if host else 1)
	if add_error != OK:
		peer.close()
		info.text = "WebRTC eslestirmesi basarisiz: %s" % error_string(add_error)
		return

	conn = peer
	conn.ice_candidate_created.connect(func(m, i, n): cands.append([m, i, n]))
	conn.session_description_created.connect(on_desc)
	multiplayer.multiplayer_peer = rtc

	if host:
		info.text = "Baglanti kodu hazirlaniyor..."
		var offer_error = conn.create_offer()
		if offer_error != OK:
			info.text = "Teklif olusturulamadi: %s" % error_string(offer_error)
	else:
		info.text = "Kurucunun kodunu yapistir, sonra uygula"

func on_desc(type, sdp):
	var active_conn = conn
	if active_conn == null:
		return

	var local_error = active_conn.set_local_description(type, sdp)
	if local_error != OK:
		info.text = "Yerel baglanti aciklamasi ayarlanamadi: %s" % error_string(local_error)
		return

	# Sabit 4 saniye beklemek yerine ICE adaylarinin tamamlanmasini bekle.
	var elapsed = 0.0
	while active_conn == conn and elapsed < 8.0:
		if active_conn.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE:
			break
		await get_tree().create_timer(0.1).timeout
		elapsed += 0.1

	if active_conn != conn:
		return

	var gathering_complete = active_conn.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE
	var raw = JSON.stringify({"t":type,"s":sdp,"c":cands}).to_utf8_buffer()
	box.text = Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
	DisplayServer.clipboard_set(box.text)
	info.text = "Kod kopyalandi" if gathering_complete else "ICE bekleme siniri doldu; bulunan adaylarla kod kopyalandi"

func apply_code():
	if conn == null:
		info.text = "Once Oda kur veya Katil"
		return

	var encoded = box.text.strip_edges()
	if encoded.is_empty() or encoded.length() > 131072:
		info.text = "Baglanti kodu bos veya cok uzun"
		return

	var compressed = Marshalls.base64_to_raw(encoded)
	if compressed.is_empty():
		info.text = "Baglanti kodu cozumlenemedi"
		return

	# Sikistirilmis verinin bellek tuketimini sinirla.
	var decoded = compressed.decompress_dynamic(1048576, FileAccess.COMPRESSION_GZIP)
	if decoded.is_empty():
		info.text = "Baglanti kodu bozuk veya desteklenmeyen formatta"
		return

	var parser = JSON.new()
	var parse_error = parser.parse(decoded.get_string_from_utf8())
	if parse_error != OK or typeof(parser.data) != TYPE_DICTIONARY:
		info.text = "Baglanti kodundaki JSON gecersiz"
		return

	var data = parser.data
	var description_type = str(data.get("t", ""))
	var sdp = str(data.get("s", ""))
	var ice = data.get("c", [])

	if (description_type != "offer" and description_type != "answer") or sdp.is_empty() or sdp.length() > 65536:
		info.text = "Baglanti aciklamasi gecersiz"
		return
	if typeof(ice) != TYPE_ARRAY or ice.size() > 128:
		info.text = "ICE aday listesi gecersiz"
		return

	var remote_error = conn.set_remote_description(description_type, sdp)
	if remote_error != OK:
		info.text = "Uzak baglanti aciklamasi reddedildi: %s" % error_string(remote_error)
		return

	for candidate in ice:
		if typeof(candidate) != TYPE_ARRAY or candidate.size() != 3:
			continue
		if typeof(candidate[0]) != TYPE_STRING or typeof(candidate[1]) != TYPE_INT or typeof(candidate[2]) != TYPE_STRING:
			continue
		if candidate[0].is_empty() or candidate[1] < 0 or candidate[2].is_empty():
			continue
		conn.add_ice_candidate(candidate[0], candidate[1], candidate[2])

	info.text = "Baglaniyor..."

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
	menu.hide()
	player = CharacterBody3D.new()
	capsule(player)
	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = 75
	player.add_child(cam)
	add_child(player)
	respawn()
	cam.make_current()
	enemy = StaticBody3D.new()
	capsule(enemy)
	mesh(Vector3(0.7,1.2,0.4), Vector3(0,0.7,0), Color("c0392b"), enemy)
	mesh(Vector3(0.4,0.4,0.4), Vector3(0,1.55,0), Color("f1c27d"), enemy)
	add_child(enemy)
	enemy.position = Vector3(0,0,0) if not online else spawn_point()
	enemy.set_meta("online", online)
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
	if enemy:
		enemy.position = pos
		enemy.rotation.y = yaw

func respawn():
	hp = 100
	player.position = spawn_point()
	player.rotation.y = 0.0 if player.position.z > 0 else PI

func look(x, y):
	player.rotation.y += x
	cam.rotation.x = clamp(cam.rotation.x + y, -1.4, 1.4)

func clear_touch_state():
	move_id = -1
	look_id = -1
	fire_id = -1
	move = Vector2.ZERO

func _input(e):
	if not player:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if btn.fire.has_point(e.position):
				fire_id = e.index
				shoot()
			elif btn.jump.has_point(e.position):
				if player.is_on_floor():
					player.velocity.y = 5.0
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
			move = ((e.position - origin) / 100.0).limit_length(1.0)
		elif e.index == look_id or e.index == fire_id:
			look(-e.relative.x * 0.004, -e.relative.y * 0.004)

func _physics_process(dt):
	if not player:
		return
	cool -= dt
	if gyro:
		var g = Input.get_gyroscope()
		look(g.x * dt * gyro_dir, -g.y * dt * gyro_dir)
	if fire_id >= 0 and W[wi][5]:
		shoot()
	var dir = player.basis * Vector3(move.x, 0, move.y)
	player.velocity.x = dir.x * 7.0
	player.velocity.z = dir.z * 7.0
	player.velocity.y -= 14.0 * dt
	player.move_and_slide()
	bob += dt * 10.0 * move.length()
	gun.position.x = 0.25 + sin(bob) * 0.012
	gun.position.z = lerp(gun.position.z, -0.4, dt * 12.0)
	hud.get_node("stat").text = "CAN %d   %s  %s   SKOR %d" % [hp, W[wi][0], "" if wi == 0 else str(ammo[wi]), kills]
	if enemy.get_meta("online") and multiplayer.get_peers().size() > 0:
		state.rpc(player.position, player.rotation.y)
