extends CharacterBody3D

signal objective_reached(bot_name: String)

var bot_name := "Courier"
var route_points: Array[Vector3] = []
var objective_waypoints: Array[int] = []
var route_index := 0
var walk_speed := 2.6
var wait_timer := 0.0
var gravity_strength := 18.0
var bob_phase := 0.0
var body_mesh: MeshInstance3D
var head_mesh: MeshInstance3D
var accent_color := Color("55c6d9")
var rng := RandomNumberGenerator.new()

func configure(display_name: String, tint: Color, route: Array, objective_indices: Array, speed := 2.6) -> void:
	bot_name = display_name
	accent_color = tint
	route_points.clear()
	for point in route:
		if typeof(point) == TYPE_VECTOR3:
			route_points.append(point)
	objective_waypoints.clear()
	for index in objective_indices:
		objective_waypoints.append(int(index))
	walk_speed = speed
	rng.randomize()
	if route_points.is_empty():
		set_physics_process(false)
		return

	collision_layer = 2
	collision_mask = 3
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(48.0)

	var body_collision = CollisionShape3D.new()
	var capsule = CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.45
	body_collision.shape = capsule
	body_collision.position.y = 0.73
	add_child(body_collision)

	var body_material = StandardMaterial3D.new()
	body_material.albedo_color = accent_color
	body_material.roughness = 0.72
	var body_capsule = CapsuleMesh.new()
	body_capsule.radius = 0.28
	body_capsule.height = 1.0
	body_mesh = MeshInstance3D.new()
	body_mesh.mesh = body_capsule
	body_mesh.material_override = body_material
	body_mesh.position.y = 0.78
	add_child(body_mesh)

	var head_material = StandardMaterial3D.new()
	head_material.albedo_color = Color("d4e0e6")
	head_material.metallic = 0.18
	var head_sphere = SphereMesh.new()
	head_sphere.radius = 0.2
	head_sphere.height = 0.4
	head_mesh = MeshInstance3D.new()
	head_mesh.mesh = head_sphere
	head_mesh.material_override = head_material
	head_mesh.position = Vector3(0.0, 1.48, 0.0)
	add_child(head_mesh)

	var visor_material = StandardMaterial3D.new()
	visor_material.albedo_color = Color("152b37")
	visor_material.emission_enabled = true
	visor_material.emission = accent_color
	visor_material.emission_energy_multiplier = 0.65
	var visor = BoxMesh.new()
	visor.size = Vector3(0.24, 0.055, 0.06)
	var visor_node = MeshInstance3D.new()
	visor_node.mesh = visor
	visor_node.material_override = visor_material
	visor_node.position = Vector3(0.0, 1.49, -0.17)
	add_child(visor_node)

	var pack_material = StandardMaterial3D.new()
	pack_material.albedo_color = Color("25313b")
	var pack_mesh = BoxMesh.new()
	pack_mesh.size = Vector3(0.36, 0.42, 0.17)
	var pack = MeshInstance3D.new()
	pack.mesh = pack_mesh
	pack.material_override = pack_material
	pack.position = Vector3(0.0, 0.91, 0.25)
	add_child(pack)

	position = route_points[0] + Vector3(0.0, 0.08, 0.0)
	route_index = 1 if route_points.size() > 1 else 0
	set_physics_process(true)

func _has_obstacle(direction: Vector3, distance := 1.15) -> bool:
	var origin = global_position + Vector3(0.0, 0.72, 0.0)
	var query = PhysicsRayQueryParameters3D.create(origin, origin + direction * distance)
	query.exclude = [get_rid()]
	query.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _choose_direction(direction: Vector3) -> Vector3:
	if not _has_obstacle(direction):
		return direction

	var left = Vector3(-direction.z, 0.0, direction.x).normalized()
	var right = -left
	var left_blocked = _has_obstacle(left, 0.9)
	var right_blocked = _has_obstacle(right, 0.9)

	if not left_blocked and right_blocked:
		return left
	if not right_blocked and left_blocked:
		return right
	if not left_blocked and not right_blocked:
		return left if rng.randf() > 0.5 else right

	return -direction

func _physics_process(delta: float) -> void:
	if route_points.is_empty():
		return

	if not is_on_floor():
		velocity.y -= gravity_strength * delta
	else:
		velocity.y = -0.35

	if wait_timer > 0.0:
		wait_timer = maxf(wait_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, 9.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 9.0 * delta)
		move_and_slide()
		return

	var destination = route_points[route_index]
	var offset = destination - global_position
	offset.y = 0.0
	var distance = offset.length()

	if distance < 0.85:
		if objective_waypoints.has(route_index):
			objective_reached.emit(bot_name)
			wait_timer = rng.randf_range(1.8, 2.8)
		else:
			wait_timer = rng.randf_range(0.35, 0.9)
		route_index = (route_index + 1) % route_points.size()
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		move_and_slide()
		return

	var desired = _choose_direction(offset.normalized())
	var target_velocity = desired * walk_speed
	var horizontal = Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(target_velocity, 8.5 * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()

	if horizontal.length() > 0.12:
		var target_yaw = atan2(-desired.x, -desired.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 5.5, 1.0))
		bob_phase += delta * horizontal.length() * 2.6
		if body_mesh:
			body_mesh.position.y = 0.78 + absf(sin(bob_phase)) * 0.035
		if head_mesh:
			head_mesh.position.y = 1.48 + absf(sin(bob_phase)) * 0.025
