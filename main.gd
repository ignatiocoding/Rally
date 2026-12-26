extends Node3D
# Пробная версия: проверяем FPS, тени, картинку и управление на телефоне.

const ROAD_HALF := 5.0
var path := PackedVector2Array()
var rng := RandomNumberGenerator.new()

var car: Node3D
var body: Node3D
var front_wheels: Array[Node3D] = []
var lever: Node3D
var cam: Camera3D
var velocity := Vector3.ZERO
var yaw := 0.0
var steer := 0.0
var cockpit := false
var hud: Control

func _ready() -> void:
	rng.seed = 7
	_make_path()
	_make_environment()
	_make_ground_and_road()
	_make_trees()
	_make_barriers()
	_make_car()
	cam = Camera3D.new()
	cam.far = 900.0
	add_child(cam)
	cam.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = preload("res://hud.gd").new()
	hud.camera_pressed.connect(func(): cockpit = not cockpit)
	hud.reset_pressed.connect(_reset)
	layer.add_child(hud)
	_reset()

func _make_path() -> void:
	for i in 240:
		var a := TAU * i / 240.0
		var r := 120.0 + 28.0 * sin(a * 3.0) + 14.0 * cos(a * 5.0)
		path.append(Vector2(cos(a), sin(a)) * r)

func _reset() -> void:
	var d := path[1] - path[0]
	car.position = Vector3(path[0].x, 0.0, path[0].y)
	yaw = atan2(d.x, d.y)
	velocity = Vector3.ZERO
	car.rotation.y = yaw
	cam.position = car.position - Vector3(sin(yaw), 0, cos(yaw)) * 7.0 + Vector3(0, 3, 0)

func _material(color: Color, rough := 0.9, noise_scale := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if noise_scale > 0.0:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.03
		var tex := NoiseTexture2D.new()
		tex.noise = noise
		tex.seamless = true
		tex.width = 512
		tex.height = 512
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.65, 0.65, 0.65))
		ramp.set_color(1, Color(1.15, 1.15, 1.15))
		tex.color_ramp = ramp
		m.albedo_texture = tex
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * noise_scale
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _mesh(parent: Node, mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.position = pos
	parent.add_child(n)
	return n

func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, mat, pos)

func _make_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.38, 0.62)
	sky_mat.sky_horizon_color = Color(0.95, 0.75, 0.55)
	sky_mat.ground_horizon_color = Color(0.7, 0.6, 0.45)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.72, 0.6)
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 55, 0)
	sun.light_color = Color(1.0, 0.86, 0.66)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)

func _make_ground_and_road() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	_mesh(self, plane, _material(Color(0.27, 0.38, 0.12), 1.0, 0.04))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := path.size()
	for i in n:
		var quad: Array[Vector3] = []
		for k in [i, i + 1]:
			var p := path[k % n]
			var t := (path[(k + 1) % n] - path[(k - 1 + n) % n]).normalized()
			var side := Vector2(-t.y, t.x) * ROAD_HALF
			quad.append(Vector3(p.x + side.x, 0.03, p.y + side.y))
			quad.append(Vector3(p.x - side.x, 0.03, p.y - side.y))
		for v in [0, 1, 2, 2, 1, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(quad[v])
	var road := _material(Color(0.55, 0.39, 0.23), 0.95, 0.09)
	road.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(self, st.commit(), road)

func _road_distance(p: Vector2) -> float:
	var best := INF
	for q in path:
		best = min(best, p.distance_squared_to(q))
	return sqrt(best)

# Деревья одним вызовом отрисовки на каждый вид деталей
func _make_trees() -> void:
	var spots: Array[Transform3D] = []
	while spots.size() < 700:
		var p := Vector2(rng.randf_range(-220, 220), rng.randf_range(-220, 220))
		if _road_distance(p) < 10.0:
			continue
		var s := rng.randf_range(0.8, 1.5)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
		spots.append(Transform3D(basis, Vector3(p.x, 0, p.y)))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.15
	trunk.bottom_radius = 0.3
	trunk.height = 2.0
	trunk.radial_segments = 6
	_scatter(trunk, _material(Color(0.28, 0.2, 0.13)), spots, 1.0)
	for tier in 3:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 2.2 - tier * 0.55
		cone.height = 2.6
		cone.radial_segments = 9
		_scatter(cone, _material(Color(0.08 + tier * 0.02, 0.25 + tier * 0.04, 0.1)), spots, 2.6 + tier * 1.4)

func _scatter(mesh: Mesh, mat: Material, spots: Array[Transform3D], height: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i].translated_local(Vector3(0, height, 0)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	add_child(node)

func _make_barriers() -> void:
	var red := _material(Color(0.7, 0.08, 0.06), 0.6)
	var white := _material(Color(0.85, 0.84, 0.8), 0.6)
	for i in range(0, path.size(), 3):
		var p := path[i]
		var t := (path[(i + 1) % path.size()] - p).normalized()
		var o := p + Vector2(t.y, -t.x) * (ROAD_HALF + 0.8)
		var block := Node3D.new()
		block.position = Vector3(o.x, 0, o.y)
		block.rotation.y = atan2(-t.y, t.x)
		add_child(block)
		var mat := red if i % 6 == 0 else white
		_box(block, Vector3(1.4, 0.3, 0.6), Vector3(0, 0.15, 0), mat) # широкое основание снизу
		_box(block, Vector3(1.3, 0.55, 0.25), Vector3(0, 0.57, 0), mat)

func _make_car() -> void:
	car = Node3D.new()
	add_child(car)
	body = Node3D.new()
	car.add_child(body)
	var paint := _material(Color(0.05, 0.35, 0.75), 0.25)
	paint.metallic = 0.4
	var dark := _material(Color(0.03, 0.035, 0.045), 0.35)
	var yellow := _material(Color(0.95, 0.75, 0.05), 0.4)
	_box(body, Vector3(1.8, 0.5, 4.2), Vector3(0, 0.62, 0), paint)
	_box(body, Vector3(1.66, 0.08, 1.7), Vector3(0, 1.5, -0.35), paint)
	_box(body, Vector3(0.35, 0.02, 1.7), Vector3(0, 1.55, -0.35), yellow)
	for x in [-0.78, 0.78]:
		for z in [-1.15, 0.45]:
			_box(body, Vector3(0.09, 0.62, 0.09), Vector3(x, 1.16, z), paint)
	_box(body, Vector3(1.6, 0.55, 0.06), Vector3(0, 1.14, -1.2), dark)
	_box(body, Vector3(1.7, 0.18, 0.4), Vector3(0, 0.95, 0.75), dark) # приборная панель
	_box(body, Vector3(1.7, 0.02, 2.0), Vector3(0, 0.89, -0.25), dark) # пол салона
	_box(body, Vector3(1.7, 0.08, 0.3), Vector3(0, 1.55, -2.0), dark) # спойлер
	var rim := TorusMesh.new()
	rim.inner_radius = 0.15
	rim.outer_radius = 0.19
	var steering := _mesh(body, rim, dark, Vector3(0.36, 1.03, 0.52))
	steering.rotation.x = PI / 2
	lever = Node3D.new()
	lever.position = Vector3(0.08, 0.78, 0.45)
	body.add_child(lever)
	_box(lever, Vector3(0.035, 0.34, 0.035), Vector3(0, 0.17, 0), _material(Color(0.6, 0.62, 0.65), 0.3))
	_box(lever, Vector3(0.06, 0.11, 0.06), Vector3(0, 0.37, 0), dark)
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.34
	tyre.bottom_radius = 0.34
	tyre.height = 0.28
	var disc := CylinderMesh.new()
	disc.top_radius = 0.22
	disc.bottom_radius = 0.22
	disc.height = 0.3
	for z in [1.35, -1.35]:
		for x in [-0.88, 0.88]:
			var hub := Node3D.new()
			hub.position = Vector3(x, 0.34, z)
			car.add_child(hub)
			_mesh(hub, tyre, dark).rotation.z = PI / 2
			_mesh(hub, disc, _material(Color(0.75, 0.76, 0.78), 0.3)).rotation.z = PI / 2
			if z > 0:
				front_wheels.append(hub)

func _physics_process(dt: float) -> void:
	var turn := float(hud.held("left")) - float(hud.held("right"))
	var gas: bool = hud.held("gas")
	var brake: bool = hud.held("brake")
	var hand: bool = hud.held("hand")
	steer = move_toward(steer, turn, dt * 4.0)
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(-forward.z, 0, forward.x)
	var u := velocity.dot(forward)
	var side := velocity.dot(right)
	var on_road := _road_distance(Vector2(car.position.x, car.position.z)) < ROAD_HALF + 0.5
	if gas:
		u += (11.0 if on_road else 6.0) * (1.0 - clamp(u / 45.0, 0.0, 1.0)) * dt
	if brake:
		u -= (18.0 if u > 0.5 else 5.0) * dt
		u = max(u, -10.0)
	if hand:
		u = move_toward(u, 0.0, 7.0 * dt)
	u *= exp(-(0.08 if on_road else 0.5) * dt)
	side *= exp(-(1.2 if hand else 7.0) * dt)
	var rate := steer * clampf(u / 8.0, -1.0, 1.0) * (2.4 if hand else 1.7) / (1.0 + absf(u) / 40.0)
	yaw += rate * dt
	velocity = forward * u + right * side
	car.position += velocity * dt
	car.rotation.y = yaw
	for w in front_wheels:
		w.rotation.y = steer * 0.45
	body.rotation.z = lerp(body.rotation.z, rate * u * 0.002, 1.0 - exp(-8.0 * dt))
	lever.rotation.x = lerp(lever.rotation.x, -0.45 if hand else 0.0, 1.0 - exp(-16.0 * dt))
	hud.speed = abs(u) * 3.6

func _process(dt: float) -> void:
	var p := car.get_global_transform_interpolated().origin
	var a := car.get_global_transform_interpolated().basis.get_euler().y
	var forward := Vector3(sin(a), 0, cos(a))
	if cockpit:
		cam.fov = 75.0
		cam.near = 0.05
		cam.position = p + Basis(Vector3.UP, a) * Vector3(0.36, 1.3, -0.3)
		cam.look_at(cam.position + forward * 5.0 - Vector3(0, 0.5, 0))
	else:
		cam.fov = 65.0
		cam.near = 0.3
		var goal := p - forward * 6.5 + Vector3(0, 2.6, 0)
		cam.position = cam.position.lerp(goal, 1.0 - exp(-7.0 * dt))
		cam.look_at(p + forward * 2.0 + Vector3(0, 0.8, 0))
