extends "res://art.gd"

# 25x25 izgara, hucre 4m. Duvar blogundan acilan alanlar [x,z,en,boy]
const OPEN = [
	[8,19,9,5], [9,1,7,5], [1,1,7,7], [17,1,7,7], [8,2,1,3], [16,2,1,3],
	[11,6,3,13], [3,20,5,3], [17,20,5,3], [2,8,3,15], [20,8,3,15],
	[5,10,6,2], [14,10,6,2], [17,8,2,2], [6,8,2,2]]
const CRATES = [[2,2,2],[3,2,1],[6,5,2],[22,2,2],[18,5,1],[22,6,1],[11,3,1],
	[13,13,1],[20,13,2],[4,16,1],[9,22,2],[16,20,1],[5,10,1]]
const WALL = Color("b8946a")
const TRIM = Color("7d613f")
const WOOD = Color("7a5a3a")

func cell(x, z, y = 0.0):
	return Vector3((x - 12) * 4, y, (z - 12) * 4)

func is_open(x, z):
	for r in OPEN:
		if x >= r[0] and x < r[0] + r[2] and z >= r[1] and z < r[1] + r[3]:
			return true
	return false

func build_map():
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 32, 0)
	sun.light_color = Color("fff0d0")
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	add_child(sun)
	var sm = ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("4a8fd6")
	sm.sky_horizon_color = Color("e9d3a6")
	sm.ground_horizon_color = Color("e9d3a6")
	var e = Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sm
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("7d766c")
	var we = WorldEnvironment.new()
	we.environment = e
	add_child(we)
	solid(Vector3(100,1,100), Vector3(0,-0.5,0), Color("b39566"))
	for z in 25:
		var x = 0
		while x < 25:
			if is_open(x, z):
				x += 1
				continue
			var s = x
			while x < 25 and not is_open(x, z):
				x += 1
			var mid = (cell(s, z) + cell(x - 1, z)) / 2
			var h = 7.0 + (z % 3) * 0.6
			var w = (x - s) * 4.0
			solid(Vector3(w, h, 4), mid + Vector3(0, h / 2, 0), WALL)
			mesh(Vector3(w + 0.3, 0.4, 4.3), mid + Vector3(0, h, 0), TRIM, self)
			mesh(Vector3(w + 0.12, 1.1, 4.12), mid + Vector3(0, 0.55, 0), TRIM, self)
	# duvarlarda pencereler
	for x in 25:
		for z in 25:
			if not is_open(x, z) or (x * 7 + z * 3) % 4 != 0:
				continue
			for d in [-1, 1]:
				if not is_open(x + d, z):
					var p = cell(x, z) + Vector3(1.95 * d, 3.8, 0)
					mesh(Vector3(0.12,1.6,1.3), p, Color("3a4a55"), self)
					mesh(Vector3(0.35,0.15,1.7), p + Vector3(0,-0.9,0), TRIM, self)
					mesh(Vector3(0.3,0.2,1.7), p + Vector3(0,0.9,0), WOOD, self)
	for c in CRATES:
		var p = cell(c[0], c[1])
		solid(Vector3(2,2,2), p + Vector3(0,1,0), WOOD)
		if c[2] > 1:
			solid(Vector3(1.6,1.6,1.6), p + Vector3(0.2,2.8,0), WOOD)
	# kapilar: ortasi acik iki kanat + ust kemer
	for d in [[21,16], [12,8], [3,19]]:
		var p = cell(d[0], d[1])
		for s in [-1, 1]:
			solid(Vector3(4,4.2,0.6), p + Vector3(4*s,2.1,0), WOOD)
		solid(Vector3(12,1.4,1.2), p + Vector3(0,4.9,0), TRIM)
	# sol tunel catisi
	solid(Vector3(12,0.6,20), cell(3,14,5.3), TRIM)
	for i in [[4,4,"B"], [20,4,"A"]]:
		var p = cell(i[0], i[1])
		solid(Vector3(10,0.7,8), p + Vector3(0,0.35,0), Color("a08a68"))
		mesh(Vector3(9,0.04,7), p + Vector3(0,0.72,0), Color("8f3f2b"), self)
		var l = Label3D.new()
		l.text = i[2]
		l.font_size = 600
		l.modulate = Color("d83b01")
		l.position = p + Vector3(0,5,0)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(l)

func spawn_point():
	if randf() < 0.5:
		return Vector3(randf_range(-8,8), 0.1, randf_range(36,42))
	return Vector3(randf_range(-10,10), 0.1, randf_range(-40,-33))

func _physics_process(dt):
	super(dt)
	if player and enemy != null and not enemy.get_meta("online"):
		enemy.position = Vector3(sin(spin) * 4, 0, 14)
		enemy.rotation.y = PI
