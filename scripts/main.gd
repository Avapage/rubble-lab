extends Node3D
## RUBBLE LAB main. World, UI, tools, contracts, builder and replay are built
## from code so the scene file stays thin and phone editing stays possible.

const Materials = preload("res://data/materials.gd")
const Recipes = preload("res://data/recipes.gd")
const Damage = preload("res://scripts/damage.gd")
const SaveGame = preload("res://scripts/save_game.gd")
const AudioBank = preload("res://scripts/audio.gd")

const GRAVITY := 14.0
const LAYER_GROUND := 1
const LAYER_FROZEN := 2
const LAYER_AWAKE := 4
const LAYER_PROJECTILE := 8
const MAX_PIECES := 220
const BALL_COLORS := [Color(0.16, 0.16, 0.18), Color(0.9, 0.3, 0.2), Color(0.2, 0.6, 0.95), Color(0.95, 0.75, 0.2), Color(0.55, 0.3, 0.9)]
const ENVIRONMENTS := [
	{"name": "Yard Noon", "sky": Color(0.2, 0.48, 0.86), "horizon": Color(0.7, 0.83, 0.94), "ground": Color(0.38, 0.45, 0.36), "sun": Color(1, 0.97, 0.9), "energy": 0.95},
	{"name": "Rooftop Sunset", "sky": Color(0.35, 0.3, 0.6), "horizon": Color(0.98, 0.6, 0.35), "ground": Color(0.42, 0.4, 0.45), "sun": Color(1, 0.65, 0.4), "energy": 1.0},
	{"name": "Quarry", "sky": Color(0.55, 0.7, 0.85), "horizon": Color(0.9, 0.85, 0.7), "ground": Color(0.72, 0.62, 0.45), "sun": Color(1, 0.95, 0.85), "energy": 0.92},
	{"name": "Snow Lot", "sky": Color(0.65, 0.78, 0.92), "horizon": Color(0.95, 0.97, 1), "ground": Color(0.92, 0.94, 0.97), "sun": Color(0.95, 0.97, 1), "energy": 1.0},
	{"name": "Night Floodlights", "sky": Color(0.03, 0.05, 0.12), "horizon": Color(0.1, 0.16, 0.28), "ground": Color(0.2, 0.22, 0.26), "sun": Color(0.8, 0.88, 1), "energy": 0.75},
]
const STRINGS := {
	"en": {"destroy": "Destroy", "orbit": "Orbit", "build": "Build", "cannon": "Cannon", "bomb": "Bomb", "wreck": "Wrecking", "reset": "RESET", "spawn": "Structures", "contracts": "Contracts", "hint": "Drag to aim, release to fire. Two fingers move the camera.", "score": "Score", "shots": "Shots"},
	"id": {"destroy": "Hancurkan", "orbit": "Putar", "build": "Bangun", "cannon": "Meriam", "bomb": "Bom", "wreck": "Bola Penghancur", "reset": "ULANG", "spawn": "Struktur", "contracts": "Kontrak", "hint": "Geser untuk membidik, lepas untuk menembak. Dua jari menggerakkan kamera.", "score": "Skor", "shots": "Tembakan"},
}

var save: Dictionary = {}
var settings: Dictionary = {}
var audio: Node
var camera: Camera3D
var sun: DirectionalLight3D
var environment_node: WorldEnvironment
var ground_mesh: MeshInstance3D
var cannon_prop: Node3D
var cannon_muzzle := Vector3(-8.6, 1.35, 0)

var pieces: Array[Dictionary] = []
var links: Dictionary = {}
var projectiles: Array[Dictionary] = []
var effects_live: Array[Dictionary] = []
var next_piece_id: int = 1
var mesh_cache: Dictionary = {}
var current_recipe: int = 0
var structure_name: String = ""
var total_mass: float = 1.0
var destroyed_mass: float = 0.0
var score: int = 0
var shots_fired: int = 0
var spawn_count: Dictionary = {}

var mode: String = "destroy"
var tool: String = "cannon"
var slow_motion: bool = false
var stress_view: bool = false
var paused_game: bool = false
var solver_queued: bool = false
var pending_wake: Array[Dictionary] = []
var barrel_queue: Array[Dictionary] = []
var hit_cooldown: Dictionary = {}

var cam_yaw: float = -0.55
var cam_pitch: float = 0.3
var cam_dist: float = 15.0
var cam_focus := Vector3(0, 1.6, 0)
var cam_shake: float = 0.0
var cam_target_yaw: float = -0.55
var cam_target_pitch: float = 0.3
var cam_target_dist: float = 15.0
var cam_target_focus := Vector3(0, 1.6, 0)

var touches: Dictionary = {}
var aim_active: bool = false
var aim_start := Vector2.ZERO
var aim_current := Vector2.ZERO
var aim_velocity := Vector3.ZERO
var gesture_lock: String = ""
var pinch_start_dist: float = 0.0
var pinch_start_cam_dist: float = 15.0
var pan_last_mid := Vector2.ZERO
var wreck_drag_start := Vector2.ZERO
var wreck_target := Vector3.ZERO
var wreck_active: bool = false

var contract: Dictionary = {}
var contract_active: bool = false
var builder_type: String = "brick"
var builder_rot: float = 0.0
var builder_specs: Array = []
var replay_frames: Array = []
var replay_recording: bool = true
var replay_active: bool = false
var replay_playing: bool = false
var replay_index: float = 0.0
var replay_snapshot: Dictionary = {}
var frame_counter: int = 0
var perf_timer: float = 0.0
var hitstop_until_msec: int = 0

var ui: Dictionary = {}
var panels: Dictionary = {}

func _ready() -> void:
	randomize()
	save = SaveGame.load_save()
	settings = save.get("settings", {})
	audio = AudioBank.new()
	add_child(audio)
	_build_world()
	_build_ui()
	_apply_environment(int(save.get("environment", 0)))
	_apply_quality()
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	spawn_structure(0)
	_refresh_ui()
	if "--self-test" in OS.get_cmdline_user_args():
		call_deferred("_run_self_test")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			call_deferred("_run_screenshot", arg.trim_prefix("--shot="))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_store_save()

func _store_save() -> void:
	save["settings"] = settings
	SaveGame.store(save)

func _t(key: String) -> String:
	var lang: String = str(settings.get("language", "en"))
	return str(STRINGS.get(lang, STRINGS["en"]).get(key, key))

# ---------------------------------------------------------------- world

var _detail_albedo: ImageTexture
var _detail_normal: ImageTexture
var _glass_frame: ImageTexture

func _ensure_textures() -> void:
	if _detail_albedo != null:
		return
	var size_px: int = 256
	var noise := FastNoiseLite.new()
	noise.seed = 42
	noise.frequency = 0.06
	noise.fractal_octaves = 4
	var albedo_img := Image.create(size_px, size_px, false, Image.FORMAT_RGB8)
	var normal_img := Image.create(size_px, size_px, false, Image.FORMAT_RGB8)
	var heights: Array = []
	for y in size_px:
		var row: Array = []
		for x in size_px:
			var h: float = noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var grain: float = noise.get_noise_2d(float(x) * 4.0, float(y) * 4.0) * 0.08
			row.append(h)
			var v: float = clampf(0.8 + h * 0.2 + grain, 0.0, 1.0)
			albedo_img.set_pixel(x, y, Color(v, v, v))
		heights.append(row)
	for y in size_px:
		for x in size_px:
			var dx: float = float(heights[y][(x + 1) % size_px]) - float(heights[y][(x - 1 + size_px) % size_px])
			var dy: float = float(heights[(y + 1) % size_px][x]) - float(heights[(y - 1 + size_px) % size_px][x])
			var n := Vector3(-dx * 1.6, -dy * 1.6, 1.0).normalized()
			normal_img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	_detail_albedo = ImageTexture.create_from_image(albedo_img)
	_detail_normal = ImageTexture.create_from_image(normal_img)
	var glass_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var border: bool = x < 13 or x > 114 or y < 13 or y > 114 or abs(x - 64) < 5
			if border:
				glass_img.set_pixel(x, y, Color(0.16, 0.19, 0.23, 1.0))
			else:
				var sheen: float = clampf(0.55 + float(x + y) / 512.0, 0.0, 1.0)
				glass_img.set_pixel(x, y, Color(sheen * 0.55, sheen * 0.8, 1.0, 0.62))
	_glass_frame = ImageTexture.create_from_image(glass_img)

func _mat(color: Color, roughness: float = 0.75, metallic: float = 0.0) -> StandardMaterial3D:
	_ensure_textures()
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if color.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif roughness > 0.45:
		# Procedural PBR grain: albedo detail plus normal map, no plastic flatness.
		m.albedo_texture = _detail_albedo
		m.normal_enabled = true
		m.normal_texture = _detail_normal
		m.normal_scale = 0.55
		m.uv1_scale = Vector3(2, 2, 2)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m

func _glass_material() -> StandardMaterial3D:
	_ensure_textures()
	var m := StandardMaterial3D.new()
	m.albedo_texture = _glass_frame
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.25
	m.metallic_specular = 1.0
	return m

var _bevel_mesh: ArrayMesh

func _beveled_box() -> ArrayMesh:
	# Chamfered unit cube, half extent 1. Bevels catch rim light and kill the
	# raw BoxMesh look. One shared mesh, scaled per piece, zero extra draws.
	if _bevel_mesh != null:
		return _bevel_mesh
	var b: float = 0.14
	var c: float = 1.0 - b
	var polys: Array = []
	for axis in 3:
		for sign_value in [-1.0, 1.0]:
			var pts: Array = []
			var ring: Array = [[1.0, c], [c, 1.0], [-c, 1.0], [-1.0, c], [-1.0, -c], [-c, -1.0], [c, -1.0], [1.0, -c]]
			for pair in ring:
				var v := Vector3.ZERO
				v[axis] = sign_value
				v[(axis + 1) % 3] = pair[0]
				v[(axis + 2) % 3] = pair[1]
				pts.append(v)
			polys.append(pts)
	for a in 3:
		var d: int = (a + 1) % 3
		var e: int = (a + 2) % 3
		for sa in [-1.0, 1.0]:
			for sd in [-1.0, 1.0]:
				var quad: Array = []
				for se in [-c, c]:
					var v1 := Vector3.ZERO
					v1[a] = sa
					v1[d] = sd * c
					v1[e] = se
					quad.append(v1)
				for se in [c, -c]:
					var v2 := Vector3.ZERO
					v2[a] = sa * c
					v2[d] = sd
					v2[e] = se
					quad.append(v2)
				polys.append(quad)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				polys.append([Vector3(sx, sy * c, sz * c), Vector3(sx * c, sy, sz * c), Vector3(sx * c, sy * c, sz)])
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for poly in polys:
		var centroid := Vector3.ZERO
		for v in poly:
			centroid += v
		centroid /= poly.size()
		for i in range(1, poly.size() - 1):
			var tri: Array = [poly[0], poly[i], poly[i + 1]]
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
			if n.dot(centroid) < 0.0:
				tri = [poly[0], poly[i + 1], poly[i]]
				n = -n
			n = n.normalized()
			for v in tri:
				verts.append(v)
				normals.append(n)
				var uv := Vector2(v.x, v.y)
				if absf(n.z) < 0.5:
					uv = Vector2(v.x, v.z) if absf(n.y) > 0.5 else Vector2(v.z, v.y)
				uvs.append(uv * 0.5 + Vector2(0.5, 0.5))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_bevel_mesh = ArrayMesh.new()
	_bevel_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _bevel_mesh

func _box_mesh(size: Vector3) -> BoxMesh:
	var key: String = "box_%s" % str(size)
	if not mesh_cache.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_cache[key] = mesh
	return mesh_cache[key]

func _build_world() -> void:
	environment_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_color = Color(0.62, 0.78, 0.92)
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.5, 0.88)
	sky_mat.sky_energy_multiplier = 0.85
	sky_mat.sky_horizon_color = Color(0.85, 0.92, 0.98)
	sky_mat.ground_bottom_color = Color(0.25, 0.28, 0.25)
	sky_mat.ground_horizon_color = Color(0.8, 0.85, 0.85)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_color = Color(0.75, 0.82, 0.9)
	env.ambient_light_energy = 0.38
	env.tonemap_exposure = 0.88
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.92
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.88, 0.94)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_strength = 0.7
	environment_node.environment = env
	add_child(environment_node)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -48, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 38.0
	sun.shadow_blur = 1.4
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 0.95
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 52.0
	camera.far = 120.0
	add_child(camera)

	var ground_body := StaticBody3D.new()
	ground_body.collision_layer = LAYER_GROUND
	ground_body.collision_mask = 0
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(60, 1, 60)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0, -0.5, 0)
	ground_body.add_child(ground_shape)
	add_child(ground_body)

	ground_mesh = MeshInstance3D.new()
	var ground_plane := BoxMesh.new()
	ground_plane.size = Vector3(60, 0.1, 60)
	ground_mesh.mesh = ground_plane
	ground_mesh.position = Vector3(0, -0.05, 0)
	ground_mesh.material_override = _mat(Color(0.5, 0.54, 0.45), 0.95)
	ground_mesh.material_override.uv1_scale = Vector3(28, 28, 28)
	add_child(ground_mesh)

	# Demolition pad and safety stripes, the diorama table.
	var pad := MeshInstance3D.new()
	var pad_mesh := BoxMesh.new()
	pad_mesh.size = Vector3(13, 0.06, 9)
	pad.mesh = pad_mesh
	pad.position = Vector3(0, 0.03, 0)
	pad.material_override = _mat(Color(0.48, 0.46, 0.42), 0.9)
	pad.material_override.uv1_scale = Vector3(7, 7, 7)
	add_child(pad)
	for i in 9:
		var stripe := MeshInstance3D.new()
		var stripe_mesh := BoxMesh.new()
		stripe_mesh.size = Vector3(0.7, 0.02, 0.28)
		stripe.mesh = stripe_mesh
		stripe.position = Vector3(-5.6 + i * 1.4, 0.07, 4.35)
		stripe.material_override = _mat(Color(0.95, 0.75, 0.2) if i % 2 == 0 else Color(0.15, 0.15, 0.16))
		add_child(stripe)

	# Industrial skyline in the fog: silhouettes, window strips, rooftop boxes.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var window_mat := _mat(Color(0.35, 0.45, 0.55), 0.3, 0.4)
	for i in 16:
		var h: float = rng.randf_range(2.5, 8.0)
		var w: float = rng.randf_range(2.0, 4.5)
		var block := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, 2.2)
		block.mesh = bm
		var angle: float = rng.randf_range(0.35, 2.8)
		var dist: float = rng.randf_range(26.0, 38.0)
		block.position = Vector3(cos(angle) * dist, h / 2.0, -absf(sin(angle)) * dist * 0.8 - 6.0)
		block.material_override = _mat(Color(0.38, 0.45, 0.55).lerp(Color(0.55, 0.47, 0.4), rng.randf()), 0.95)
		add_child(block)
		for strip_i in int(h / 1.4):
			var strip := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(w * 0.82, 0.32, 0.06)
			strip.mesh = sm
			strip.position = block.position + Vector3(0, -h / 2.0 + 0.9 + strip_i * 1.4, 1.13)
			strip.material_override = window_mat
			add_child(strip)
		var roof_box := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(w * 0.35, 0.5, 0.9)
		roof_box.mesh = rm
		roof_box.position = block.position + Vector3(w * 0.18, h / 2.0 + 0.25, 0)
		roof_box.material_override = block.material_override
		add_child(roof_box)
	_build_site_props()

	_build_cannon_prop()

func _build_site_props() -> void:
	# Jersey barriers, cones, rubble piles, fence. Outside physics, pure grounding.
	var concrete := _mat(Color(0.62, 0.62, 0.6), 0.92)
	var orange := _mat(Color(0.92, 0.42, 0.14), 0.6)
	var white := _mat(Color(0.92, 0.92, 0.9), 0.6)
	for pos in [Vector3(-7.5, 0, 5.2), Vector3(-4.5, 0, 5.2), Vector3(4.5, 0, 5.2), Vector3(7.5, 0, 5.2), Vector3(-7.5, 0, -5.2), Vector3(7.5, 0, -5.2)]:
		var barrier := MeshInstance3D.new()
		barrier.mesh = _beveled_box()
		barrier.scale = Vector3(1.1, 0.32, 0.28)
		barrier.position = pos + Vector3(0, 0.32, 0)
		barrier.material_override = concrete
		add_child(barrier)
		var cap := MeshInstance3D.new()
		cap.mesh = _beveled_box()
		cap.scale = Vector3(1.1, 0.12, 0.16)
		cap.position = pos + Vector3(0, 0.72, 0)
		cap.material_override = concrete
		add_child(cap)
	for pos in [Vector3(-6.2, 0, 3.4), Vector3(6.4, 0, 3.2), Vector3(5.8, 0, -3.6), Vector3(-8.6, 0, -2.8)]:
		var cone := MeshInstance3D.new()
		var cone_mesh := CylinderMesh.new()
		cone_mesh.top_radius = 0.05
		cone_mesh.bottom_radius = 0.24
		cone_mesh.height = 0.62
		cone.mesh = cone_mesh
		cone.position = pos + Vector3(0, 0.31, 0)
		cone.material_override = orange
		add_child(cone)
		var band := MeshInstance3D.new()
		var band_mesh := CylinderMesh.new()
		band_mesh.top_radius = 0.13
		band_mesh.bottom_radius = 0.17
		band_mesh.height = 0.14
		band.mesh = band_mesh
		band.position = pos + Vector3(0, 0.34, 0)
		band.material_override = white
		add_child(band)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for pile_pos in [Vector3(8.8, 0, -4.2), Vector3(-8.8, 0, 4.4), Vector3(9.4, 0, 2.6)]:
		for i in 7:
			var rock := MeshInstance3D.new()
			rock.mesh = _beveled_box()
			var sc: float = rng.randf_range(0.14, 0.34)
			rock.scale = Vector3(sc, sc * 0.7, sc)
			rock.position = pile_pos + Vector3(rng.randf_range(-0.7, 0.7), sc * 0.6, rng.randf_range(-0.5, 0.5))
			rock.rotation = Vector3(rng.randf(), rng.randf() * 3.0, rng.randf())
			rock.material_override = _mat(Color(0.55, 0.53, 0.5).lerp(Color(0.7, 0.62, 0.52), rng.randf()), 0.95)
			add_child(rock)
	var fence_mat := _mat(Color(0.4, 0.44, 0.48), 0.45, 0.7)
	for i in 13:
		var post := MeshInstance3D.new()
		post.mesh = _box_mesh(Vector3(0.07, 1.5, 0.07))
		post.position = Vector3(-12.0 + i * 2.0, 0.75, -7.5)
		post.material_override = fence_mat
		add_child(post)
	for rail_y in [0.55, 1.15, 1.45]:
		var rail := MeshInstance3D.new()
		rail.mesh = _box_mesh(Vector3(24.0, 0.05, 0.05))
		rail.position = Vector3(0, rail_y, -7.5)
		rail.material_override = fence_mat
		add_child(rail)

func _build_cannon_prop() -> void:
	cannon_prop = Node3D.new()
	cannon_prop.position = Vector3(-9.2, 0, 0)
	add_child(cannon_prop)
	var base := MeshInstance3D.new()
	base.mesh = _box_mesh(Vector3(1.5, 0.5, 1.3))
	base.position = Vector3(0, 0.25, 0)
	base.material_override = _mat(Color(0.25, 0.35, 0.3), 0.6, 0.3)
	cannon_prop.add_child(base)
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.24
	cyl.bottom_radius = 0.3
	cyl.height = 1.7
	barrel.mesh = cyl
	barrel.position = Vector3(0.55, 1.05, 0)
	barrel.rotation_degrees = Vector3(0, 0, -68)
	barrel.material_override = _mat(Color(0.16, 0.18, 0.21), 0.32, 0.85)
	cannon_prop.add_child(barrel)
	for ring_t in [-0.55, 0.05, 0.62]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.27
		torus.outer_radius = 0.34
		ring.mesh = torus
		ring.position = barrel.position + Vector3(sin(deg_to_rad(68.0)) * ring_t, cos(deg_to_rad(68.0)) * ring_t, 0)
		ring.rotation_degrees = Vector3(0, 0, -68)
		ring.material_override = _mat(Color(0.28, 0.3, 0.34), 0.35, 0.85)
		cannon_prop.add_child(ring)
	for sz in [-0.72, 0.72]:
		var wheel := MeshInstance3D.new()
		var wheel_mesh := CylinderMesh.new()
		wheel_mesh.top_radius = 0.42
		wheel_mesh.bottom_radius = 0.42
		wheel_mesh.height = 0.16
		wheel.mesh = wheel_mesh
		wheel.position = Vector3(-0.2, 0.42, sz)
		wheel.rotation_degrees = Vector3(90, 0, 0)
		wheel.material_override = _mat(Color(0.35, 0.22, 0.14), 0.8)
		cannon_prop.add_child(wheel)

func _apply_environment(index: int) -> void:
	save["environment"] = index % ENVIRONMENTS.size()
	var data: Dictionary = ENVIRONMENTS[int(save["environment"])]
	var sky_mat: ProceduralSkyMaterial = environment_node.environment.sky.sky_material
	sky_mat.sky_top_color = data["sky"]
	sky_mat.sky_horizon_color = data["horizon"]
	sky_mat.ground_horizon_color = (data["horizon"] as Color).lerp(data["ground"], 0.5)
	sky_mat.ground_bottom_color = (data["ground"] as Color).darkened(0.35)
	environment_node.environment.fog_light_color = data["horizon"]
	ground_mesh.material_override = _mat(data["ground"], 0.95)
	ground_mesh.material_override.uv1_scale = Vector3(28, 28, 28)
	sun.light_color = data["sun"]
	sun.light_energy = float(data["energy"])
	if audio != null and audio.has_method("set_environment_audio"):
		audio.set_environment_audio(int(save["environment"]))

func _apply_quality() -> void:
	var quality: int = int(settings.get("quality", 2))
	match quality:
		0:
			get_viewport().scaling_3d_scale = 0.7
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.shadow_enabled = true
		1:
			get_viewport().scaling_3d_scale = 0.85
			sun.shadow_enabled = true
		_:
			get_viewport().scaling_3d_scale = 1.0
			sun.shadow_enabled = true

# ---------------------------------------------------------------- UI

func _make_button(text: String, parent: Node, action: Callable, min_size: Vector2 = Vector2(84, 46)) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	button.add_theme_font_size_override("font_size", 15)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.07, 0.11, 0.17, 0.68)
	normal.border_color = Color(1, 1, 1, 0.22)
	normal.set_border_width_all(1)
	normal.corner_radius_top_left = 12
	normal.corner_radius_top_right = 12
	normal.corner_radius_bottom_left = 12
	normal.corner_radius_bottom_right = 12
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.16, 0.3, 0.45, 0.95)
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.85, 0.45, 0.18, 0.98)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _make_label(text: String, parent: Node, size: int = 18) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label

func _bar(anchor_left: float, anchor_top: float, anchor_right: float, anchor_bottom: float, offsets: Vector4) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.anchor_left = anchor_left
	bar.anchor_top = anchor_top
	bar.anchor_right = anchor_right
	bar.anchor_bottom = anchor_bottom
	bar.offset_left = offsets.x
	bar.offset_top = offsets.y
	bar.offset_right = offsets.z
	bar.offset_bottom = offsets.w
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui["root"].add_child(bar)
	if not ui.has("bars"):
		ui["bars"] = []
	ui["bars"].append({"bar": bar, "base": offsets, "al": anchor_left, "at": anchor_top, "ar": anchor_right, "ab": anchor_bottom})
	return bar

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	ui["root"] = root
	ui["layer"] = layer

	var top_left := _bar(0, 0, 0, 0, Vector4(36, 14, 520, 90))
	var title_box := VBoxContainer.new()
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(title_box)
	ui["percent"] = _make_label("0%", title_box, 40)
	ui["score"] = _make_label("Score 0", title_box, 18)
	ui["hint"] = _make_label("", title_box, 15)

	var top_right := _bar(1, 0, 1, 0, Vector4(-560, 14, -36, 74))
	top_right.alignment = BoxContainer.ALIGNMENT_END
	ui["slow_btn"] = _make_button("Slow", top_right, func() -> void: _toggle_slow())
	ui["stress_btn"] = _make_button("Stress", top_right, func() -> void: _toggle_stress())
	ui["replay_btn"] = _make_button("Replay", top_right, func() -> void: _start_replay())
	ui["pause_btn"] = _make_button("Pause", top_right, func() -> void: _toggle_panel("pause"))

	var left_bar := _bar(0, 0.32, 0, 0.32, Vector4(36, 0, 220, 220))
	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 8)
	left_bar.add_child(left_box)
	ui["spawn_btn"] = _make_button(_t("spawn"), left_box, func() -> void: _toggle_panel("spawn"))
	ui["contracts_btn"] = _make_button(_t("contracts"), left_box, func() -> void: _toggle_panel("contracts"))
	_make_button("Env", left_box, func() -> void:
		_apply_environment(int(save.get("environment", 0)) + 1)
		_store_save()
		_show_toast(str(ENVIRONMENTS[int(save["environment"])]["name"])))

	var mode_bar := _bar(0, 1, 0, 1, Vector4(36, -76, 430, -16))
	ui["mode_destroy"] = _make_button(_t("destroy"), mode_bar, func() -> void: _set_mode("destroy"))
	ui["mode_orbit"] = _make_button(_t("orbit"), mode_bar, func() -> void: _set_mode("orbit"))
	ui["mode_build"] = _make_button(_t("build"), mode_bar, func() -> void: _set_mode("build"))

	var tool_bar := _bar(0.5, 1, 0.5, 1, Vector4(-230, -82, 230, -16))
	tool_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	ui["tool_cannon"] = _make_button(_t("cannon"), tool_bar, func() -> void: _set_tool("cannon"), Vector2(128, 58))
	ui["tool_bomb"] = _make_button(_t("bomb"), tool_bar, func() -> void: _set_tool("bomb"), Vector2(128, 58))
	ui["tool_wreck"] = _make_button(_t("wreck"), tool_bar, func() -> void: _set_tool("wreck"), Vector2(150, 58))

	var right_bar := _bar(1, 1, 1, 1, Vector4(-210, -82, -36, -16))
	right_bar.alignment = BoxContainer.ALIGNMENT_END
	ui["reset_btn"] = _make_button(_t("reset"), right_bar, func() -> void: reset_structure(), Vector2(150, 62))

	ui["toast"] = _make_label("", root, 24)
	ui["toast"].set_anchors_preset(Control.PRESET_CENTER_TOP)
	ui["toast"].position = Vector2(-250, 92)
	ui["toast"].size = Vector2(500, 40)
	ui["toast"].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	ui["perf"] = _make_label("", root, 14)
	ui["perf"].position = Vector2(36, 150)
	ui["perf"].visible = false

	# Replay scrub bar
	var replay_bar := _bar(0.5, 1, 0.5, 1, Vector4(-330, -150, 330, -96))
	replay_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	replay_bar.visible = false
	ui["replay_bar"] = replay_bar
	_make_button("Play/Pause", replay_bar, func() -> void: replay_playing = not replay_playing)
	var scrub := HSlider.new()
	scrub.custom_minimum_size = Vector2(300, 48)
	scrub.min_value = 0
	scrub.max_value = 1
	scrub.step = 0.001
	scrub.value_changed.connect(func(value: float) -> void:
		if replay_active:
			replay_index = value * maxf(replay_frames.size() - 1, 1)
			replay_playing = false
			_apply_replay_frame())
	replay_bar.add_child(scrub)
	ui["scrub"] = scrub
	_make_button("Exit", replay_bar, func() -> void: _exit_replay())
	_make_button("Hide HUD", replay_bar, func() -> void: _toggle_hud_for_capture())

	# Aim trajectory dots
	ui["aim_dots"] = []
	for i in 26:
		var dot := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.07
		sphere.height = 0.14
		dot.mesh = sphere
		dot.material_override = _mat(Color(1, 0.85, 0.3, 0.9))
		dot.visible = false
		add_child(dot)
		ui["aim_dots"].append(dot)

	for panel_name in ["spawn", "contracts", "pause", "builder", "settings"]:
		var panel := PanelContainer.new()
		panel.set_anchors_preset(Control.PRESET_CENTER)
		panel.position = Vector2(-260, -240)
		panel.size = Vector2(520, 480)
		panel.visible = false
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.1, 0.16, 0.96)
		style.corner_radius_top_left = 18
		style.corner_radius_top_right = 18
		style.corner_radius_bottom_left = 18
		style.corner_radius_bottom_right = 18
		style.content_margin_left = 20
		style.content_margin_right = 20
		style.content_margin_top = 18
		style.content_margin_bottom = 18
		panel.add_theme_stylebox_override("panel", style)
		root.add_child(panel)
		var scroll := ScrollContainer.new()
		panel.add_child(scroll)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 10)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(box)
		panels[panel_name] = {"panel": panel, "box": box}

func _toggle_hud_for_capture() -> void:
	var show: bool = not ui["percent"].visible
	for key in ["percent", "score", "hint"]:
		ui[key].visible = show
	_show_toast("HUD on" if show else "HUD off, record now")

func _show_toast(text: String) -> void:
	ui["toast"].text = text
	var tween := create_tween()
	ui["toast"].modulate = Color(1, 1, 1, 1)
	tween.tween_interval(1.6)
	tween.tween_property(ui["toast"], "modulate:a", 0.0, 0.6)

func _set_mode(new_mode: String) -> void:
	mode = new_mode
	aim_active = false
	_hide_aim_dots()
	if mode == "build":
		_toggle_panel("builder", true)
	_refresh_ui()

func _set_tool(new_tool: String) -> void:
	tool = new_tool
	if mode != "destroy":
		mode = "destroy"
	audio.play("click", -14)
	_refresh_ui()

func _toggle_slow() -> void:
	slow_motion = not slow_motion
	Engine.time_scale = 0.25 if slow_motion else 1.0
	_refresh_ui()

func _toggle_stress() -> void:
	stress_view = not stress_view
	_apply_stress_tints()
	_refresh_ui()

func _refresh_ui() -> void:
	if not ui.has("percent"):
		return
	var percent: int = int(round(destroyed_mass / maxf(total_mass, 0.01) * 100.0))
	ui["percent"].text = "%d%%" % percent
	var contract_text: String = ""
	if contract_active:
		contract_text = "  |  %s %d/%d" % [_t("shots"), shots_fired, int(contract.get("shots", 0))]
	ui["score"].text = "%s %d%s" % [_t("score"), score, contract_text]
	ui["hint"].text = _t("hint") if shots_fired == 0 and not contract_active else structure_name
	ui["mode_destroy"].text = _t("destroy")
	ui["mode_orbit"].text = _t("orbit")
	ui["mode_build"].text = _t("build")
	ui["tool_cannon"].text = _t("cannon")
	ui["tool_bomb"].text = _t("bomb")
	ui["tool_wreck"].text = _t("wreck")
	ui["reset_btn"].text = _t("reset")
	ui["spawn_btn"].text = _t("spawn")
	ui["contracts_btn"].text = _t("contracts")
	ui["slow_btn"].modulate = Color(1, 0.75, 0.4) if slow_motion else Color.WHITE
	ui["stress_btn"].modulate = Color(1, 0.75, 0.4) if stress_view else Color.WHITE
	for key in ["tool_cannon", "tool_bomb", "tool_wreck"]:
		ui[key].modulate = Color.WHITE
	ui["tool_" + tool].modulate = Color(1, 0.8, 0.45)
	for key in ["mode_destroy", "mode_orbit", "mode_build"]:
		ui[key].modulate = Color.WHITE
	ui["mode_" + mode].modulate = Color(1, 0.8, 0.45)

# ---------------------------------------------------------------- structures

func spawn_structure(index: int, custom_specs: Array = []) -> void:
	_clear_world()
	current_recipe = index
	structure_name = Recipes.NAMES[index] if custom_specs.is_empty() else "Your Build"
	var specs: Array = custom_specs if not custom_specs.is_empty() else Recipes.get_recipe(index)
	if custom_specs.is_empty():
		# Recipes are authored facing +Z. Rotate so the front faces the cannon at -X.
		var rotated: Array = []
		for spec in specs:
			var copy: Dictionary = spec.duplicate(true)
			var p: Vector3 = copy["p"]
			var s: Vector3 = copy["s"]
			copy["p"] = Vector3(p.z, p.y, -p.x)
			copy["s"] = Vector3(s.z, s.y, s.x)
			rotated.append(copy)
		specs = rotated
	if specs.size() > MAX_PIECES:
		specs = specs.slice(0, MAX_PIECES)
	total_mass = 0.0
	destroyed_mass = 0.0
	shots_fired = 0
	score = 0
	replay_frames.clear()
	for spec in specs:
		_add_piece(spec)
	_build_links()
	_run_support_solver(true)
	var top: float = 2.0
	for piece in pieces:
		top = maxf(top, piece["body"].global_position.y + piece["size"].y / 2.0)
	cam_target_focus = Vector3(0, clampf(top * 0.42, 1.2, 4.2), 0)
	cam_target_dist = clampf(9.5 + top * 1.0, 11.5, 21.0)
	_refresh_ui()

func reset_structure() -> void:
	var key: String = str(current_recipe)
	spawn_count[key] = int(spawn_count.get(key, 0)) + 1
	if mode == "build" and not builder_specs.is_empty():
		spawn_structure(current_recipe, builder_specs.duplicate(true))
	else:
		spawn_structure(current_recipe)
	_show_toast(structure_name)

func _clear_world() -> void:
	for piece in pieces:
		if is_instance_valid(piece["body"]):
			piece["body"].queue_free()
	for proj in projectiles:
		if is_instance_valid(proj["body"]):
			proj["body"].queue_free()
	for effect in effects_live:
		if is_instance_valid(effect.get("node")):
			effect["node"].queue_free()
	pieces.clear()
	projectiles.clear()
	effects_live.clear()
	links.clear()
	pending_wake.clear()
	barrel_queue.clear()
	hit_cooldown.clear()
	Engine.time_scale = 0.25 if slow_motion else 1.0

func _add_piece(spec: Dictionary) -> Dictionary:
	var mat_name: String = str(spec["m"])
	var mat: Dictionary = Materials.get_mat(mat_name)
	var size: Vector3 = spec["s"]
	var body := RigidBody3D.new()
	body.position = spec["p"]
	body.rotation.y = float(spec.get("r", 0.0))
	body.mass = Materials.mass_for(mat_name, size)
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.freeze = true
	body.collision_layer = LAYER_FROZEN
	body.collision_mask = LAYER_GROUND | LAYER_FROZEN | LAYER_AWAKE | LAYER_PROJECTILE
	body.contact_monitor = true
	body.max_contacts_reported = 6
	body.can_sleep = true
	var phys := PhysicsMaterial.new()
	phys.friction = float(mat["friction"])
	phys.bounce = float(mat["bounce"])
	body.physics_material_override = phys
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	if "wheel" in spec.get("t", []):
		var cyl := CylinderMesh.new()
		cyl.top_radius = size.x / 2.0
		cyl.bottom_radius = size.x / 2.0
		cyl.height = size.z
		mesh_instance.mesh = cyl
		mesh_instance.rotation_degrees = Vector3(90, 0, 0)
	elif mat_name == "barrel":
		var cyl2 := CylinderMesh.new()
		cyl2.top_radius = size.x / 2.0
		cyl2.bottom_radius = size.x / 2.0
		cyl2.height = size.y
		mesh_instance.mesh = cyl2
	else:
		mesh_instance.mesh = _beveled_box()
		mesh_instance.scale = size / 2.0
	var color: Color = mat["color"]
	if "weak" in spec.get("t", []):
		color = color.lerp(Color(1, 0.85, 0.4), 0.35)
	mesh_instance.material_override = _glass_material() if mat_name == "glass" else _mat(color, 0.88 if mat_name in ["concrete", "brick"] else 0.7, 0.75 if mat_name == "steel" else 0.0)
	body.add_child(mesh_instance)
	add_child(body)
	var piece: Dictionary = {
		"id": next_piece_id,
		"body": body,
		"mesh": mesh_instance,
		"mat": mat_name,
		"size": size,
		"mass": body.mass,
		"integrity": Materials.integrity_for(mat_name, size),
		"max_integrity": Materials.integrity_for(mat_name, size),
		"state": "frozen",
		"tags": spec.get("t", []),
		"scored": false,
		"prev_vel": Vector3.ZERO,
		"load_ratio": 0.0,
		"base_color": color,
		"spec": spec.duplicate(true),
	}
	next_piece_id += 1
	body.set_meta("piece_id", piece["id"])
	body.body_entered.connect(_on_piece_body_entered.bind(piece["id"]))
	pieces.append(piece)
	total_mass += body.mass
	return piece

func _piece_by_id(id: int) -> Dictionary:
	for piece in pieces:
		if int(piece["id"]) == id:
			return piece
	return {}

func _build_links() -> void:
	links.clear()
	for piece in pieces:
		links[piece["id"]] = []
	for i in pieces.size():
		for j in range(i + 1, pieces.size()):
			var a: Dictionary = pieces[i]
			var b: Dictionary = pieces[j]
			var pa: Vector3 = a["body"].global_position
			var pb: Vector3 = b["body"].global_position
			var sa: Vector3 = a["size"]
			var sb: Vector3 = b["size"]
			var reach := Vector3((sa.x + sb.x) / 2.0 + 0.09, (sa.y + sb.y) / 2.0 + 0.09, (sa.z + sb.z) / 2.0 + 0.09)
			if absf(pa.x - pb.x) < reach.x and absf(pa.y - pb.y) < reach.y and absf(pa.z - pb.z) < reach.z:
				links[a["id"]].append(b["id"])
				links[b["id"]].append(a["id"])

func _cut_links(id: int) -> void:
	for other_id in links.get(id, []):
		if links.has(other_id):
			links[other_id].erase(id)
	links[id] = []

# Support solver: Dijkstra from ground through frozen links. Moving up is
# cheap, sideways costs more, hanging costs most. Bond strength divides cost,
# so steel cantilevers hold where wood does not. Unreached clusters wake.
func _run_support_solver(instant: bool = false) -> void:
	var cost: Dictionary = {}
	var queue: Array = []
	for piece in pieces:
		if piece["state"] != "frozen":
			continue
		var bottom: float = piece["body"].global_position.y - piece["size"].y / 2.0
		if bottom < 0.16:
			cost[piece["id"]] = 0.0
			queue.append(piece["id"])
	while not queue.is_empty():
		var current_id: int = queue.pop_front()
		var current: Dictionary = _piece_by_id(current_id)
		if current.is_empty():
			continue
		for other_id in links.get(current_id, []):
			var other: Dictionary = _piece_by_id(other_id)
			if other.is_empty() or other["state"] != "frozen":
				continue
			var dy: float = other["body"].global_position.y - current["body"].global_position.y
			var step: float
			if dy > 0.12:
				step = 0.05
			elif dy < -0.12:
				step = 2.6
			else:
				step = 1.25
			var bond: float = float(Materials.get_mat(other["mat"])["bond"])
			step /= bond
			var new_cost: float = float(cost[current_id]) + step
			if not cost.has(other_id) or new_cost < float(cost[other_id]):
				cost[other_id] = new_cost
				queue.append(other_id)
	var unsupported: Array[Dictionary] = []
	for piece in pieces:
		if piece["state"] != "frozen":
			continue
		var c: float = float(cost.get(piece["id"], 999.0))
		piece["load_ratio"] = clampf(c / 2.0, 0.0, 1.4)
		if c > 2.0:
			unsupported.append(piece)
	if unsupported.is_empty():
		_apply_stress_tints()
		return
	if instant:
		for piece in unsupported:
			_wake_piece(piece)
	else:
		for piece in unsupported:
			var already: bool = false
			for pending in pending_wake:
				if int(pending["piece"]["id"]) == int(piece["id"]):
					already = true
			if not already:
				pending_wake.append({"piece": piece, "timer": randf_range(0.1, 0.35)})
				audio.creak(clampf(float(piece["mass"]) / 60.0, 0.4, 2.0))
	_apply_stress_tints()

func _apply_stress_tints() -> void:
	for piece in pieces:
		if not is_instance_valid(piece["mesh"]):
			continue
		var material: StandardMaterial3D = piece["mesh"].material_override
		if stress_view and piece["state"] == "frozen":
			var ratio: float = float(piece["load_ratio"])
			if ratio > 0.85:
				material.albedo_color = Color(0.95, 0.25, 0.18)
			elif ratio > 0.5:
				material.albedo_color = Color(0.98, 0.7, 0.2)
			else:
				material.albedo_color = Color(0.35, 0.85, 0.45)
		else:
			var health: float = clampf(float(piece["integrity"]) / maxf(float(piece["max_integrity"]), 1.0), 0.0, 1.0)
			var base: Color = piece["base_color"]
			if piece["state"] == "awake":
				material.albedo_color = base.lerp(Color(0.25, 0.22, 0.2), 0.35)
			elif health < 0.34:
				material.albedo_color = base.lerp(Color(0.2, 0.16, 0.14), 0.55)
			elif health < 0.67:
				material.albedo_color = base.lerp(Color(0.35, 0.3, 0.26), 0.3)
			else:
				material.albedo_color = base

func _wake_piece(piece: Dictionary, impulse: Vector3 = Vector3.ZERO) -> void:
	if piece["state"] != "frozen":
		return
	piece["state"] = "awake"
	var body: RigidBody3D = piece["body"]
	body.collision_layer = LAYER_AWAKE
	body.freeze = false
	body.sleeping = false
	if impulse.length() > 0.01:
		body.apply_central_impulse(impulse)
	if not piece["scored"]:
		piece["scored"] = true
		destroyed_mass += float(piece["mass"]) * 0.6
		score += int(float(piece["mass"]) * 0.4)
	_cut_links(int(piece["id"]))
	_apply_stress_tints()
	_refresh_ui()
	_check_contract()

func _break_piece(piece: Dictionary, hit_pos: Vector3, impulse_dir: Vector3) -> void:
	if piece["state"] == "gone":
		return
	var was_frozen: bool = piece["state"] == "frozen"
	if not piece["scored"]:
		piece["scored"] = true
		destroyed_mass += float(piece["mass"])
		score += int(float(piece["mass"]) * 0.8) + 5
	elif was_frozen:
		destroyed_mass += float(piece["mass"]) * 0.4
	var mat: Dictionary = Materials.get_mat(piece["mat"])
	_spawn_dust(hit_pos, mat["dust"], clampf(piece["size"].length(), 0.5, 2.2))
	audio.impact(piece["mat"], float(piece["max_integrity"]), float(mat["pitch"]), float(piece["mass"]))
	if settings.get("haptics", true):
		Input.vibrate_handheld(28)
	if piece["mat"] == "glass":
		save["glass_broken"] = int(save.get("glass_broken", 0)) + 1
		piece["state"] = "gone"
		piece["body"].visible = false
		piece["body"].collision_layer = 0
		piece["body"].collision_mask = 0
		piece["body"].freeze = true
		_cut_links(int(piece["id"]))
	elif piece["mat"] == "barrel":
		piece["state"] = "gone"
		piece["body"].visible = false
		piece["body"].collision_layer = 0
		piece["body"].collision_mask = 0
		_cut_links(int(piece["id"]))
		barrel_queue.append({"pos": hit_pos, "timer": randf_range(0.05, 0.22), "radius": 3.6})
	else:
		_wake_piece(piece, impulse_dir * float(piece["mass"]) * 0.35)
		piece["integrity"] = 0.0
	solver_queued = true
	_maybe_auto_slow()
	_refresh_ui()
	_check_contract()

func apply_damage(piece: Dictionary, amount: float, hit_pos: Vector3, impulse_dir: Vector3 = Vector3.ZERO, splash: bool = true) -> void:
	if piece.is_empty() or piece["state"] == "gone" or amount <= 0.0:
		return
	piece["integrity"] = float(piece["integrity"]) - amount
	if float(piece["integrity"]) <= 0.0:
		_break_piece(piece, hit_pos, impulse_dir)
		if splash:
			for other_id in links.get(piece["id"], []).duplicate():
				var other: Dictionary = _piece_by_id(other_id)
				if not other.is_empty() and other["state"] == "frozen":
					apply_damage(other, amount * 0.5, other["body"].global_position, impulse_dir, false)
	else:
		if amount > 12.0:
			_spawn_dust(hit_pos, Materials.get_mat(piece["mat"])["dust"], 0.5)
			audio.play("crack", -14, float(Materials.get_mat(piece["mat"])["pitch"]))
		_apply_stress_tints()

func _on_piece_body_entered(other: Node, piece_id: int) -> void:
	var piece: Dictionary = _piece_by_id(piece_id)
	if piece.is_empty() or piece["state"] == "gone":
		return
	var now: int = Time.get_ticks_msec()
	var key: String = "%d_%d" % [piece_id, other.get_instance_id()]
	if int(hit_cooldown.get(key, 0)) > now:
		return
	hit_cooldown[key] = now + 180
	var other_vel := Vector3.ZERO
	var other_mass: float = 80.0
	if other is RigidBody3D:
		other_vel = other.linear_velocity
		other_mass = other.mass
		if other.has_meta("prev_vel"):
			other_vel = other.get_meta("prev_vel")
	var my_vel: Vector3 = piece["prev_vel"]
	var normal: Vector3 = (piece["body"].global_position - (other as Node3D).global_position)
	if normal.length() < 0.01:
		normal = Vector3.UP
	var area: float = clampf(piece["size"].x * piece["size"].z, 0.03, 1.2)
	var dmg: float = Damage.impact_damage(other_mass, float(piece["mass"]), other_vel, my_vel, normal, area, float(Materials.get_mat(piece["mat"])["toughness"]))
	if dmg > 4.0:
		apply_damage(piece, dmg, piece["body"].global_position, normal.normalized())
		cam_shake = minf(cam_shake + dmg * 0.0015, 0.35)

# ---------------------------------------------------------------- effects

func _spawn_dust(pos: Vector3, color: Color, scale_amount: float) -> void:
	if effects_live.size() > 24:
		return
	var particles := GPUParticles3D.new()
	particles.amount = int(clampf(14.0 * scale_amount, 8, 36))
	particles.lifetime = 0.85
	particles.one_shot = true
	particles.explosiveness = 0.92
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 1, 0)
	process.spread = 65.0
	process.initial_velocity_min = 1.2
	process.initial_velocity_max = 3.4 * scale_amount
	process.gravity = Vector3(0, -3.5, 0)
	process.color = Color(color.r, color.g, color.b, 0.75)
	particles.process_material = process
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.12
	mesh.material = _mat(Color(color.r, color.g, color.b, 0.8))
	particles.draw_pass_1 = mesh
	particles.position = pos
	add_child(particles)
	particles.emitting = true
	effects_live.append({"node": particles, "timer": 1.1})

func _spawn_explosion_fx(pos: Vector3) -> void:
	_spawn_dust(pos, Color(1, 0.62, 0.25), 2.6)
	_spawn_dust(pos, Color(0.35, 0.33, 0.32), 2.0)
	if settings.get("flash", true):
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.62, 0.3)
		light.light_energy = 4.0
		light.omni_range = 9.0
		light.position = pos + Vector3(0, 0.4, 0)
		add_child(light)
		effects_live.append({"node": light, "timer": 0.14})
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	ring.mesh = torus
	ring.material_override = _mat(Color(1, 0.8, 0.45, 0.65))
	ring.position = Vector3(pos.x, 0.12, pos.z)
	add_child(ring)
	effects_live.append({"node": ring, "timer": 0.45, "grow": 9.0})
	audio.play("boom", -3, 0.9)
	if settings.get("haptics", true):
		Input.vibrate_handheld(70)
	cam_shake = minf(cam_shake + 0.45, 0.7)

func _hit_stop() -> void:
	if slow_motion or replay_active:
		return
	var now: int = Time.get_ticks_msec()
	if now < hitstop_until_msec:
		return
	hitstop_until_msec = now + 400
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.055, true, false, true).timeout
	if not slow_motion and not replay_active:
		Engine.time_scale = 1.0

func _maybe_auto_slow() -> void:
	if not settings.get("auto_slow", true) or slow_motion or replay_active:
		return
	var percent: float = destroyed_mass / maxf(total_mass, 0.01)
	if percent > 0.45 and shots_fired > 0:
		Engine.time_scale = 0.35
		await get_tree().create_timer(0.8, true, false, true).timeout
		if not slow_motion and not replay_active:
			Engine.time_scale = 1.0

# ---------------------------------------------------------------- tools

func _make_projectile(pos: Vector3, velocity: Vector3, radius: float, mass: float, color: Color, kind: String) -> Dictionary:
	var body := RigidBody3D.new()
	body.position = pos
	body.mass = mass
	body.collision_layer = LAYER_PROJECTILE
	body.collision_mask = LAYER_GROUND | LAYER_AWAKE
	body.contact_monitor = true
	body.max_contacts_reported = 4
	body.continuous_cd = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = radius
	sphere_mesh.height = radius * 2.0
	mesh_instance.mesh = sphere_mesh
	mesh_instance.material_override = _mat(color, 0.35, 0.6)
	body.add_child(mesh_instance)
	add_child(body)
	body.linear_velocity = velocity
	body.set_meta("prev_vel", velocity)
	var proj: Dictionary = {"body": body, "kind": kind, "radius": radius, "timer": 7.0, "budget": 0.5 * mass * velocity.length() * velocity.length(), "hit_ids": {}, "fuse": -1.0, "prev_pos": pos}
	projectiles.append(proj)
	return proj

func fire_cannon(velocity: Vector3) -> void:
	shots_fired += 1
	var color: Color = BALL_COLORS[int(save.get("ball_color", 0)) % BALL_COLORS.size()]
	_make_projectile(cannon_muzzle, velocity, 0.23, 60.0, color, "cannon")
	_spawn_dust(cannon_muzzle, Color(0.85, 0.85, 0.85), 0.9)
	audio.play("boom", -10, 1.5)
	cam_shake = minf(cam_shake + 0.12, 0.4)
	if settings.get("haptics", true):
		Input.vibrate_handheld(35)
	_refresh_ui()
	_check_contract()

func throw_bomb(velocity: Vector3) -> void:
	shots_fired += 1
	var proj: Dictionary = _make_projectile(cannon_muzzle, velocity, 0.2, 14.0, Color(0.14, 0.14, 0.16), "bomb")
	proj["fuse"] = 1.6
	audio.play("click", -10, 1.2)
	_refresh_ui()

func place_bomb(point: Vector3) -> void:
	shots_fired += 1
	var proj: Dictionary = _make_projectile(point + Vector3(0, 0.25, 0), Vector3.ZERO, 0.2, 14.0, Color(0.14, 0.14, 0.16), "bomb")
	proj["fuse"] = 1.0
	proj["body"].freeze = true
	audio.play("beep", -10, 1.0)
	_refresh_ui()

func explode(pos: Vector3, radius: float) -> void:
	_spawn_explosion_fx(pos)
	_hit_stop()
	var space := get_world_3d().direct_space_state
	for piece in pieces.duplicate():
		if piece["state"] == "gone":
			continue
		var target: Vector3 = piece["body"].global_position
		var distance: float = pos.distance_to(target)
		if distance > radius + 1.0:
			continue
		var query := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.15, 0), target, LAYER_FROZEN | LAYER_AWAKE)
		var hit: Dictionary = space.intersect_ray(query)
		var blocked: bool = false
		if not hit.is_empty() and hit.get("collider") != piece["body"]:
			blocked = true
		var area: float = clampf(piece["size"].x * piece["size"].y, 0.15, 2.0)
		var dmg: float = Damage.blast_damage(distance, radius, area, blocked) / float(Materials.get_mat(piece["mat"])["toughness"])
		var dir: Vector3 = (target - pos).normalized()
		dir.y = absf(dir.y) * 0.7 + 0.35
		dir = dir.normalized()
		if dmg > 6.0:
			apply_damage(piece, dmg, target, dir)
		if piece["state"] == "awake" and is_instance_valid(piece["body"]):
			var dv: float = Damage.blast_delta_v(distance, radius, float(piece["mass"]), blocked)
			piece["body"].apply_impulse(dir * dv * float(piece["mass"]), Vector3(0, piece["size"].y * 0.25, 0))
		elif piece["state"] == "frozen" and dmg > 20.0:
			_wake_piece(piece, dir * float(piece["mass"]) * 2.0)
	solver_queued = true

func launch_wrecking(target: Vector3, pull: float) -> void:
	shots_fired += 1
	var pivot := Vector3(target.x, target.y + 7.2, target.z)
	var pivot_body := StaticBody3D.new()
	pivot_body.position = pivot
	pivot_body.collision_layer = 0
	pivot_body.collision_mask = 0
	add_child(pivot_body)
	# Crane visual
	var crane := MeshInstance3D.new()
	crane.mesh = _box_mesh(Vector3(0.28, 7.2, 0.28))
	crane.position = Vector3(target.x - 3.2, 3.6, target.z)
	crane.material_override = _mat(Color(0.95, 0.65, 0.15), 0.55, 0.3)
	add_child(crane)
	var arm := MeshInstance3D.new()
	arm.mesh = _box_mesh(Vector3(3.4, 0.26, 0.26))
	arm.position = Vector3(target.x - 1.6, 7.2, target.z)
	arm.material_override = crane.material_override
	add_child(arm)
	var start := Vector3(target.x - sin(pull) * 6.0, pivot.y - cos(pull) * 6.0, target.z)
	var ball: Dictionary = _make_projectile(start, Vector3.ZERO, 0.62, 420.0, Color(0.22, 0.24, 0.28), "wreck")
	ball["body"].collision_mask = LAYER_GROUND | LAYER_FROZEN | LAYER_AWAKE
	ball["timer"] = 6.5
	ball["cleanup"] = [pivot_body, crane, arm]
	var joint := PinJoint3D.new()
	joint.position = pivot
	add_child(joint)
	joint.node_a = joint.get_path_to(pivot_body)
	joint.node_b = joint.get_path_to(ball["body"])
	ball["joint"] = joint
	var chain := MeshInstance3D.new()
	var chain_mesh := CylinderMesh.new()
	chain_mesh.top_radius = 0.035
	chain_mesh.bottom_radius = 0.035
	chain_mesh.height = 6.0
	chain.mesh = chain_mesh
	chain.material_override = _mat(Color(0.3, 0.3, 0.34), 0.4, 0.8)
	add_child(chain)
	ball["chain"] = chain
	ball["pivot"] = pivot
	audio.play("click", -8, 0.7)
	_refresh_ui()

func _update_projectile(proj: Dictionary, delta: float) -> void:
	var body: RigidBody3D = proj["body"]
	if not is_instance_valid(body):
		return
	proj["timer"] = float(proj["timer"]) - delta
	body.set_meta("prev_vel", body.linear_velocity)
	if proj["kind"] == "bomb" and float(proj["fuse"]) > 0.0:
		proj["fuse"] = float(proj["fuse"]) - delta
		if int(float(proj["fuse"]) * 4.0) != int((float(proj["fuse"]) + delta) * 4.0):
			audio.play("beep", -14, 1.3)
		if float(proj["fuse"]) <= 0.0:
			var pos: Vector3 = body.global_position
			_remove_projectile(proj)
			explode(pos, 4.2)
			return
	if proj.has("chain") and is_instance_valid(proj["chain"]):
		var chain: MeshInstance3D = proj["chain"]
		var pivot: Vector3 = proj["pivot"]
		chain.position = (pivot + body.global_position) / 2.0
		var dir: Vector3 = (body.global_position - pivot).normalized()
		if dir.length() > 0.1:
			chain.look_at(chain.position + dir, Vector3.RIGHT)
			chain.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	# Wrecking ball: heavy slow tool, explicit overlap damage with cooldown.
	if proj["kind"] == "wreck" and body.linear_velocity.length() > 1.5:
		var shape_query := PhysicsShapeQueryParameters3D.new()
		var probe := SphereShape3D.new()
		probe.radius = 0.75
		shape_query.shape = probe
		shape_query.transform = Transform3D(Basis.IDENTITY, body.global_position)
		shape_query.collision_mask = LAYER_FROZEN | LAYER_AWAKE
		shape_query.exclude = [body.get_rid()]
		for result in get_world_3d().direct_space_state.intersect_shape(shape_query, 8):
			var collider: Object = result["collider"]
			if collider.has_meta("piece_id"):
				var piece: Dictionary = _piece_by_id(int(collider.get_meta("piece_id")))
				var key: String = "wreck_%d" % int(piece.get("id", 0))
				if not piece.is_empty() and int(hit_cooldown.get(key, 0)) < Time.get_ticks_msec():
					hit_cooldown[key] = Time.get_ticks_msec() + 450
					var dmg: float = Damage.impact_damage(body.mass, float(piece["mass"]), body.linear_velocity, Vector3.ZERO, body.linear_velocity, 0.5, float(Materials.get_mat(piece["mat"])["toughness"])) * 4.5
					apply_damage(piece, dmg, piece["body"].global_position, body.linear_velocity.normalized())
					if dmg > 40.0:
						_hit_stop()
	# Swept hit test against frozen pieces for fast projectiles.
	if proj["kind"] in ["cannon", "bomb"] and body.linear_velocity.length() > 3.0:
		var from: Vector3 = proj["prev_pos"]
		var to: Vector3 = body.global_position + body.linear_velocity.normalized() * float(proj["radius"])
		var query := PhysicsRayQueryParameters3D.create(from, to, LAYER_FROZEN | LAYER_AWAKE, [body.get_rid()])
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit["collider"].has_meta("piece_id"):
			var piece: Dictionary = _piece_by_id(int(hit["collider"].get_meta("piece_id")))
			if not piece.is_empty() and not proj["hit_ids"].has(piece["id"]):
				proj["hit_ids"][piece["id"]] = true
				var area: float = PI * float(proj["radius"]) * float(proj["radius"])
				var dmg: float = Damage.impact_damage(body.mass, float(piece["mass"]), body.linear_velocity, Vector3.ZERO, hit["normal"], area, float(Materials.get_mat(piece["mat"])["toughness"]))
				var dir2: Vector3 = body.linear_velocity.normalized()
				if "--self-test" in OS.get_cmdline_user_args():
					print("SELFTEST projectile hit ", piece["mat"], " dmg=", dmg, " integrity=", piece["integrity"])
				apply_damage(piece, dmg, hit["position"], dir2)
				if dmg > 55.0:
					_hit_stop()
				cam_shake = minf(cam_shake + dmg * 0.0012, 0.4)
				# Penetration budget: breaking spends energy, then the ball drops.
				proj["budget"] = float(proj["budget"]) - float(piece["max_integrity"]) * 55.0
				if float(proj["budget"]) <= 0.0:
					body.linear_velocity = body.linear_velocity * 0.22 + Vector3(0, -1.5, 0)
				else:
					var keep: float = clampf(sqrt(float(proj["budget"]) / maxf(0.5 * body.mass * 400.0, 1.0)), 0.35, 0.92)
					body.linear_velocity = body.linear_velocity * keep
	proj["prev_pos"] = body.global_position
	if float(proj["timer"]) <= 0.0:
		_remove_projectile(proj)

func _remove_projectile(proj: Dictionary) -> void:
	if proj.has("cleanup"):
		for node in proj["cleanup"]:
			if is_instance_valid(node):
				node.queue_free()
	if proj.has("joint") and is_instance_valid(proj["joint"]):
		proj["joint"].queue_free()
	if proj.has("chain") and is_instance_valid(proj["chain"]):
		proj["chain"].queue_free()
	if is_instance_valid(proj["body"]):
		proj["body"].queue_free()
	projectiles.erase(proj)

# ---------------------------------------------------------------- input

func _screen_ray(screen_pos: Vector2) -> Dictionary:
	var from: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 80.0, LAYER_GROUND | LAYER_FROZEN | LAYER_AWAKE)
	return get_world_3d().direct_space_state.intersect_ray(query)

func _aim_from_drag(drag: Vector2) -> Vector3:
	var power: float = clampf(drag.length() / 260.0, 0.0, 1.0)
	var speed: float = lerpf(13.0, 30.0, power)
	var elevation: float = clampf(0.62 - drag.y / 700.0, 0.18, 1.05)
	var azimuth: float = clampf(drag.x / 900.0, -0.45, 0.45)
	var dir := Vector3(cos(elevation) * cos(azimuth), sin(elevation), cos(elevation) * sin(azimuth))
	return dir * speed

func _show_aim_dots(origin: Vector3, velocity: Vector3) -> void:
	var pos: Vector3 = origin
	var vel: Vector3 = velocity
	var step: float = 0.09
	for i in ui["aim_dots"].size():
		vel.y -= GRAVITY * step
		pos += vel * step
		var dot: MeshInstance3D = ui["aim_dots"][i]
		dot.position = pos
		dot.visible = pos.y > 0.05

func _hide_aim_dots() -> void:
	for dot in ui["aim_dots"]:
		dot.visible = false

func _ballistic_to(target: Vector3) -> Vector3:
	var delta_pos: Vector3 = target - cannon_muzzle
	var flight: float = clampf(delta_pos.length() / 20.0, 0.45, 1.15)
	var velocity: Vector3 = delta_pos / flight
	velocity.y += 0.5 * GRAVITY * flight
	return velocity

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		cam_target_dist = clampf(cam_target_dist - 1.2, 5.0, 38.0)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		cam_target_dist = clampf(cam_target_dist + 1.2, 5.0, 38.0)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _set_tool("cannon")
			KEY_2: _set_tool("bomb")
			KEY_3: _set_tool("wreck")
			KEY_R: reset_structure()
			KEY_SPACE: _toggle_slow()
			KEY_TAB: _toggle_stress()
			KEY_F: ui["perf"].visible = not ui["perf"].visible
			KEY_ESCAPE: _close_panels()
		return
	if replay_active:
		if event is InputEventScreenDrag and touches.size() <= 1:
			cam_target_yaw -= event.relative.x * 0.006
			cam_target_pitch = clampf(cam_target_pitch + event.relative.y * 0.005, 0.09, 1.35)
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = {"pos": event.position, "start": event.position, "time": Time.get_ticks_msec()}
			if touches.size() == 2:
				aim_active = false
				_hide_aim_dots()
				gesture_lock = ""
				var points: Array = touches.values()
				pinch_start_dist = points[0]["pos"].distance_to(points[1]["pos"])
				pinch_start_cam_dist = cam_target_dist
				pan_last_mid = (points[0]["pos"] + points[1]["pos"]) / 2.0
			elif touches.size() == 1:
				aim_start = event.position
				aim_current = event.position
				if mode == "destroy" and tool in ["cannon", "bomb"]:
					aim_active = true
				if mode == "destroy" and tool == "wreck":
					wreck_drag_start = event.position
					var hit: Dictionary = _screen_ray(event.position)
					wreck_target = hit.get("position", Vector3.ZERO)
					wreck_active = true
		else:
			var was_single: bool = touches.size() == 1
			var start_info: Dictionary = touches.get(event.index, {})
			touches.erase(event.index)
			if touches.is_empty():
				gesture_lock = ""
			if was_single and not start_info.is_empty():
				_handle_release(event.position, start_info)
			aim_active = false
			_hide_aim_dots()
	elif event is InputEventScreenDrag:
		if touches.has(event.index):
			touches[event.index]["pos"] = event.position
		if touches.size() >= 2:
			var points: Array = touches.values()
			var dist: float = points[0]["pos"].distance_to(points[1]["pos"])
			var mid: Vector2 = (points[0]["pos"] + points[1]["pos"]) / 2.0
			if gesture_lock == "":
				if absf(dist - pinch_start_dist) > 18.0:
					gesture_lock = "pinch"
				elif mid.distance_to(pan_last_mid) > 14.0:
					gesture_lock = "pan"
			if gesture_lock == "pinch" and pinch_start_dist > 1.0:
				cam_target_dist = clampf(pinch_start_cam_dist * pinch_start_dist / maxf(dist, 1.0), 5.0, 38.0)
			elif gesture_lock == "pan":
				var delta_mid: Vector2 = mid - pan_last_mid
				var right: Vector3 = camera.global_transform.basis.x
				right.y = 0
				var forward: Vector3 = -camera.global_transform.basis.z
				forward.y = 0
				cam_target_focus -= right.normalized() * delta_mid.x * 0.02
				cam_target_focus += forward.normalized() * delta_mid.y * 0.02
				cam_target_focus.x = clampf(cam_target_focus.x, -8.0, 8.0)
				cam_target_focus.z = clampf(cam_target_focus.z, -8.0, 8.0)
			pan_last_mid = mid
		elif touches.size() == 1:
			if mode == "orbit":
				cam_target_yaw -= event.relative.x * 0.007
				cam_target_pitch = clampf(cam_target_pitch + event.relative.y * 0.006, 0.09, 1.35)
			elif aim_active:
				aim_current = event.position
				var drag: Vector2 = aim_start - aim_current
				if drag.length() > 24.0:
					aim_velocity = _aim_from_drag(drag)
					_show_aim_dots(cannon_muzzle, aim_velocity)
				else:
					_hide_aim_dots()

func _handle_release(screen_pos: Vector2, start_info: Dictionary) -> void:
	var drag: Vector2 = start_info["start"] - screen_pos
	var duration: int = Time.get_ticks_msec() - int(start_info["time"])
	var is_tap: bool = duration < 280 and drag.length() < 18.0
	if mode == "build":
		if is_tap:
			_builder_place(screen_pos)
		return
	if mode != "destroy":
		return
	if tool == "wreck":
		if wreck_active:
			var pull: float = clampf(0.55 + (screen_pos.y - wreck_drag_start.y) / 300.0, 0.25, 1.15)
			launch_wrecking(wreck_target, pull)
			wreck_active = false
		return
	if is_tap:
		var hit: Dictionary = _screen_ray(screen_pos)
		var target: Vector3 = hit.get("position", Vector3(0, 1, 0))
		if tool == "bomb":
			place_bomb(target)
		else:
			fire_cannon(_ballistic_to(target))
	elif drag.length() > 30.0:
		var velocity: Vector3 = _aim_from_drag(drag)
		if tool == "bomb":
			throw_bomb(velocity * 0.82)
		else:
			fire_cannon(velocity)

# ---------------------------------------------------------------- loop

func _physics_process(delta: float) -> void:
	frame_counter += 1
	if solver_queued:
		solver_queued = false
		_run_support_solver()
	for i in range(pending_wake.size() - 1, -1, -1):
		pending_wake[i]["timer"] = float(pending_wake[i]["timer"]) - delta
		if float(pending_wake[i]["timer"]) <= 0.0:
			var piece: Dictionary = pending_wake[i]["piece"]
			pending_wake.remove_at(i)
			if piece["state"] == "frozen":
				_wake_piece(piece)
				solver_queued = true
	for i in range(barrel_queue.size() - 1, -1, -1):
		barrel_queue[i]["timer"] = float(barrel_queue[i]["timer"]) - delta
		if float(barrel_queue[i]["timer"]) <= 0.0:
			var item: Dictionary = barrel_queue[i]
			barrel_queue.remove_at(i)
			save["barrel_chains"] = int(save.get("barrel_chains", 0)) + 1
			explode(item["pos"], float(item["radius"]))
	for proj in projectiles.duplicate():
		_update_projectile(proj, delta)
	for piece in pieces:
		if piece["state"] == "awake" and is_instance_valid(piece["body"]):
			piece["prev_vel"] = piece["body"].linear_velocity
			if piece["body"].global_position.y < -6.0:
				piece["body"].freeze = true
				piece["state"] = "gone"
				piece["body"].visible = false
	# Debris cap: remove oldest resting pieces first.
	var awake_count: int = 0
	for piece in pieces:
		if piece["state"] == "awake":
			awake_count += 1
	if awake_count > 150:
		for piece in pieces:
			if awake_count <= 140:
				break
			if piece["state"] == "awake" and piece["body"].sleeping:
				_spawn_dust(piece["body"].global_position, Color(0.8, 0.8, 0.8), 0.6)
				piece["state"] = "gone"
				piece["body"].visible = false
				piece["body"].collision_layer = 0
				piece["body"].collision_mask = 0
				awake_count -= 1
	if replay_recording and not replay_active and frame_counter % 2 == 0:
		_record_replay_frame()

func _process(delta: float) -> void:
	cam_yaw = lerpf(cam_yaw, cam_target_yaw, 1.0 - pow(0.001, delta))
	cam_pitch = lerpf(cam_pitch, cam_target_pitch, 1.0 - pow(0.001, delta))
	cam_dist = lerpf(cam_dist, cam_target_dist, 1.0 - pow(0.001, delta))
	cam_focus = cam_focus.lerp(cam_target_focus, 1.0 - pow(0.001, delta))
	cam_shake = maxf(cam_shake - delta * 1.8, 0.0)
	var shake_amount: float = cam_shake * float(settings.get("shake", 1.0))
	var offset := Vector3(
		sin(cam_yaw) * cos(cam_pitch),
		sin(cam_pitch),
		cos(cam_yaw) * cos(cam_pitch)) * cam_dist
	camera.position = cam_focus + offset + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake_amount * 0.12
	camera.look_at(cam_focus, Vector3.UP)
	if cannon_prop != null:
		cannon_prop.rotation.y = clampf(-cam_yaw * 0.25, -0.5, 0.5)
	for i in range(effects_live.size() - 1, -1, -1):
		var effect: Dictionary = effects_live[i]
		effect["timer"] = float(effect["timer"]) - delta
		if effect.has("grow") and is_instance_valid(effect["node"]):
			var s: float = 1.0 + (0.45 - float(effect["timer"])) * float(effect["grow"])
			effect["node"].scale = Vector3(s, 1, s)
		if float(effect["timer"]) <= 0.0:
			if is_instance_valid(effect.get("node")):
				effect["node"].queue_free()
			effects_live.remove_at(i)
	if replay_active and replay_playing:
		replay_index += delta * 30.0
		if replay_index >= replay_frames.size() - 1:
			replay_index = replay_frames.size() - 1
			replay_playing = false
		ui["scrub"].value = replay_index / maxf(replay_frames.size() - 1, 1)
		_apply_replay_frame()
	perf_timer -= delta
	if perf_timer <= 0.0:
		perf_timer = 0.25
		if ui["perf"].visible:
			var awake: int = 0
			for piece in pieces:
				if piece["state"] == "awake":
					awake += 1
			ui["perf"].text = "FPS %d  bodies %d awake %d  draw %d\n%s | %s | %s | DPI %d safe %s" % [
				Engine.get_frames_per_second(), pieces.size(), awake,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				"DEBUG" if OS.is_debug_build() else "RELEASE",
				RenderingServer.get_current_rendering_method(),
				str(ProjectSettings.get_setting("physics/3d/physics_engine", "?")),
				DisplayServer.screen_get_dpi(), str(DisplayServer.get_display_safe_area())]

func _apply_safe_area() -> void:
	if not ui.has("bars"):
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var window_size: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var inset := Vector4(24, 12, 24, 12)
	if window_size.x > 0 and window_size.y > 0 and safe.size.x > 0:
		var sx: float = viewport_size.x / float(window_size.x)
		var sy: float = viewport_size.y / float(window_size.y)
		inset.x = maxf(24.0, float(safe.position.x) * sx)
		inset.y = maxf(12.0, float(safe.position.y) * sy)
		inset.z = maxf(24.0, float(window_size.x - safe.end.x) * sx)
		inset.w = maxf(12.0, float(window_size.y - safe.end.y) * sy)
	for entry in ui["bars"]:
		var bar: HBoxContainer = entry["bar"]
		var base: Vector4 = entry["base"]
		var left_extra: float = inset.x - 24.0 if float(entry["al"]) < 0.4 else 0.0
		var right_extra: float = inset.z - 24.0 if float(entry["ar"]) > 0.6 else 0.0
		var top_extra: float = inset.y - 12.0 if float(entry["at"]) < 0.4 else 0.0
		var bottom_extra: float = inset.w - 12.0 if float(entry["ab"]) > 0.6 else 0.0
		bar.offset_left = base.x + left_extra
		bar.offset_right = base.z - right_extra
		bar.offset_top = base.y + top_extra
		bar.offset_bottom = base.w - bottom_extra

# ---------------------------------------------------------------- panels

func _close_panels() -> void:
	for key in panels:
		panels[key]["panel"].visible = false

func _toggle_panel(panel_name: String, force_open: bool = false) -> void:
	var panel: PanelContainer = panels[panel_name]["panel"]
	var opening: bool = force_open or not panel.visible
	_close_panels()
	if not opening:
		return
	var box: VBoxContainer = panels[panel_name]["box"]
	for child in box.get_children():
		child.queue_free()
	match panel_name:
		"spawn": _fill_spawn_panel(box)
		"contracts": _fill_contracts_panel(box)
		"pause": _fill_pause_panel(box)
		"builder": _fill_builder_panel(box)
		"settings": _fill_settings_panel(box)
	panel.visible = true

func _fill_spawn_panel(box: VBoxContainer) -> void:
	_make_label(_t("spawn"), box, 26)
	for i in Recipes.NAMES.size():
		var index: int = i
		_make_button(Recipes.NAMES[i], box, func() -> void:
			contract_active = false
			spawn_structure(index)
			_close_panels()
			_show_toast(Recipes.NAMES[index]), Vector2(440, 52))
	_make_button("Close", box, func() -> void: _close_panels(), Vector2(440, 48))

const CONTRACTS := [
	{"name": "First Shatter", "recipe": 0, "goal": 50, "shots": 2},
	{"name": "Barrel Chain", "recipe": 1, "goal": 55, "shots": 2},
	{"name": "Wall Breaker", "recipe": 2, "goal": 40, "shots": 3},
	{"name": "Tower Drop", "recipe": 3, "goal": 55, "shots": 3},
	{"name": "Bridge Out", "recipe": 4, "goal": 50, "shots": 2},
	{"name": "House Party", "recipe": 6, "goal": 55, "shots": 4},
	{"name": "Car Crusher", "recipe": 7, "goal": 50, "shots": 3},
	{"name": "Glass Master", "recipe": 0, "goal": 75, "shots": 2},
	{"name": "Tower Wrecker", "recipe": 3, "goal": 65, "shots": 2},
	{"name": "Total Demolition", "recipe": 6, "goal": 75, "shots": 3},
]

func _fill_contracts_panel(box: VBoxContainer) -> void:
	_make_label(_t("contracts"), box, 26)
	_make_label("Stars reward efficiency. Failing costs nothing.", box, 15)
	var stars: Dictionary = save.get("contract_stars", {})
	for i in CONTRACTS.size():
		var index: int = i
		var item: Dictionary = CONTRACTS[i]
		var earned: int = int(stars.get(str(i), 0))
		var label: String = "%s  %d%% in %d shots  %s" % [item["name"], item["goal"], item["shots"], "*".repeat(earned)]
		_make_button(label, box, func() -> void: _start_contract(index), Vector2(460, 50))
	_make_button("Sandbox, no goals", box, func() -> void:
		contract_active = false
		_close_panels()
		_refresh_ui(), Vector2(460, 48))

func _start_contract(index: int) -> void:
	contract = CONTRACTS[index].duplicate()
	contract["index"] = index
	contract_active = true
	spawn_structure(int(contract["recipe"]))
	_close_panels()
	_show_toast("%s: %d%% in %d shots" % [contract["name"], contract["goal"], contract["shots"]])
	_refresh_ui()

func _check_contract() -> void:
	if not contract_active:
		return
	var percent: float = destroyed_mass / maxf(total_mass, 0.01) * 100.0
	if percent >= float(contract["goal"]):
		var stars_earned: int = 1
		if shots_fired <= int(contract["shots"]):
			stars_earned = 2
		if shots_fired < int(contract["shots"]):
			stars_earned = 3
		var stars: Dictionary = save.get("contract_stars", {})
		var key: String = str(contract["index"])
		if stars_earned > int(stars.get(key, 0)):
			stars[key] = stars_earned
			save["contract_stars"] = stars
			_store_save()
		_show_toast("Contract complete: %s" % "*".repeat(stars_earned))
		audio.play("beep", -6, 1.4)
		contract_active = false
	elif shots_fired > int(contract["shots"]) + 2:
		_show_toast("Out of shots. Reset and try a better weak point.")
		contract_active = false
	_refresh_ui()

func _fill_pause_panel(box: VBoxContainer) -> void:
	_make_label("RUBBLE LAB", box, 30)
	_make_label("Miniature demolition. No timers, no fail state in Sandbox.", box, 15)
	_make_label("Total score %d   Glass %d   Barrels %d" % [int(save.get("total_score", 0)) + score, int(save.get("glass_broken", 0)), int(save.get("barrel_chains", 0))], box, 16)
	_make_button("Resume", box, func() -> void: _close_panels(), Vector2(440, 52))
	_make_button("Settings", box, func() -> void: _toggle_panel("settings", true), Vector2(440, 52))
	_make_button("Ball colour", box, func() -> void:
		save["ball_color"] = (int(save.get("ball_color", 0)) + 1) % BALL_COLORS.size()
		_store_save()
		_show_toast("Ball colour %d" % (int(save["ball_color"]) + 1)), Vector2(440, 52))
	_make_button("Perf overlay", box, func() -> void:
		ui["perf"].visible = not ui["perf"].visible
		_close_panels(), Vector2(440, 52))
	_make_label("Collects nothing. Works offline. MIT licence.", box, 14)

func _fill_settings_panel(box: VBoxContainer) -> void:
	_make_label("Settings", box, 26)
	_make_button("Shake: %s" % ("on" if float(settings.get("shake", 1.0)) > 0.0 else "off"), box, func() -> void:
		settings["shake"] = 0.0 if float(settings.get("shake", 1.0)) > 0.0 else 1.0
		_store_save()
		_toggle_panel("settings", true), Vector2(440, 50))
	_make_button("Haptics: %s" % ("on" if settings.get("haptics", true) else "off"), box, func() -> void:
		settings["haptics"] = not settings.get("haptics", true)
		_store_save()
		_toggle_panel("settings", true), Vector2(440, 50))
	_make_button("Explosion flash: %s" % ("on" if settings.get("flash", true) else "off"), box, func() -> void:
		settings["flash"] = not settings.get("flash", true)
		_store_save()
		_toggle_panel("settings", true), Vector2(440, 50))
	_make_button("Auto slow motion: %s" % ("on" if settings.get("auto_slow", true) else "off"), box, func() -> void:
		settings["auto_slow"] = not settings.get("auto_slow", true)
		_store_save()
		_toggle_panel("settings", true), Vector2(440, 50))
	_make_button("Quality: %s" % ["Low", "Medium", "High"][int(settings.get("quality", 2))], box, func() -> void:
		settings["quality"] = (int(settings.get("quality", 2)) + 1) % 3
		_apply_quality()
		_store_save()
		_toggle_panel("settings", true), Vector2(440, 50))
	_make_button("Language: %s" % ("Indonesia" if settings.get("language", "en") == "id" else "English"), box, func() -> void:
		settings["language"] = "id" if settings.get("language", "en") == "en" else "en"
		_store_save()
		_refresh_ui()
		_toggle_panel("settings", true), Vector2(440, 50))
	_make_button("Back", box, func() -> void: _toggle_panel("pause", true), Vector2(440, 48))

# ---------------------------------------------------------------- builder

const BUILDER_TYPES := {
	"brick": Vector3(0.9, 0.45, 0.45),
	"wood": Vector3(1.4, 0.22, 0.5),
	"glass": Vector3(1.0, 1.0, 0.06),
	"concrete": Vector3(0.4, 1.2, 0.4),
	"steel": Vector3(1.8, 0.22, 0.3),
	"barrel": Vector3(0.5, 0.7, 0.5),
}

func _fill_builder_panel(box: VBoxContainer) -> void:
	_make_label("Builder", box, 26)
	_make_label("Pick a piece, close this panel, tap the pad to place it. Pieces stack on the grid.", box, 15)
	for type_name in BUILDER_TYPES.keys():
		var chosen: String = type_name
		_make_button("%s%s" % [chosen.capitalize(), "  (selected)" if chosen == builder_type else ""], box, func() -> void:
			builder_type = chosen
			_close_panels()
			_show_toast("Tap the pad to place %s" % chosen), Vector2(440, 48))
	_make_button("Rotate piece 90 degrees", box, func() -> void:
		builder_rot += PI / 2.0
		_show_toast("Rotated"), Vector2(440, 48))
	_make_button("Undo last piece", box, func() -> void:
		if not builder_specs.is_empty():
			builder_specs.pop_back()
			spawn_structure(current_recipe, builder_specs.duplicate(true))
		_close_panels(), Vector2(440, 48))
	_make_button("Clear build", box, func() -> void:
		builder_specs.clear()
		spawn_structure(0, [])
		structure_name = "Your Build"
		_close_panels(), Vector2(440, 48))
	_make_button("Copy blueprint code", box, func() -> void:
		var code: String = _blueprint_encode()
		DisplayServer.clipboard_set(code)
		_show_toast("Blueprint copied, %d chars" % code.length()), Vector2(440, 48))
	var code_edit := LineEdit.new()
	code_edit.placeholder_text = "Paste a blueprint code"
	code_edit.custom_minimum_size = Vector2(440, 48)
	box.add_child(code_edit)
	_make_button("Load blueprint code", box, func() -> void:
		if _blueprint_decode(code_edit.text.strip_edges()):
			_close_panels()
			_show_toast("Blueprint loaded")
		else:
			_show_toast("That code did not parse"), Vector2(440, 48))
	_make_button("Close", box, func() -> void: _close_panels(), Vector2(440, 48))

func _builder_place(screen_pos: Vector2) -> void:
	var hit: Dictionary = _screen_ray(screen_pos)
	if hit.is_empty():
		return
	var point: Vector3 = hit["position"]
	var size: Vector3 = BUILDER_TYPES[builder_type]
	var placed_size: Vector3 = size
	if absf(sin(builder_rot)) > 0.5:
		placed_size = Vector3(size.z, size.y, size.x)
	var pos := Vector3(roundf(point.x * 2.0) / 2.0, point.y + placed_size.y / 2.0, roundf(point.z * 2.0) / 2.0)
	pos.x = clampf(pos.x, -5.5, 5.5)
	pos.z = clampf(pos.z, -3.8, 3.8)
	if builder_specs.is_empty() and structure_name != "Your Build":
		builder_specs.clear()
	var spec: Dictionary = {"p": pos, "s": size, "m": builder_type, "r": builder_rot, "t": ["barrel"] if builder_type == "barrel" else []}
	builder_specs.append(spec)
	spawn_structure(current_recipe, builder_specs.duplicate(true))
	audio.play("click", -12, 1.1)

func _blueprint_encode() -> String:
	var rows: Array = []
	for spec in builder_specs:
		var p: Vector3 = spec["p"]
		rows.append([spec["m"], snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(float(spec["r"]), 0.01)])
	return Marshalls.utf8_to_base64(JSON.stringify(rows))

func _blueprint_decode(code: String) -> bool:
	if code.is_empty():
		return false
	var text: String = Marshalls.base64_to_utf8(code)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Array:
		return false
	var specs: Array = []
	for row in parsed:
		if not row is Array or row.size() < 5:
			return false
		var type_name: String = str(row[0])
		if not BUILDER_TYPES.has(type_name):
			return false
		specs.append({"p": Vector3(float(row[1]), float(row[2]), float(row[3])), "s": BUILDER_TYPES[type_name], "m": type_name, "r": float(row[4]), "t": ["barrel"] if type_name == "barrel" else []})
	builder_specs = specs
	spawn_structure(current_recipe, specs.duplicate(true))
	return true

# ---------------------------------------------------------------- replay

func _record_replay_frame() -> void:
	var frame: Dictionary = {}
	for piece in pieces:
		if piece["state"] != "gone" and is_instance_valid(piece["body"]):
			frame[piece["id"]] = piece["body"].global_transform
	replay_frames.append(frame)
	if replay_frames.size() > 240:
		replay_frames.pop_front()

func _start_replay() -> void:
	if replay_frames.size() < 10:
		_show_toast("Break something first, then replay it")
		return
	replay_snapshot = {"score": score, "destroyed": destroyed_mass, "shots": shots_fired, "pieces": {}}
	for piece in pieces:
		replay_snapshot["pieces"][piece["id"]] = {
			"transform": piece["body"].global_transform,
			"vel": piece["body"].linear_velocity,
			"ang": piece["body"].angular_velocity,
			"state": piece["state"],
			"integrity": piece["integrity"],
			"scored": piece["scored"],
			"visible": piece["body"].visible,
		}
		piece["body"].freeze = true
	replay_active = true
	replay_playing = true
	replay_index = 0.0
	ui["replay_bar"].visible = true
	_show_toast("Replay. Drag to orbit, scrub the collapse.")

func _apply_replay_frame() -> void:
	if replay_frames.is_empty():
		return
	var index: int = clampi(int(replay_index), 0, replay_frames.size() - 1)
	var frame: Dictionary = replay_frames[index]
	for piece in pieces:
		if frame.has(piece["id"]) and is_instance_valid(piece["body"]):
			piece["body"].global_transform = frame[piece["id"]]
			piece["body"].visible = true

func _exit_replay() -> void:
	if not replay_active:
		return
	replay_active = false
	replay_playing = false
	ui["replay_bar"].visible = false
	score = int(replay_snapshot.get("score", score))
	destroyed_mass = float(replay_snapshot.get("destroyed", destroyed_mass))
	shots_fired = int(replay_snapshot.get("shots", shots_fired))
	var saved_pieces: Dictionary = replay_snapshot.get("pieces", {})
	for piece in pieces:
		if saved_pieces.has(piece["id"]):
			var state: Dictionary = saved_pieces[piece["id"]]
			piece["body"].global_transform = state["transform"]
			piece["state"] = state["state"]
			piece["integrity"] = state["integrity"]
			piece["scored"] = state["scored"]
			piece["body"].visible = state["visible"]
			piece["body"].freeze = piece["state"] == "frozen" or piece["state"] == "gone"
			piece["body"].linear_velocity = state["vel"]
			piece["body"].angular_velocity = state["ang"]
	_build_links()
	_apply_stress_tints()
	_refresh_ui()
	_show_toast("Back to the live world")

func _run_screenshot(path: String) -> void:
	spawn_structure(3)
	for i in 20:
		await get_tree().process_frame
	fire_cannon(_ballistic_to(Vector3(0, 1.2, 0)))
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(path)
	print("SCREENSHOT ", path, " ", image.get_size())
	get_tree().quit(0)

# ---------------------------------------------------------------- self test

func _run_self_test() -> void:
	var failures: Array[String] = []
	# Damage model sanity
	var direct: float = Damage.impact_damage(60, 28, Vector3(22, 0, 0), Vector3.ZERO, Vector3(-1, 0, 0), 0.16, 1.0)
	var glancing: float = Damage.impact_damage(60, 28, Vector3(22, 0, 0), Vector3.ZERO, Vector3(0, 1, 0), 0.16, 1.0)
	if direct < 60.0:
		failures.append("cannon damage too low: %f" % direct)
	if glancing > direct * 0.2:
		failures.append("glancing hit not weak enough")
	# Save roundtrip and corrupt recovery
	var data: Dictionary = SaveGame.defaults()
	data["total_score"] = 4242
	if not SaveGame.store(data):
		failures.append("save store failed")
	if int(SaveGame.load_save().get("total_score", 0)) != 4242:
		failures.append("save load mismatch")
	var corrupt := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	corrupt.store_string("{not json")
	corrupt.close()
	if int(SaveGame.load_save().get("total_score", 0)) != 4242:
		failures.append("corrupt save did not recover from backup")
	# Blueprint roundtrip
	builder_specs = [{"p": Vector3(0, 0.25, 0), "s": BUILDER_TYPES["brick"], "m": "brick", "r": 0.0, "t": []}]
	var code: String = _blueprint_encode()
	builder_specs.clear()
	if not _blueprint_decode(code) or builder_specs.size() != 1:
		failures.append("blueprint roundtrip failed")
	# Live collapse: wall, cannon at the weak brick, watch physics
	spawn_structure(2)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var standing_percent: float = destroyed_mass / maxf(total_mass, 0.01)
	fire_cannon(_ballistic_to(Vector3(0, 0.5, -0.5)))
	for i in 240:
		await get_tree().physics_frame
	var percent: float = destroyed_mass / maxf(total_mass, 0.01) * 100.0
	var awake: int = 0
	var floating: int = 0
	for piece in pieces:
		if piece["state"] == "awake":
			awake += 1
		if piece["state"] == "frozen" and piece["body"].global_position.y > 2.6 and percent > 30.0:
			floating += 1
	print("SELFTEST wall standing=", standing_percent, " destroyed_percent=", percent, " awake=", awake, " pieces=", pieces.size())
	if percent < 1.0 or awake < 1:
		failures.append("cannon barely damaged the wall: %f percent" % percent)
	# Explosion and wrecking ball smoke test
	spawn_structure(1)
	await get_tree().physics_frame
	explode(Vector3(1.0, 0.6, 0), 4.2)
	for i in 120:
		await get_tree().physics_frame
	var crate_percent: float = destroyed_mass / maxf(total_mass, 0.01) * 100.0
	print("SELFTEST crates destroyed_percent=", crate_percent)
	if crate_percent < 25.0:
		failures.append("explosion too weak: %f percent" % crate_percent)
	spawn_structure(3)
	await get_tree().physics_frame
	launch_wrecking(Vector3(0, 2.0, 0), 0.8)
	for i in 180:
		await get_tree().physics_frame
	print("SELFTEST tower destroyed_percent=", destroyed_mass / maxf(total_mass, 0.01) * 100.0)
	# Replay smoke test
	_start_replay()
	if replay_active:
		replay_index = 5
		_apply_replay_frame()
		_exit_replay()
		if replay_active:
			failures.append("replay did not exit")
	if failures.is_empty():
		print("SELFTEST PASS")
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("SELFTEST FAIL: ", failure)
		get_tree().quit(1)
