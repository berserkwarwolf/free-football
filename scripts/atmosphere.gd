class_name Atmosphere
extends Node3D
## Sky, sun, skylight, distance haze, mountains, stadium light beams and rain.
## Everything is generated locally. Fields computed once at start-up stay static.

const NAMES := ["Estadio al anochecer", "Día", "Atardecer", "Noche", "Lluvia"]
const PRESETS := [
	{ # Closed stadium at dusk: violet shade, warm light through the arcade
		"zenith": Color("#2b2a78"), "horizon": Color("#d8789a"), "ground": Color("#4a4a70"),
		"cloud": Color("#f0a0a8"), "cloud_dark": Color("#5a4690"), "coverage": 0.50, "stars": 0.0,
		"sun_angles": Vector3(-43, 38, 0), "sun": Color("#ffe2bd"), "sun_energy": 1.10, "sky_light": 1.18,
		"haze": 0.0030, "glow_tint": Color("#ff9d88"), "alpenglow": 0.6, "lamps": 0.7, "wet": 0.0, "fog": 0.0046,
		"contrast": 1.08, "saturation": 1.12, "exposure": 1.0,
		"arena": true, "ambient": Color("#9a92e0"), "ambient_mix": 0.25, "rim": Color("#ffb48c"), "rim_power": 1.0,
		"arena_shade": Color("#2c2c62"), "arena_mist": Color("#6474cc"), "arch_low": Color("#ff8a5c"), "arch_high": Color("#f0607c"),
		"turf_light": Color("#63803a"), "turf_dark": Color("#355c31"),
	},
	{ # Clear afternoon
		"zenith": Color("#2f6fb8"), "horizon": Color("#b9d3e6"), "ground": Color("#66705c"),
		"cloud": Color("#ffffff"), "cloud_dark": Color("#8fa3b5"), "coverage": 0.50, "stars": 0.0,
		"sun_angles": Vector3(-52, 31, 0), "sun": Color("#fff0d6"), "sun_energy": 1.20, "sky_light": 0.85,
		"haze": 0.0019, "glow_tint": Color("#fff0d6"), "alpenglow": 0.0, "lamps": 0.0, "wet": 0.0, "fog": 0.0,
		"arena": false, "ambient": Color("#8fa4e6"), "ambient_mix": 0.45, "rim": Color("#fff0cc"), "rim_power": 0.6,
		"arena_shade": Color("#3a4a78"), "arena_mist": Color("#7f98d8"), "arch_low": Color("#ffd9a0"), "arch_high": Color("#e0b0a0"),
		"turf_light": Color("#5f8438"), "turf_dark": Color("#356330"),
		"contrast": 1.04, "saturation": 1.0, "exposure": 1.0,
	},
	{ # Low sun: long shadows and alpenglow on the snow
		"zenith": Color("#31518f"), "horizon": Color("#f0a878"), "ground": Color("#6a5c50"),
		"cloud": Color("#ffc9a0"), "cloud_dark": Color("#75608a"), "coverage": 0.54, "stars": 0.0,
		"sun_angles": Vector3(-25, 62, 0), "sun": Color("#ffb878"), "sun_energy": 1.55, "sky_light": 1.10,
		"haze": 0.0024, "glow_tint": Color("#ff9d66"), "alpenglow": 1.0, "lamps": 0.35, "wet": 0.0, "fog": 0.0,
		"arena": false, "ambient": Color("#8a78c8"), "ambient_mix": 0.45, "rim": Color("#ffb070"), "rim_power": 1.1,
		"arena_shade": Color("#4a3560"), "arena_mist": Color("#a080c0"), "arch_low": Color("#ffa050"), "arch_high": Color("#e07060"),
		"turf_light": Color("#5a8a3c"), "turf_dark": Color("#356030"),
		"contrast": 1.05, "saturation": 1.08, "exposure": 1.0,
	},
	{ # Blue hour under floodlights
		"zenith": Color("#0a1738"), "horizon": Color("#3f5f98"), "ground": Color("#3a4a4c"),
		"cloud": Color("#4a5c86"), "cloud_dark": Color("#141d38"), "coverage": 0.46, "stars": 1.0,
		"sun_angles": Vector3(-79, 24, 0), "sun": Color("#eef4ff"), "sun_energy": 1.05, "sky_light": 0.85,
		"haze": 0.0030, "glow_tint": Color("#5874ad"), "alpenglow": 0.0, "lamps": 1.0, "wet": 0.0, "fog": 0.0038,
		"arena": true, "ambient": Color("#6f86e0"), "ambient_mix": 0.30, "rim": Color("#bcd6ff"), "rim_power": 0.9,
		"arena_shade": Color("#161a48"), "arena_mist": Color("#4458b0"), "arch_low": Color("#ffb060"), "arch_high": Color("#c86a50"),
		"turf_light": Color("#4f7a3c"), "turf_dark": Color("#285634"),
		"contrast": 1.07, "saturation": 1.04, "exposure": 1.0,
	},
	{ # Overcast rain
		"zenith": Color("#5d6c79"), "horizon": Color("#97a5ae"), "ground": Color("#5d665c"),
		"cloud": Color("#9aa6ae"), "cloud_dark": Color("#55616c"), "coverage": 0.12, "stars": 0.0,
		"sun_angles": Vector3(-64, 24, 0), "sun": Color("#dfe8ee"), "sun_energy": 0.75, "sky_light": 1.5,
		"haze": 0.0055, "glow_tint": Color("#a7b4bb"), "alpenglow": 0.0, "lamps": 0.75, "wet": 1.0, "fog": 0.0016,
		"arena": false, "ambient": Color("#93a5c4"), "ambient_mix": 0.55, "rim": Color("#d4e2f0"), "rim_power": 0.45,
		"arena_shade": Color("#38405a"), "arena_mist": Color("#7886a8"), "arch_low": Color("#ffd0a0"), "arch_high": Color("#c0a0a0"),
		"turf_light": Color("#5c7d40"), "turf_dark": Color("#365d36"),
		"contrast": 1.02, "saturation": 0.92, "exposure": 1.0,
	},
]

const POST_EXPOSURE := 0.76

const SKY_SHADER := """
shader_type sky;
uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 ground : source_color;
uniform vec3 cloud : source_color;
uniform vec3 cloud_dark : source_color;
uniform vec3 glow_tint : source_color;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float coverage = 0.5;
uniform float stars = 0.0;
uniform float sun_disc = 1.0;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	// Longer path through the air near the horizon: pale and warmer sunwards.
	float air = exp(-up * 5.5);
	vec3 c = mix(zenith, horizon, air);
	float toward = max(dot(d, sun_dir), 0.0);
	c += glow_tint * (pow(toward, 6.0) * 0.22 * air + pow(toward, 180.0) * 0.5) * sun_disc;
	c += glow_tint * smoothstep(0.9994, 0.9997, toward) * 5.0 * sun_disc;
	if (stars > 0.0) {
		vec2 g = d.xz / (d.y + 0.35) * 95.0;
		vec2 id = floor(g);
		float h = fract(sin(dot(id, vec2(12.99, 78.23))) * 4375.85);
		c += vec3(0.8, 0.9, 1.0) * stars * step(0.985, h) * smoothstep(0.35, 0.0, length(fract(g) - 0.5)) * up * 2.0;
	}
	// Thick cloud layer: density towards the sun approximates self-shadowing.
	vec2 uv = d.xz / (up + 0.16) * 0.12;
	float dens = texture(field, uv).r * 0.72 + texture(field, uv * 3.7 + 0.31).r * 0.28;
	float lit = texture(field, uv + sun_dir.xz * 0.022).r * 0.72 + 0.14;
	float a = smoothstep(coverage, coverage + 0.24, dens) * smoothstep(0.0, 0.10, d.y);
	vec3 body = mix(cloud, cloud_dark, clamp((lit - coverage) * 2.4, 0.0, 1.0));
	body += glow_tint * pow(toward, 10.0) * 0.35 * (1.0 - a);
	c = mix(c, mix(body, horizon, air * 0.55), a * 0.92);
	// Below the horizon: colour of the pitch, so skylight bounces green upwards.
	COLOR = mix(c, ground, smoothstep(0.0, -0.06, d.y));
}
"""

const MOUNTAIN_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform vec3 sun_dir;
uniform vec3 sun : source_color;
uniform vec3 sky_tint : source_color;
uniform vec3 haze_color : source_color;
uniform vec3 glow_tint : source_color;
uniform float sun_energy = 1.0;
uniform float haze = 0.002;
uniform float alpenglow = 0.0;
uniform float night = 0.0;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
varying vec3 world;
varying vec3 normal_w;
void vertex() { world = VERTEX; normal_w = NORMAL; }
void fragment() {
	float n = texture(field, world.xz * 0.013).r;
	float fine = texture(field, world.xz * 0.061 + world.y * 0.02).r;
	vec3 nn = normalize(normalize(normal_w) + vec3(n - 0.5, 0.0, fine - 0.5) * 0.55);
	float flat_ground = nn.y;
	vec3 grass = mix(vec3(0.075, 0.125, 0.045), vec3(0.13, 0.17, 0.065), n);
	vec3 rock = mix(vec3(0.13, 0.125, 0.125), vec3(0.27, 0.25, 0.235), fine);
	vec3 c = mix(rock, grass, smoothstep(0.60, 0.80, flat_ground) * smoothstep(48.0, 20.0, world.y + n * 22.0));
	// Snow settles on high ground, but only where the slope is gentle enough.
	float snow = smoothstep(30.0, 44.0, world.y + (n - 0.5) * 26.0) * smoothstep(0.42, 0.66, flat_ground);
	c = mix(c, vec3(0.80, 0.85, 0.92), snow);
	float direct = max(dot(nn, sun_dir), 0.0);
	vec3 light = sun * sun_energy * direct * (1.0 - night * 0.94) + sky_tint * (0.45 + 0.35 * nn.y);
	c *= light;
	// Alpenglow: the last light reddens the summits while valleys are in shade.
	float summit = smoothstep(22.0, 58.0, world.y);
	c = mix(c, c * vec3(1.55, 0.72, 0.62) + vec3(0.16, 0.035, 0.03) * snow * direct, alpenglow * summit);
	c *= mix(1.0, 0.62 + 0.38 * summit, alpenglow);
	// Atmospheric scattering: blue extinguishes faster, haze fills in with distance.
	float dist = length(world - CAMERA_POSITION_WORLD);
	vec3 keep = exp(-dist * haze * vec3(0.72, 0.95, 1.35));
	float toward = max(dot(normalize(world - CAMERA_POSITION_WORLD), sun_dir), 0.0);
	vec3 veil = haze_color + glow_tint * pow(toward, 5.0) * 0.25;
	ALBEDO = c * keep + veil * (1.0 - keep);
}
"""

const TREE_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform vec3 sun_dir;
uniform vec3 light : source_color;
uniform vec3 sky_tint : source_color;
uniform vec3 haze_color : source_color;
uniform float haze = 0.002;
varying vec3 tint;
varying float keep;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	tint = COLOR.rgb * (light * max(dot(n, sun_dir), 0.0) + sky_tint * (0.55 + 0.3 * n.y)) * mix(0.55, 1.0, UV.y);
	keep = exp(-length(w - CAMERA_POSITION_WORLD) * haze);
}
void fragment() { ALBEDO = mix(haze_color, tint, keep); }
"""

const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float strength = 1.0;
varying float along;
void vertex() { along = UV.y; }
void fragment() {
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	ALBEDO = vec3(0.75, 0.86, 1.0) * strength * rim * pow(1.0 - along, 1.7) * 0.24;
}
"""

const HALO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float strength = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float f = max(0.0, 1.0 - r);
	ALBEDO = vec3(0.80, 0.90, 1.0) * strength * (f * f * f * 0.75 + pow(f, 10.0));
}
"""

const RAIN_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 around;
varying float fade;
void vertex() {
	// All motion lives on the GPU: each streak wraps inside a box ahead of the camera.
	vec3 box = vec3(38.0, 15.0, 38.0);
	vec3 seed = INSTANCE_CUSTOM.xyz * box;
	seed.y -= TIME * (17.0 + INSTANCE_CUSTOM.w * 6.0);
	seed.x += TIME * 1.6;
	vec3 p = mod(seed - around, box) - box * 0.5 + around;
	vec3 side = normalize(cross(vec3(0.09, -1.0, 0.0), p - CAMERA_POSITION_WORLD));
	vec3 w = p + side * VERTEX.x * 0.011 + vec3(-0.09, 1.0, 0.0) * VERTEX.y * 0.46;
	fade = smoothstep(1.5, 5.0, length(p - CAMERA_POSITION_WORLD));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() { ALBEDO = vec3(0.78, 0.84, 0.90); ALPHA = 0.26 * fade; }
"""

var preset := 0
var field: ImageTexture
var sun: DirectionalLight3D
var environment: Environment
var _sky_material: ShaderMaterial
var _mountain_material: ShaderMaterial
var _tree_material: ShaderMaterial
var _beam_material: ShaderMaterial
var _halo_material: ShaderMaterial
var _rain_material: ShaderMaterial
var _rain: MultiMeshInstance3D
var _lights: Array[MeshInstance3D] = []
var _quality := 1

static func noise_image(size: int, frequency: float, seed_value: int, warp: float) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	if warp > 0.0:
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = warp
		noise.domain_warp_frequency = frequency * 0.8
		noise.domain_warp_fractal_octaves = 2
	return noise.get_seamless_image(size, size)

static func material(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func build() -> void:
	var clouds := noise_image(256, 0.012, 77, 28.0)
	clouds.generate_mipmaps()
	field = ImageTexture.create_from_image(clouds)
	_sky_material = material(SKY_SHADER)
	_sky_material.set_shader_parameter("field", field)
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 85.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.4
	add_child(sun)
	_mountains()
	_floodlights()
	_make_rain()
	apply(preset)

## Fractal sum whose octaves fade on steep ground, as if water had cut the valleys.
func _eroded(noise: FastNoiseLite, x: float, z: float) -> float:
	var total := 0.0
	var amplitude := 1.0
	var slope := Vector2.ZERO
	for octave in range(5):
		var here := noise.get_noise_2d(x, z)
		slope += Vector2(noise.get_noise_2d(x + 1.0, z) - here, noise.get_noise_2d(x, z + 1.0) - here) * 11.0
		total += amplitude * (1.0 - absf(here) * 2.0) / (1.0 + slope.length_squared())
		amplitude *= 0.48
		x = x * 1.92 + 31.7
		z = z * 1.92 - 17.3
	return total

func height_at(noise: FastNoiseLite, x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	# Domain warping bends the ridges so that they do not follow the noise grid.
	var wx := x + noise.get_noise_2d(x * 0.35 + 400.0, z * 0.35) * 70.0
	var wz := z + noise.get_noise_2d(x * 0.35, z * 0.35 - 400.0) * 70.0
	var massif := 0.62 + 0.55 * noise.get_noise_2d(x * 0.22 - 900.0, z * 0.22)
	var rise := smoothstep(150.0, 430.0, r)
	return -0.9 + maxf(0.0, _eroded(noise, wx * 0.8, wz * 0.8)) * rise * massif * 62.0 + smoothstep(120.0, 220.0, r) * 3.0

func _mountains() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 1312
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.0075
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var around := 192
	var radii := [96.0, 125.0, 150.0, 172.0, 192.0, 212.0, 232.0, 252.0, 272.0, 292.0, 312.0, 332.0, 354.0, 378.0, 404.0, 432.0, 466.0, 510.0]
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for k in range(radii.size()):
		for s in range(around + 1):
			var a := TAU * float(s % around) / around
			var x: float = cos(a) * radii[k]
			var z: float = sin(a) * radii[k]
			vertices.append(Vector3(x, height_at(noise, x, z), z))
	var normals := PackedVector3Array()
	var row := around + 1
	for k in range(radii.size()):
		for s in range(row):
			var left := vertices[k * row + (s + around - 1) % around]
			var right := vertices[k * row + (s + 1) % around]
			var inner := vertices[maxi(k - 1, 0) * row + s]
			var outer := vertices[mini(k + 1, radii.size() - 1) * row + s]
			var n := (right - left).cross(outer - inner).normalized()
			normals.append(n if n.y > 0.0 else -n)
	for k in range(radii.size() - 1):
		for s in range(around):
			var a := k * row + s
			indices.append_array(PackedInt32Array([a, a + row, a + 1, a + 1, a + row, a + row + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mountain_material = material(MOUNTAIN_SHADER)
	_mountain_material.set_shader_parameter("field", field)
	# Both windings are never visible at once: the camera stays inside the ring.
	_mountain_material.shader.code = MOUNTAIN_SHADER.replace("fog_disabled;", "fog_disabled, cull_disabled;")
	_add(mesh, _mountain_material).name = "Mountains"
	_forest(noise)

func _forest(noise: FastNoiseLite) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 1.0
	cone.height = 3.0
	cone.radial_segments = 6
	cone.rings = 1
	cone.cap_bottom = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var places: Array[Transform3D] = []
	var tries := 0
	while places.size() < 900 and tries < 9000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(118.0, 285.0)
		var x := cos(a) * r
		var z := sin(a) * r
		# Woods grow in clumps, below the tree line.
		if noise.get_noise_2d(x * 2.4, z * 2.4) < rng.randf_range(-0.15, 0.25):
			continue
		var y := height_at(noise, x, z)
		if y > 24.0:
			continue
		var s := rng.randf_range(0.9, 1.9)
		places.append(Transform3D(Basis.from_scale(Vector3(s, s * rng.randf_range(0.9, 1.35), s)), Vector3(x, y + s * 1.35, z)))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = cone
	multi.instance_count = places.size()
	for i in range(places.size()):
		multi.set_instance_transform(i, places[i])
		multi.set_instance_color(i, Color(0.055, 0.125, 0.050).lerp(Color(0.13, 0.19, 0.06), rng.randf()))
	_tree_material = material(TREE_SHADER)
	var node := MultiMeshInstance3D.new()
	node.name = "Forest"
	node.multimesh = multi
	node.material_override = _tree_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _add(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _floodlights() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 1.6
	cone.bottom_radius = 13.0
	cone.height = 46.0
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var quad := QuadMesh.new()
	quad.size = Vector2(15, 15)
	_beam_material = material(BEAM_SHADER)
	_halo_material = material(HALO_SHADER)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lamp := Vector3(sx * 62.5, 19.0, sz * 81.0)
			var aim := (Vector3(sx * 16.0, 0.0, sz * 24.0) - lamp).normalized()
			var beam := _add(cone, _beam_material)
			beam.quaternion = Quaternion(Vector3.DOWN, aim)
			beam.position = lamp + aim * 23.0
			var halo := _add(quad, _halo_material)
			halo.position = lamp + aim * 1.2
			_lights.append(beam)
			_lights.append(halo)

func _make_rain() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = 1100
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in range(multi.instance_count):
		multi.set_instance_transform(i, Transform3D.IDENTITY)
		multi.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	_rain_material = material(RAIN_SHADER)
	_rain = MultiMeshInstance3D.new()
	_rain.name = "Rain"
	_rain.multimesh = multi
	_rain.material_override = _rain_material
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.custom_aabb = AABB(Vector3(-400, -50, -400), Vector3(800, 200, 800))
	add_child(_rain)

func current() -> Dictionary:
	return PRESETS[preset]

func apply(index: int) -> void:
	preset = posmod(index, PRESETS.size())
	if environment == null:
		return
	var p: Dictionary = PRESETS[preset]
	sun.rotation_degrees = p.sun_angles
	sun.light_color = p.sun
	sun.light_energy = p.sun_energy
	var toward := sun.basis.z.normalized()
	for key in ["zenith", "horizon", "ground", "cloud", "cloud_dark", "glow_tint", "coverage", "stars"]:
		_sky_material.set_shader_parameter(key, p[key])
	var night: float = p.stars
	_sky_material.set_shader_parameter("sun_dir", toward)
	# The closed bowl hides the scenery behind it.
	for scenery in ["Mountains", "Forest"]:
		get_node(scenery).visible = not p.arena
	_sky_material.set_shader_parameter("sun_disc", 0.0 if night > 0.0 or p.wet > 0.0 else 1.0)
	environment.ambient_light_energy = p.sky_light
	# Coloured shade is the base of the painted look.
	environment.ambient_light_color = p.ambient
	environment.ambient_light_sky_contribution = p.ambient_mix
	environment.fog_enabled = p.fog > 0.0
	environment.fog_density = p.fog
	# Inside the bowl the haze takes the colour of the floodlit air.
	environment.fog_light_color = p.arena_mist if p.arena else p.horizon
	environment.fog_sky_affect = 0.0
	environment.adjustment_contrast = p.contrast
	environment.adjustment_saturation = p.saturation
	var sky_tint: Color = p.zenith.lerp(p.horizon, 0.55)
	_mountain_material.set_shader_parameter("sun_dir", toward)
	_mountain_material.set_shader_parameter("sun", p.sun)
	_mountain_material.set_shader_parameter("sun_energy", minf(p.sun_energy, 1.5))
	_mountain_material.set_shader_parameter("sky_tint", sky_tint)
	_mountain_material.set_shader_parameter("haze_color", p.horizon)
	_mountain_material.set_shader_parameter("glow_tint", p.glow_tint)
	_mountain_material.set_shader_parameter("haze", p.haze)
	_mountain_material.set_shader_parameter("alpenglow", p.alpenglow)
	_mountain_material.set_shader_parameter("night", night)
	_tree_material.set_shader_parameter("sun_dir", toward)
	_tree_material.set_shader_parameter("light", p.sun * p.sun_energy * (1.0 - night * 0.94))
	_tree_material.set_shader_parameter("sky_tint", sky_tint)
	_tree_material.set_shader_parameter("haze_color", p.horizon)
	_tree_material.set_shader_parameter("haze", p.haze)
	_beam_material.set_shader_parameter("strength", p.lamps if p.lamps > 0.5 else 0.0)
	_halo_material.set_shader_parameter("strength", p.lamps)
	_refresh()

## 0 low, 1 medium, 2 high. Post-processing is only paid for on high.
func set_quality(level: int) -> void:
	_quality = level
	if environment == null:
		return
	sun.shadow_enabled = level > 0
	environment.adjustment_enabled = level > 1
	environment.glow_enabled = level > 1
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.02
	environment.glow_hdr_threshold = 1.0
	environment.ssao_enabled = level > 1
	environment.ssao_radius = 0.7
	environment.ssao_intensity = 1.6
	_refresh()

func _refresh() -> void:
	var p: Dictionary = PRESETS[preset]
	# Any post effect moves tone mapping to a second pass that comes out brighter;
	# this factor was measured so that High keeps the look of Medium.
	environment.tonemap_exposure = p.exposure * (POST_EXPOSURE if _quality > 1 else 1.0)
	_rain.visible = p.wet > 0.0
	_rain.multimesh.visible_instance_count = [350, 700, 1100][_quality]
	for i in range(_lights.size()):
		var beam := i % 2 == 0
		_lights[i].visible = p.lamps > (0.5 if beam else 0.0) and (_quality > 0 or not beam)

func follow(camera: Camera3D) -> void:
	if _rain.visible:
		_rain_material.set_shader_parameter("around", camera.global_position - camera.global_basis.z * 15.0 - Vector3(0, 3, 0))
