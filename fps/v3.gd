extends "res://fix.gd"

const BOT_SCRIPT = preload("res://ai_bot.gd")
const PRICE = [0,200,700,1500,2700,3100,4750,200,2350,1200,2050,3300,1050,2000,1700,5200]
const CATS = {"Tabanca":[1,7,2], "SMG":[3,9,8], "Tüfek":[10,4,5,11], "Nişancı":[14,6], "Ağır":[12,13,15]}

var money = 800
var owned = [0, 1]
var last_kills = 0
var shop: Control
var grid: VBoxContainer
var holder: Node3D
var title: Label
var buy_button: Button
var bars = []
var chosen = 4
var pads = {}
var stick: Control
var metals = {}
var minimap: Control
var minimap_timer = 0.0
var minimap_enabled = true
var graphics_quality = 1
var fps_limit = 60
var category_buttons: Dictionary = {}
var weapon_buttons: Dictionary = {}
var money_label: Label
var item_status: Label
var bots: Array[CharacterBody3D] = []
var relay_terminal: StaticBody3D
var relay_hold_id := -1
var relay_progress := 0.0
var relay_complete := false
var relay_panel: PanelContainer
var relay_label: Label
var relay_bar: ProgressBar
var bot_status_label: Label
var bot_status_timer := 0.0

func _ready():
	load_settings()
	super()
	apply_graphics_settings()

func load_settings():
	var config = ConfigFile.new()
	if config.load("user://settings.cfg") != OK:
		return
	graphics_quality = clampi(int(config.get_value("graphics", "quality", 1)), 0, 2)
	fps_limit = int(config.get_value("graphics", "fps_limit", 60))
	if not fps_limit in [0, 30, 60, 90, 120]:
		fps_limit = 60
	camera_fov = clampf(float(config.get_value("graphics", "camera_fov", 75.0)), 60.0, 100.0)
	minimap_enabled = bool(config.get_value("interface", "minimap", true))
	gyro = bool(config.get_value("controls", "gyro", true))
	gyro_dir = -1.0 if bool(config.get_value("controls", "gyro_inverted", false)) else 1.0
	sens = clampf(float(config.get_value("controls", "gyro_sensitivity", 1.5)), 0.5, 4.0)
	gyro_deadzone = clampf(float(config.get_value("controls", "gyro_deadzone", 0.055)), 0.02, 0.16)
	touch_sensitivity = clampf(float(config.get_value("controls", "touch_sensitivity", 1.0)), 0.5, 2.5)
	joystick_radius = clampf(float(config.get_value("controls", "joystick_radius", 100.0)), 70.0, 140.0)
	invert_touch_y = bool(config.get_value("controls", "invert_touch_y", false))

func save_settings():
	var config = ConfigFile.new()
	config.set_value("graphics", "quality", graphics_quality)
	config.set_value("graphics", "fps_limit", fps_limit)
	config.set_value("graphics", "camera_fov", camera_fov)
	config.set_value("interface", "minimap", minimap_enabled)
	config.set_value("controls", "gyro", gyro)
	config.set_value("controls", "gyro_inverted", gyro_dir < 0.0)
	config.set_value("controls", "gyro_sensitivity", sens)
	config.set_value("controls", "gyro_deadzone", gyro_deadzone)
	config.set_value("controls", "touch_sensitivity", touch_sensitivity)
	config.set_value("controls", "joystick_radius", joystick_radius)
	config.set_value("controls", "invert_touch_y", invert_touch_y)
	var save_error = config.save("user://settings.cfg")
	if save_error != OK:
		push_warning("Ayarlar kaydedilemedi: %s" % error_string(save_error))

func apply_graphics_settings():
	var viewport = get_viewport()
	match graphics_quality:
		0:
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			viewport.scaling_3d_scale = 0.75
		1:
			viewport.msaa_3d = Viewport.MSAA_2X
			viewport.scaling_3d_scale = 0.9
		_:
			viewport.msaa_3d = Viewport.MSAA_4X
			viewport.scaling_3d_scale = 1.0
	for child in get_children():
		if child is DirectionalLight3D:
			child.shadow_enabled = graphics_quality > 0
	Engine.max_fps = fps_limit
	if cam:
		cam.fov = camera_fov

func set_crouching(enabled):
	if player == null or player_collision == null or not (player_collision.shape is CapsuleShape3D):
		return
	if enabled == is_crouching:
		return

	var capsule_shape = player_collision.shape as CapsuleShape3D
	if not enabled:
		var standing_shape = capsule_shape.duplicate(true) as CapsuleShape3D
		standing_shape.height = 1.8
		var query = PhysicsShapeQueryParameters3D.new()
		query.shape = standing_shape
		query.transform = player.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0))
		query.collision_mask = player.collision_mask
		query.exclude = [player.get_rid()]
		query.collide_with_areas = false
		var overlaps = get_world_3d().direct_space_state.intersect_shape(query, 8)
		if not overlaps.is_empty():
			return
		capsule_shape.height = 1.8
		player_collision.position.y = 0.9
	else:
		capsule_shape.height = 1.05
		player_collision.position.y = 0.525

	is_crouching = enabled
	camera_target_y = 0.98 if is_crouching else 1.6
	if pads.has("crouch"):
		pads["crouch"].modulate = Color("75d6a0") if is_crouching else Color.WHITE
		pads["crouch"].queue_redraw()

func toggle_crouch():
	set_crouching(not is_crouching)

func pad_contains_point(key: String, point: Vector2) -> bool:
	var pad = pads.get(key) as Control
	if pad == null or not pad.is_visible_in_tree():
		return false
	var local_point = pad.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, pad.size).has_point(local_point)

func is_near_relay() -> bool:
	return player != null and relay_terminal != null and player.global_position.distance_to(relay_terminal.global_position) <= 3.4

func build_data_terminal():
	relay_terminal = StaticBody3D.new()
	relay_terminal.name = "DataUplink"
	relay_terminal.position = Vector3.ZERO
	relay_terminal.collision_layer = 1
	relay_terminal.collision_mask = 1

	var collision = CollisionShape3D.new()
	var box_shape = BoxShape3D.new()
	box_shape.size = Vector3(1.0, 1.45, 0.9)
	collision.shape = box_shape
	collision.position.y = 0.72
	relay_terminal.add_child(collision)

	mesh(Vector3(1.0, 0.18, 0.9), Vector3(0.0, 0.09, 0.0), Color("263747"), relay_terminal)
	mesh(Vector3(0.82, 0.95, 0.72), Vector3(0.0, 0.62, 0.0), Color("182733"), relay_terminal)
	var screen = mesh(Vector3(0.68, 0.42, 0.035), Vector3(0.0, 0.93, -0.37), Color("1c7185"), relay_terminal)
	var screen_material = StandardMaterial3D.new()
	screen_material.albedo_color = Color("17485a")
	screen_material.emission_enabled = true
	screen_material.emission = Color("36d8e5")
	screen_material.emission_energy_multiplier = 1.4
	screen_material.roughness = 0.35
	screen.material_override = screen_material
	mesh(Vector3(0.18, 0.035, 0.035), Vector3(0.0, 0.93, -0.397), Color("a6f6ee"), relay_terminal)
	add_child(relay_terminal)

func spawn_objective_bots():
	bots.clear()
	var routes = [
		{
			"name": "Courier-01",
			"color": Color("45c2d6"),
			"speed": 2.7,
			"points": [
				Vector3(-14, 0, -38), Vector3(-12, 0, -12), Vector3(-2.2, 0, -2.0),
				Vector3(12, 0, -12), Vector3(14, 0, 34), Vector3(-8, 0, 36)
			],
			"sites": [2]
		},
		{
			"name": "Courier-02",
			"color": Color("e5b45c"),
			"speed": 2.45,
			"points": [
				Vector3(14, 0, 38), Vector3(12, 0, 12), Vector3(2.2, 0, 2.0),
				Vector3(-12, 0, 12), Vector3(-14, 0, -34), Vector3(8, 0, -36)
			],
			"sites": [2]
		},
		{
			"name": "Courier-03",
			"color": Color("9d91e8"),
			"speed": 2.9,
			"points": [
				Vector3(-36, 0, 0), Vector3(-26, 0, 14), Vector3(-5, 0, 15),
				Vector3(5, 0, 15), Vector3(26, 0, 14), Vector3(36, 0, 0),
				Vector3(26, 0, -14), Vector3(5, 0, -15), Vector3(-5, 0, -15), Vector3(-26, 0, -14)
			],
			"sites": [2, 7]
		}
	]

	for route_data in routes:
		var bot = BOT_SCRIPT.new() as CharacterBody3D
		add_child(bot)
		bot.call("configure", route_data["name"], route_data["color"], route_data["points"], route_data["sites"], route_data["speed"])
		bot.connect("objective_reached", Callable(self, "_on_bot_objective_reached"))
		bots.append(bot)

	if bot_status_label:
		bot_status_label.text = "AI KURYELER: %d AKTİF" % bots.size()

func _on_bot_objective_reached(bot_name: String):
	if bot_status_label:
		bot_status_label.text = "%s  ·  VERİ NOKTASI" % bot_name
	bot_status_timer = 2.4

@rpc("any_peer", "call_local", "reliable")
func sync_relay_complete():
	if relay_complete:
		return
	relay_complete = true
	relay_progress = 1.0
	relay_hold_id = -1
	money += 500
	if relay_label:
		relay_label.text = "VERİ AKTARILDI  ·  +$500"
	if relay_bar:
		relay_bar.value = 100.0
	refresh()

func minimap_point(world_position: Vector3, map_size: Vector2) -> Vector2:
	var inner_size = map_size - Vector2(14, 14)
	var normalized_x = clampf((world_position.x + 50.0) / 100.0, 0.0, 1.0)
	var normalized_z = clampf((world_position.z + 50.0) / 100.0, 0.0, 1.0)
	return Vector2(7, 7) + Vector2(normalized_x * inner_size.x, normalized_z * inner_size.y)

func draw_minimap(canvas: Control):
	var map_size = canvas.size
	canvas.draw_rect(Rect2(Vector2.ZERO, map_size), Color(0.035, 0.045, 0.06, 0.88), true)
	var inner_origin = Vector2(7, 7)
	var inner_size = map_size - Vector2(14, 14)
	canvas.draw_rect(Rect2(inner_origin, inner_size), Color("b9aa86"), true)

	var cell_size = inner_size / 25.0
	for z in range(25):
		for x in range(25):
			if not is_open(x, z):
				var cell_rect = Rect2(inner_origin + Vector2(x, z) * cell_size, cell_size + Vector2(0.4, 0.4))
				canvas.draw_rect(cell_rect, Color("55504a"), true)

	for i in range(1, 5):
		var offset_x = inner_origin.x + inner_size.x * i / 5.0
		var offset_y = inner_origin.y + inner_size.y * i / 5.0
		canvas.draw_line(Vector2(offset_x, inner_origin.y), Vector2(offset_x, inner_origin.y + inner_size.y), Color(1, 1, 1, 0.12), 1.0)
		canvas.draw_line(Vector2(inner_origin.x, offset_y), Vector2(inner_origin.x + inner_size.x, offset_y), Color(1, 1, 1, 0.12), 1.0)

	if player:
		var player_point = minimap_point(player.global_position, map_size)
		var forward = -player.global_basis.z
		var heading = Vector2(forward.x, forward.z).normalized()
		canvas.draw_line(player_point, player_point + heading * 10.0, Color("6fe7ff"), 3.0, true)
		var side = Vector2(-heading.y, heading.x) * 4.0
		var tip = player_point + heading * 10.0
		canvas.draw_colored_polygon(PackedVector2Array([tip, player_point - heading * 4.0 + side, player_point - heading * 4.0 - side]), Color("6fe7ff"))
		canvas.draw_circle(player_point, 4.0, Color("e9fbff"))

	if enemy != null:
		var enemy_point = minimap_point(enemy.global_position, map_size)
		canvas.draw_circle(enemy_point, 4.0, Color("ff6b61"))
		canvas.draw_arc(enemy_point, 6.0, 0.0, TAU, 24, Color(1.0, 0.55, 0.45, 0.85), 1.5, true)

	for bot in bots:
		if is_instance_valid(bot):
			var bot_point = minimap_point(bot.global_position, map_size)
			canvas.draw_circle(bot_point, 3.0, Color("f3c76b"))

	if relay_terminal != null:
		var relay_point = minimap_point(relay_terminal.global_position, map_size)
		canvas.draw_rect(Rect2(relay_point - Vector2(4, 4), Vector2(8, 8)), Color("45dce8"), true)
		canvas.draw_arc(relay_point, 7.0, 0.0, TAU, 24, Color("45dce8"), 1.5, true)

	canvas.draw_rect(Rect2(Vector2.ZERO, map_size), Color(1, 1, 1, 0.72), false, 2.0)
	canvas.draw_string(ThemeDB.fallback_font, Vector2(10, 16), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

# ---------- silah modelleri ----------
func metal(size, pos, c, parent):
	if not metals.has(c):
		var m = StandardMaterial3D.new()
		m.albedo_color = Color(c)
		m.metallic = 0.55
		m.roughness = 0.35
		metals[c] = m
	var mi = mesh(size, pos, Color(c), parent)
	mi.material_override = metals[c]
	return mi

func tube(r, h, pos, c, parent):
	var mi = cyl(r, h, pos, Color(c), parent)
	metal(Vector3.ZERO, Vector3.ZERO, c, mi).queue_free()
	mi.material_override = metals[c]
	mi.rotation.x = PI / 2
	return mi

func model(i, p):
	var d = GUNS[i]
	var n = d[7]
	var body = d[10]
	var dark = "1b1c20"
	var steel = "6d727c"
	if i == 0:
		metal(Vector3(0.012,0.055,0.24), Vector3(0,0.005,-0.18), "c8ced6", p)
		metal(Vector3(0.012,0.04,0.07), Vector3(0,0.012,-0.32), "c8ced6", p).rotation.x = 0.4
		metal(Vector3(0.014,0.012,0.2), Vector3(0,0.035,-0.17), steel, p)
		metal(Vector3(0.05,0.09,0.025), Vector3(0,0,-0.05), steel, p)
		for k in 4:
			metal(Vector3(0.042,0.06,0.022), Vector3(0,0,-0.025 + k * 0.028), dark if k % 2 else "3a2c22", p)
		return
	var rifle = n > 0.45
	# govde, kapak, bosaltma deligi, kurma kolu
	metal(Vector3(0.062,0.06,n * 0.55), Vector3(0,-0.005,-n * 0.22), body, p)
	metal(Vector3(0.05,0.035,n * 0.6), Vector3(0,0.04,-n * 0.25), dark, p)
	metal(Vector3(0.004,0.022,0.07), Vector3(0.033,0.018,-n * 0.2), steel, p)
	tube(0.009, 0.045, Vector3(0.045,0.035,-n * 0.1), steel, p).rotation = Vector3(0,0,PI / 2)
	for k in 3:
		tube(0.007, 0.068, Vector3(0,-0.01,-0.02 - k * n * 0.16), steel, p).rotation = Vector3(0,0,PI / 2)
	# ray disleri
	for k in int(n * 12):
		metal(Vector3(0.03,0.008,0.014), Vector3(0,0.062,-0.02 - k * 0.035), steel, p)
	# el kundagi ve namlu
	if rifle:
		if i == 4:
			mesh(Vector3(0.07,0.065,n * 0.25), Vector3(0,-0.005,-n * 0.62), Color("7a5a3a"), p)
		else:
			metal(Vector3(0.068,0.062,n * 0.25), Vector3(0,-0.005,-n * 0.62), body, p)
		for k in 4:
			metal(Vector3(0.072,0.014,0.018), Vector3(0,0.01,-n * 0.53 - k * n * 0.05), dark, p)
	tube(0.016, n * 0.38, Vector3(0,0.012,-n * 0.86), dark, p)
	tube(0.026, 0.06, Vector3(0,0.012,-n * 1.04), steel, p)
	# arpacik ve gez
	metal(Vector3(0.012,0.06,0.018), Vector3(0,0.06,-n * 0.92), dark, p)
	for s in [-1, 1]:
		metal(Vector3(0.012,0.025,0.02), Vector3(0.016 * s,0.08,0.01), dark, p)
	# kabza, tetik, korkuluk
	metal(Vector3(0.044,0.14,0.065), Vector3(0,-0.1,0.015), dark, p).rotation.x = -0.3
	for k in 4:
		metal(Vector3(0.048,0.008,0.05), Vector3(0,-0.07 - k * 0.022,0.006 + k * 0.007), steel, p).rotation.x = -0.3
	metal(Vector3(0.012,0.04,0.012), Vector3(0,-0.055,-0.055), steel, p).rotation.x = 0.3
	metal(Vector3(0.016,0.01,0.09), Vector3(0,-0.085,-0.065), dark, p)
	metal(Vector3(0.016,0.05,0.01), Vector3(0,-0.06,-0.11), dark, p)
	# sarjor
	var z = -n * 0.36
	match d[11]:
		0: metal(Vector3(0.038,0.015,0.072), Vector3(0,-0.175,0.04), steel, p).rotation.x = -0.3
		1:
			metal(Vector3(0.04,0.18,0.075), Vector3(0,-0.12,z), dark, p)
			metal(Vector3(0.046,0.02,0.085), Vector3(0,-0.21,z), steel, p)
		2:
			for k in 4:
				metal(Vector3(0.04,0.058,0.08), Vector3(0,-0.055 - k * 0.048,z - k * k * 0.008), "8a4b25" if i == 4 else dark, p).rotation.x = k * 0.17
		3:
			mesh(Vector3(0.13,0.14,0.16), Vector3(0,-0.11,z), Color("3f5236"), p)
			for k in 6:
				metal(Vector3(0.012,0.025,0.035), Vector3(-0.04,-0.03 + k * 0.012,z - 0.05 + k * 0.016), "c9a23a", p)
		4: metal(Vector3(0.055,0.04,n * 0.55), Vector3(0,0.085,-n * 0.3), "8a6a35", p)
	# dipcik
	if d[13]:
		if i in [4,6,14,12]:
			var wood = Color("7a5a3a") if i != 6 else Color(body)
			mesh(Vector3(0.048,0.07,0.16), Vector3(0,-0.02,0.12), wood, p).rotation.x = 0.15
			mesh(Vector3(0.052,0.11,0.09), Vector3(0,-0.045,0.22), wood, p)
		else:
			tube(0.018, 0.18, Vector3(0,0.005,0.12), dark, p)
			metal(Vector3(0.02,0.018,0.15), Vector3(0,-0.055,0.14), body, p).rotation.x = -0.25
		metal(Vector3(0.054,0.12,0.02), Vector3(0,-0.035,0.27), dark, p)
	if d[12]:
		tube(0.028, 0.24, Vector3(0,0.125,-n * 0.3), dark, p)
		tube(0.042, 0.07, Vector3(0,0.125,-n * 0.3 - 0.15), dark, p)
		tube(0.036, 0.05, Vector3(0,0.125,-n * 0.3 + 0.14), dark, p)
		tube(0.037, 0.004, Vector3(0,0.125,-n * 0.3 - 0.188), "3aa0ff", p)
		for s in [-0.07, 0.07]:
			metal(Vector3(0.025,0.05,0.025), Vector3(0,0.085,-n * 0.3 + s), steel, p)
	if d[8] > 1:
		tube(0.018, n * 0.45, Vector3(0,-0.028,-n * 0.8), steel, p)
		for k in 5:
			mesh(Vector3(0.082,0.07,0.022), Vector3(0,-0.03,-n * 0.55 - k * 0.032), Color("6b4a2b"), p)

func equip(i):
	super(i)
	for c in gun.get_children():
		c.free()
	model(i, gun)
	var skin = Color("e0aa7a")
	var glove = Color("2a2c30")
	for h in ([Vector3(0.012,-0.1,0.02)] if GUNS[i][7] <= 0.45 else [Vector3(0.012,-0.1,0.02), Vector3(-0.012,-0.055,-GUNS[i][7] * 0.62)]):
		mesh(Vector3(0.075,0.06,0.09), h, glove, gun)
		for k in 3:
			mesh(Vector3(0.085,0.016,0.022), h + Vector3(0,0.015 - k * 0.022,-0.045), skin, gun)
		var left = h.z < -0.1
		var arm = mesh(Vector3(0.09,0.09,0.42), h + Vector3(-0.09 if left else 0.05,-0.1,0.22), Color("4a5a3a"), gun)
		arm.rotation = Vector3(0.4, -0.4 if left else 0.18, 0)

# ---------- ekonomi ----------
func start(online):
	if player:
		return
	super(online)
	money = 800 if online else 16000
	owned = [0, 1] if online else [0, 1, 4]
	equip(1 if online else 4)
	build_data_terminal()
	if not online:
		spawn_objective_bots()
	refresh()

func respawn():
	if shop:
		money += 600
	super()
	if is_crouching:
		set_crouching(false)

# ---------- HUD butonlari ----------
func icon(c, kind):
	var r = c.size.x / 2
	var m = c.size / 2
	var w = Color(1,1,1,0.92)
	c.draw_circle(m, r, Color(0,0.47,0.83,0.55) if kind == "fire" else Color(0.06,0.08,0.11,0.45))
	c.draw_arc(m, r - 2, 0, TAU, 64, Color(1,1,1,0.4), 3, true)
	var u = r / 50.0
	match kind:
		"fire":
			for x in [-16, 0, 16]:
				c.draw_rect(Rect2(m + Vector2(x - 5, -8) * u, Vector2(10,26) * u), w)
				c.draw_circle(m + Vector2(x,-8) * u, 5 * u, w)
		"jump":
			for y in [-8, 10]:
				c.draw_polyline([m + Vector2(-18,y + 8) * u, m + Vector2(0,y - 10) * u, m + Vector2(18,y + 8) * u], w, 6, true)
		"reload":
			c.draw_arc(m, 19 * u, 0.5, TAU - 0.5, 32, w, 5, true)
			c.draw_colored_polygon([m + Vector2(8,-10) * u, m + Vector2(28,-12) * u, m + Vector2(20,7) * u], w)
		"next":
			for s in [-1, 1]:
				c.draw_line(m + Vector2(-18,9 * s) * u, m + Vector2(18,9 * s) * u, w, 5, true)
				c.draw_polyline([m + Vector2(8 * s,0) * u, m + Vector2(19 * s,9 * s) * u, m + Vector2(8 * s,18 * s) * u], w, 5, true)
		"gyro":
			c.draw_rect(Rect2(m - Vector2(11,20) * u, Vector2(22,40) * u), w, false, 4)
			c.draw_arc(m, 30 * u, -0.6, 0.6, 12, w, 3, true)
			c.draw_arc(m, 30 * u, PI - 0.6, PI + 0.6, 12, w, 3, true)
		"buy":
			c.draw_string(ThemeDB.fallback_font, m + Vector2(-13,15) * u, "$", HORIZONTAL_ALIGNMENT_LEFT, -1, int(46 * u), Color("7ee787"))
		"crouch":
			c.draw_circle(m + Vector2(-2,-16) * u, 5 * u, w)
			c.draw_line(m + Vector2(-2,-10) * u, m + Vector2(8,1) * u, w, 4 * u, true)
			c.draw_line(m + Vector2(5,-1) * u, m + Vector2(-10,10) * u, w, 4 * u, true)
			c.draw_line(m + Vector2(6,1) * u, m + Vector2(18,11) * u, w, 4 * u, true)
			c.draw_string(ThemeDB.fallback_font, m + Vector2(-16,31) * u, "KALK" if is_crouching else "OTUR", HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * u), w)
		"relay":
			var diamond = PackedVector2Array([
				m + Vector2(0,-21) * u,
				m + Vector2(19,0) * u,
				m + Vector2(0,21) * u,
				m + Vector2(-19,0) * u
			])
			c.draw_colored_polygon(diamond, Color("45dce8"))
			c.draw_circle(m, 5 * u, Color("102b39"))
			c.draw_arc(m, 28 * u, -0.8, 0.8, 18, Color("b8faff"), 2.5, true)
			c.draw_arc(m, 28 * u, PI - 0.8, PI + 0.8, 18, Color("b8faff"), 2.5, true)

func build_hud():
	super()
	for c in hud.get_children():
		if c is Panel:
			c.queue_free()
	var vs = get_viewport().get_visible_rect().size
	var stat_label = hud.get_node_or_null("stat") as Label
	if stat_label:
		stat_label.position = Vector2(164, 18)
		stat_label.add_theme_font_size_override("font_size", 22)

	minimap = Control.new()
	minimap.position = Vector2(14, 14)
	minimap.size = Vector2(136, 136)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.visible = minimap_enabled
	minimap.draw.connect(draw_minimap.bind(minimap))
	hud.add_child(minimap)

	bot_status_label = label("AI KURYELER: 0", 13, hud, Color("f3c76b"))
	bot_status_label.position = Vector2(16, 154)

	stick = Control.new()
	stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stick.draw.connect(func():
		if move_id >= 0:
			stick.draw_circle(origin, joystick_radius, Color(1,1,1,0.1))
			stick.draw_arc(origin, joystick_radius, 0, TAU, 64, Color(1,1,1,0.35), 3, true)
			stick.draw_circle(origin + move * joystick_radius, joystick_radius * 0.42, Color(1,1,1,0.55)))
	hud.add_child(stick)
	for d in [["fire",vs - Vector2(200,230),82],["jump",vs - Vector2(80,120),56],["reload",vs - Vector2(230,75),52],["next",vs - Vector2(75,300),50],["gyro",Vector2(vs.x - 65,65),38],["buy",Vector2(vs.x - 165,65),38],["crouch",Vector2(vs.x - 265,65),38],["relay",Vector2(vs.x * 0.5,vs.y - 105),48]]:
		var p = Control.new()
		p.size = Vector2.ONE * d[2] * 2
		p.position = d[1] - p.size / 2
		p.pivot_offset = p.size / 2
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.draw.connect(icon.bind(p, d[0]))
		hud.add_child(p)
		pads[d[0]] = p
		btn[d[0]] = p.get_rect()
	build_shop(vs)

	relay_panel = PanelContainer.new()
	relay_panel.add_theme_stylebox_override("panel", style(Color("0a1924", 0.94), 12))
	relay_panel.position = Vector2((vs.x - 340.0) * 0.5, vs.y - 245.0)
	relay_panel.size = Vector2(340, 88)
	relay_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(relay_panel)
	var relay_content = VBoxContainer.new()
	relay_content.add_theme_constant_override("separation", 6)
	relay_panel.add_child(relay_content)
	relay_label = label("VERİ BAĞLANTISI  ·  BASILI TUT", 15, relay_content, Color("b8faff"))
	relay_bar = ProgressBar.new()
	relay_bar.min_value = 0
	relay_bar.max_value = 100
	relay_bar.value = 0
	relay_bar.show_percentage = false
	relay_bar.custom_minimum_size.y = 14
	relay_bar.add_theme_stylebox_override("background", style(Color("233442"), 5))
	relay_bar.add_theme_stylebox_override("fill", style(Color("45dce8"), 5))
	relay_content.add_child(relay_bar)
	relay_panel.hide()
	pads["relay"].hide()
	if bot_status_label:
		bot_status_label.text = "AI KURYELER: 0"

# ---------- satin alma menusu ----------
func build_shop(vs):
	shop = PanelContainer.new()
	shop.add_theme_stylebox_override("panel", style(Color("10151d"), 18))
	shop.size = Vector2(1140, 650)
	var shop_scale = minf(1.0, minf((vs.x - 24.0) / 1140.0, (vs.y - 24.0) / 650.0))
	shop.scale = Vector2.ONE * maxf(shop_scale, 0.35)
	shop.position = (vs - shop.size * shop.scale) / 2.0
	hud.add_child(shop)

	var root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	shop.add_child(root)

	var header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)
	var heading = VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	label("EKİPMAN DEPOSU", 28, heading, Color("f2f5f8"))
	label("LOADOUT  /  KATEGORİLER  /  ENVANTER", 13, heading, Color("8d9aaa"))
	money_label = label("$ %d" % money, 22, header, Color("8fe0b0"))
	var close_button = button("KAPAT  ✕", header, func(): shop.hide())
	close_button.custom_minimum_size = Vector2(130, 52)

	var separator = ColorRect.new()
	separator.color = Color(1, 1, 1, 0.12)
	separator.custom_minimum_size.y = 1
	root.add_child(separator)

	var body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	var left = VBoxContainer.new()
	left.custom_minimum_size.x = 190
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)
	label("KATEGORİLER", 15, left, Color("8d9aaa"))
	category_buttons.clear()
	for category in CATS:
		var category_button = button(category.to_upper(), left, show_cat.bind(category))
		category_button.custom_minimum_size.y = 62
		category_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		category_buttons[category] = category_button
	left.add_spacer(false)

	var center = VBoxContainer.new()
	center.custom_minimum_size.x = 300
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 8)
	body.add_child(center)
	label("ÜRÜN LİSTESİ", 15, center, Color("8d9aaa"))
	var list_scroll = ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(list_scroll)
	grid = VBoxContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("separation", 8)
	list_scroll.add_child(grid)

	var right = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	title = label("SEÇİM YOK", 26, right, Color("f2f5f8"))
	item_status = label("", 14, right, Color("8d9aaa"))
	var box3d = SubViewportContainer.new()
	box3d.custom_minimum_size = Vector2(360, 190)
	box3d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box3d.stretch = true
	right.add_child(box3d)
	var view = SubViewport.new()
	view.size = Vector2i(520, 260)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_2X
	box3d.add_child(view)
	var cam3 = Camera3D.new()
	cam3.position = Vector3(1.15, 0.12, 0)
	cam3.rotation = Vector3(-0.1, PI / 2, 0)
	cam3.fov = 36
	view.add_child(cam3)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 60, 0)
	sun.light_energy = 1.6
	view.add_child(sun)
	var back = DirectionalLight3D.new()
	back.rotation_degrees = Vector3(-20, -110, 0)
	back.light_energy = 0.55
	view.add_child(back)
	holder = Node3D.new()
	view.add_child(holder)

	bars.clear()
	for stat_name in ["ETKİ", "TEMPO", "KAPASİTE"]:
		label(stat_name, 13, right, Color("aeb8c5"))
		var bar = ProgressBar.new()
		bar.show_percentage = false
		bar.min_value = 0
		bar.max_value = 100
		bar.custom_minimum_size.y = 12
		bar.add_theme_stylebox_override("background", style(Color("252d38"), 4))
		bar.add_theme_stylebox_override("fill", style(ACCENT, 4))
		right.add_child(bar)
		bars.append(bar)
	buy_button = button("SEÇİM YAP", right, buy)
	buy_button.custom_minimum_size.y = 62
	show_cat("Tüfek")
	shop.hide()

func show_cat(k):
	for child in grid.get_children():
		child.queue_free()
	weapon_buttons.clear()

	for category in category_buttons:
		var active = category == k
		category_buttons[category].add_theme_stylebox_override(
			"normal",
			style(Color("164a63") if active else Color("202833"), 10)
		)
		category_buttons[category].add_theme_stylebox_override(
			"hover",
			style(Color("21617c") if active else Color("303b49"), 10)
		)

	for index in CATS[k]:
		var owned_item = index in owned
		var card_text = "%02d   %s\n%s   ·   $%d" % [
			index + 1,
			GUNS[index][0].to_upper(),
			"ENVANTERDE" if owned_item else "KİLİTLİ",
			PRICE[index]
		]
		var card = button(card_text, grid, pick.bind(index))
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.custom_minimum_size = Vector2(280, 72)
		card.add_theme_font_size_override("font_size", 16)
		card.add_theme_stylebox_override("normal", style(Color("202833"), 10))
		card.add_theme_stylebox_override("hover", style(Color("2c3a49"), 10))
		weapon_buttons[index] = card

	pick(CATS[k][0])

func pick(i):
	chosen = i
	var d = GUNS[i]
	title.text = d[0].to_upper()
	item_status.text = "ENVANTERDE" if i in owned else "KİLİTLİ  ·  SATIN ALINABİLİR"
	for index in weapon_buttons:
		var active = index == i
		weapon_buttons[index].add_theme_stylebox_override(
			"normal",
			style(Color("164a63") if active else Color("202833"), 10)
		)
	for child in holder.get_children():
		child.queue_free()
	var preview = Node3D.new()
	preview.position.z = d[7] * 0.4
	holder.add_child(preview)
	model(i, preview)
	holder.rotation.y = 0

	bars[0].value = clampf(float(d[1] * d[8]) / 120.0 * 100.0, 0.0, 100.0)
	bars[1].value = clampf((6.6 / d[2]), 0.0, 100.0)
	bars[2].value = clampf(float(d[3]), 0.0, 100.0)
	refresh()

func refresh():
	var have = chosen in owned
	buy_button.text = "KUŞAN" if have else "SATIN AL  ·  $%d" % PRICE[chosen]
	buy_button.disabled = not have and money < PRICE[chosen]
	buy_button.add_theme_stylebox_override("normal", style(ACCENT, 8))
	if money_label:
		money_label.text = "$ %d" % money
	if item_status:
		item_status.text = "ENVANTERDE" if have else ("BAKİYE YETERSİZ" if money < PRICE[chosen] else "KİLİTLİ  ·  SATIN ALINABİLİR")

func buy():
	if not chosen in owned:
		if money < PRICE[chosen]:
			return
		money -= PRICE[chosen]
		owned.append(chosen)
	mags[chosen] = GUNS[chosen][3]
	equip(chosen)
	shop.hide()

func build_menu():
	super()
	var settings_page = pages[2]
	for child_index in range(settings_page.get_child_count() - 1, 0, -1):
		settings_page.get_child(child_index).queue_free()

	var settings_scroll = ScrollContainer.new()
	settings_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	settings_page.add_child(settings_scroll)
	var settings_box = VBoxContainer.new()
	settings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_box.add_theme_constant_override("separation", 8)
	settings_scroll.add_child(settings_box)

	label("Grafik", 24, settings_box)
	var graphics_row = row(settings_box)
	label("Kalite", 18, graphics_row)
	var graphics_option = OptionButton.new()
	graphics_option.add_item("Ekonomi")
	graphics_option.add_item("Dengeli")
	graphics_option.add_item("Yüksek")
	graphics_option.select(graphics_quality)
	graphics_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphics_row.add_child(graphics_option)
	graphics_option.item_selected.connect(func(index):
		graphics_quality = index
		apply_graphics_settings()
		save_settings()
	)

	var fps_row = row(settings_box)
	label("FPS sınırı", 18, fps_row)
	var fps_option = OptionButton.new()
	var fps_values = [30, 60, 90, 120, 0]
	for value in fps_values:
		fps_option.add_item("Sınırsız" if value == 0 else "%d FPS" % value)
	fps_option.select(maxi(fps_values.find(fps_limit), 0))
	fps_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_row.add_child(fps_option)
	fps_option.item_selected.connect(func(index):
		fps_limit = fps_values[index]
		apply_graphics_settings()
		save_settings()
	)

	label("Görüş açısı", 18, settings_box)
	var fov_slider = HSlider.new()
	fov_slider.min_value = 60
	fov_slider.max_value = 100
	fov_slider.step = 1
	fov_slider.value = camera_fov
	fov_slider.custom_minimum_size.y = 34
	fov_slider.value_changed.connect(func(value):
		camera_fov = value
		if cam:
			cam.fov = camera_fov
		save_settings()
	)
	settings_box.add_child(fov_slider)

	label("Kontroller", 24, settings_box)
	var gyro_toggle = CheckButton.new()
	gyro_toggle.text = "Jiroskopu kullan"
	gyro_toggle.button_pressed = gyro
	gyro_toggle.toggled.connect(func(on):
		gyro = on
		gyro_bias = Vector3.ZERO
		gyro_filtered = Vector3.ZERO
		save_settings()
	)
	settings_box.add_child(gyro_toggle)

	var gyro_invert = CheckButton.new()
	gyro_invert.text = "Jiroskop yönünü ters çevir"
	gyro_invert.button_pressed = gyro_dir < 0.0
	gyro_invert.toggled.connect(func(on):
		gyro_dir = -1.0 if on else 1.0
		save_settings()
	)
	settings_box.add_child(gyro_invert)

	var touch_invert = CheckButton.new()
	touch_invert.text = "Dokunmatik dikey ekseni ters çevir"
	touch_invert.button_pressed = invert_touch_y
	touch_invert.toggled.connect(func(on):
		invert_touch_y = on
		save_settings()
	)
	settings_box.add_child(touch_invert)

	var map_toggle = CheckButton.new()
	map_toggle.text = "Mini haritayı göster"
	map_toggle.button_pressed = minimap_enabled
	map_toggle.toggled.connect(func(on):
		minimap_enabled = on
		if minimap != null:
			minimap.visible = on and (shop == null or not shop.visible)
		save_settings()
	)
	settings_box.add_child(map_toggle)

	label("Jiroskop hassasiyeti", 18, settings_box)
	var gyro_slider = HSlider.new()
	gyro_slider.min_value = 0.5
	gyro_slider.max_value = 4.0
	gyro_slider.step = 0.1
	gyro_slider.value = sens
	gyro_slider.custom_minimum_size.y = 34
	gyro_slider.value_changed.connect(func(value):
		sens = value
		save_settings()
	)
	settings_box.add_child(gyro_slider)

	label("Jiroskop ölü bölgesi  ·  kayma filtresi", 18, settings_box)
	var deadzone_slider = HSlider.new()
	deadzone_slider.min_value = 0.02
	deadzone_slider.max_value = 0.16
	deadzone_slider.step = 0.005
	deadzone_slider.value = gyro_deadzone
	deadzone_slider.custom_minimum_size.y = 34
	deadzone_slider.value_changed.connect(func(value):
		gyro_deadzone = value
		gyro_filtered = Vector3.ZERO
		save_settings()
	)
	settings_box.add_child(deadzone_slider)

	label("Dokunmatik bakış hassasiyeti", 18, settings_box)
	var touch_slider = HSlider.new()
	touch_slider.min_value = 0.5
	touch_slider.max_value = 2.5
	touch_slider.step = 0.1
	touch_slider.value = touch_sensitivity
	touch_slider.custom_minimum_size.y = 34
	touch_slider.value_changed.connect(func(value):
		touch_sensitivity = value
		save_settings()
	)
	settings_box.add_child(touch_slider)

	label("Hareket çubuğu boyutu", 18, settings_box)
	var stick_slider = HSlider.new()
	stick_slider.min_value = 70
	stick_slider.max_value = 140
	stick_slider.step = 5
	stick_slider.value = joystick_radius
	stick_slider.custom_minimum_size.y = 34
	stick_slider.value_changed.connect(func(value):
		joystick_radius = value
		save_settings()
	)
	settings_box.add_child(stick_slider)

func _input(e):
	if not player:
		super(e)
		return

	if e is InputEventScreenTouch:
		if not e.pressed:
			if e.index == relay_hold_id:
				relay_hold_id = -1
				return
		else:
			if shop and shop.visible:
				return

			if pads.has("relay") and pads["relay"].visible and pads["relay"].get_global_rect().has_point(e.position):
				if is_near_relay() and not relay_complete:
					relay_hold_id = e.index
				return

			for key in pads:
				if pads[key].visible and pads[key].get_global_rect().has_point(e.position):
					pads[key].scale = Vector2.ONE * 0.85
					pads[key].create_tween().tween_property(pads[key], "scale", Vector2.ONE, 0.18)

			if pad_contains_point("crouch", e.position):
				toggle_crouch()
				get_viewport().set_input_as_handled()
				return
			if pads.has("buy") and pads["buy"].get_global_rect().has_point(e.position):
				move = Vector2.ZERO
				move_id = -1
				fire_id = -1
				refresh()
				shop.show()
				return
			if pads.has("next") and pads["next"].get_global_rect().has_point(e.position):
				equip(owned[(owned.find(gi) + 1) % owned.size()])
				return

	if shop and shop.visible:
		return
	super(e)

func _physics_process(dt):
	super(dt)
	if not player:
		return
	if kills > last_kills:
		money += 1500
	last_kills = kills
	if shop.visible:
		holder.rotation.y += dt * 0.8

	var near_relay = is_near_relay()
	if relay_panel:
		relay_panel.visible = near_relay and not shop.visible
	if pads.has("relay"):
		pads["relay"].visible = near_relay and not relay_complete and not shop.visible

	if near_relay and not relay_complete and not shop.visible:
		if relay_hold_id >= 0:
			relay_progress = minf(relay_progress + dt / 3.0, 1.0)
		else:
			relay_progress = maxf(relay_progress - dt * 0.38, 0.0)
	elif relay_hold_id >= 0:
		relay_hold_id = -1
		relay_progress = maxf(relay_progress - dt * 0.55, 0.0)

	if relay_bar:
		relay_bar.value = relay_progress * 100.0
	if relay_progress >= 1.0 and not relay_complete:
		relay_hold_id = -1
		if online_match and multiplayer.get_peers().size() > 0:
			sync_relay_complete.rpc()
		else:
			sync_relay_complete()
	elif relay_label and not relay_complete:
		relay_label.text = "VERİ BAĞLANTISI  ·  BASILI TUT"

	if bot_status_timer > 0.0:
		bot_status_timer = maxf(bot_status_timer - dt, 0.0)
		if bot_status_timer == 0.0 and bot_status_label:
			bot_status_label.text = "AI KURYELER: %d AKTİF" % bots.size()

	minimap.visible = minimap_enabled and not shop.visible
	minimap_timer += dt
	if minimap_timer >= 0.12:
		minimap.queue_redraw()
		minimap_timer = 0.0
	stick.queue_redraw()
	hud.get_node("stat").text = "♥ %d    $%d    %s  %s    SKOR %d" % [hp, money, GUNS[gi][0], "" if gi == 0 else str(mags[gi]), kills]
