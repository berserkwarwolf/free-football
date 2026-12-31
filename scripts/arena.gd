class_name Arena
extends Node3D
## Closed bowl for the painted look: upper crowd tier, banners, a stone arcade
## lit from inside, flare smoke, dust in the light and grass tufts. Everything is drawn in shaders.

const TIER_BASE := 12.6
const TIER_TOP := 25.0
const WALL_TOP := 38.0

const BOWL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 shade : source_color = vec3(0.10, 0.09, 0.34);
uniform vec3 mist : source_color = vec3(0.24, 0.26, 0.72);
uniform vec3 arch_low : source_color = vec3(1.0, 0.45, 0.30);
uniform vec3 arch_high : source_color = vec3(0.95, 0.25, 0.60);
uniform vec3 team_a : source_color = vec3(0.1, 0.4, 0.9);
uniform vec3 team_b : source_color = vec3(0.9, 0.3, 0.1);
uniform float excitement = 0.0;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
varying float side;
void vertex() { side = VERTEX.z; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 4375.85); }
vec3 crowd(vec2 q) {
	vec3 club = side < 0.0 ? team_b : team_a;
	vec3 mean_tone = mix(mist * 0.42, club * 0.45, 0.22);
	vec2 cell = vec2(0.62, 0.88);
	float detail = 1.0 - smoothstep(0.35, 1.1, max(fwidth(q.x) / cell.x, fwidth(q.y) / cell.y));
	float row = floor(q.y / cell.y);
	vec2 g = vec2(q.x / cell.x + 0.5 * mod(row, 2.0), q.y / cell.y);
	float h = hash(vec2(floor(g.x), row));
	g.y -= abs(sin(TIME * (6.0 + h * 4.0) + h * 40.0)) * 0.30 * excitement;
	vec2 f = fract(g) - vec2(0.5, 0.0);
	float body = smoothstep(0.40, 0.32, abs(f.x)) * step(f.y, 0.52);
	float head = smoothstep(0.21, 0.15, length((f - vec2(0.0, 0.66)) * vec2(1.0, 1.15)));
	vec3 shirt = mix(mist * (0.30 + 0.75 * fract(h * 7.3)), club * 0.95, step(0.72, h));
	shirt = mix(shirt, vec3(0.72, 0.74, 0.95), step(0.94, h));
	vec3 c = mix(shade * 0.55, shirt, body);
	c = mix(c, mix(vec3(0.30, 0.17, 0.24), vec3(0.80, 0.52, 0.52), fract(h * 13.7)), head);
	c = mix(mean_tone, c, detail);
	// Aisles split the tier in blocks.
	c = mix(c, shade * 0.8, smoothstep(0.9, 0.6, abs(mod(q.x, 15.0) - 7.5)));
	return c;
}
void fragment() {
	vec2 q = UV;
	float brush = texture(field, q * vec2(0.013, 0.031)).r;
	vec3 c;
	if (q.y < 10.4) {
		c = crowd(q) * (0.55 + 0.05 * q.y);
	} else if (q.y < 12.6) {
		// Supporters' banners hang from the balcony, in the clubs' colours.
		float cell = floor(q.x / 7.0);
		float in_cell = fract(q.x / 7.0) * 7.0;
		float wide = 3.0 + 3.4 * hash(vec2(cell, 3.0));
		vec3 club = side < 0.0 ? team_b : team_a;
		float hem = 10.75 + 0.10 * sin(q.x * 2.6);
		float cloth = step(0.4, in_cell) * step(in_cell, wide) * step(hem, q.y) * step(q.y, 12.35);
		vec3 paint = mix(club * 0.85, vec3(0.80, 0.80, 0.86), step(0.5, hash(vec2(cell, 8.0))) * step(abs(q.y - 11.55), 0.28));
		c = mix(mix(shade * 0.9, mist * 0.5, brush), paint * (0.72 + 0.3 * brush), cloth);
	} else if (q.y < 25.0) {
		c = crowd(q) * mix(1.05, 0.62, (q.y - 12.6) / 12.4);
	} else {
		vec2 a = vec2(mod(q.x, 14.0) - 7.0, q.y - 27.0);
		vec3 stone = mix(shade * 1.15, mist * 0.62, brush * 0.8);
		stone *= 0.82 + 0.18 * step(0.06, abs(fract(q.y * 0.55) - 0.5));
		c = stone;
		float outer = max(abs(a.x) - 5.3, length(vec2(a.x, max(a.y - 3.2, 0.0))) - 5.3);
		float inner = outer + 0.75;
		float inside = step(0.0, a.y);
		c = mix(c, mix(stone * 1.5, arch_high, 0.35), step(outer, 0.0) * inside);
		vec3 lit = mix(arch_low * 1.5, arch_high, clamp(a.y / 8.0, 0.0, 1.0)) * (0.80 + 0.45 * brush);
		// Galleries: people and railings against the light.
		float skyline = 1.0 + 0.55 * hash(vec2(floor(q.x * 1.3), 1.0));
		lit = mix(lit, shade * 0.6, step(a.y, skyline) * 0.85);
		c = mix(c, lit, smoothstep(0.05, -0.05, inner) * inside);
		// Warm spill on the stone around each opening, and lamp racks below.
		c += arch_low * exp(-max(outer, 0.0) * 1.1) * 0.22 * inside;
		vec2 l = vec2(abs(mod(q.x + 7.0, 14.0) - 7.0), q.y - 25.9);
		float rack = step(l.x, 2.2) * smoothstep(0.42, 0.22, length(vec2(fract(l.x * 1.4) - 0.5, l.y * 1.1)));
		c = mix(c, vec3(1.5, 1.6, 1.9), rack);
		c *= mix(1.0, 0.62, smoothstep(33.0, 38.0, q.y));
	}
	// Camera flashes sparkle across the crowd.
	if (q.y < 25.0) {
		vec2 s = q / 1.9;
		float id = hash(floor(s));
		float pulse = pow(max(0.0, sin(TIME * (0.8 + id * 1.7) + id * 60.0)), 40.0);
		float dot_shape = smoothstep(0.24, 0.0, length(fract(s) - 0.5));
		c += vec3(0.85, 0.93, 1.0) * dot_shape * pulse * step(0.55 - 0.3 * excitement, id) * 2.2;
	}
	// Aerial haze lifts the far side towards the ambient hue.
	float far_off = 1.0 - exp(-length(VERTEX) * 0.0050);
	ALBEDO = mix(c, mist * (0.62 + 0.45 * brush), far_off * 0.95);
}
"""

const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float offset = 0.0;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = UV - 0.5;
	float n = texture(field, UV * vec2(0.55, 0.30) + vec2(TIME * 0.012 + offset, TIME * 0.02)).r;
	float shape = smoothstep(0.5, 0.05, length(q + (n - 0.5) * 0.55));
	ALBEDO = mix(tint * 0.7, tint + 0.25, smoothstep(0.4, 0.75, n));
	ALPHA = shape * smoothstep(0.30, 0.68, n) * 0.42;
}
"""

const MOTE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 around;
uniform vec3 tint : source_color = vec3(0.65, 0.80, 1.0);
varying float fade;
void vertex() {
	vec3 box = vec3(44.0, 13.0, 44.0);
	vec3 seed = INSTANCE_CUSTOM.xyz * box;
	seed += vec3(sin(TIME * 0.3 + INSTANCE_CUSTOM.w * 30.0), TIME * -0.35, TIME * 0.4);
	vec3 p = mod(seed - around, box) - box * 0.5 + around;
	float size = 0.035 + 0.075 * INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.w;
	vec3 w = p + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	fade = smoothstep(3.0, 8.0, length(p - CAMERA_POSITION_WORLD)) * (0.4 + 0.6 * sin(TIME * 1.4 + INSTANCE_CUSTOM.w * 50.0));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() { ALBEDO = tint * max(fade, 0.0) * smoothstep(0.5, 0.1, length(UV - 0.5)) * 0.55; }
"""

## Tufts wrap inside a square that follows the play, so a few thousand are enough.
const TUFT_SHADER := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform vec3 around;
uniform vec3 low : source_color = vec3(0.1, 0.2, 0.05);
uniform vec3 high : source_color = vec3(0.4, 0.6, 0.1);
varying float tip;
varying float tone;
void vertex() {
	float span = 30.0;
	vec2 p = mod(INSTANCE_CUSTOM.xy * span - around.xz, span) - span * 0.5 + around.xz;
	float turn = INSTANCE_CUSTOM.z * 6.283;
	mat2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	float edge = 1.0 - smoothstep(0.75, 1.0, length(p - around.xz) / (span * 0.5));
	float grow = (0.65 + 0.7 * INSTANCE_CUSTOM.w) * edge;
	vec3 v = VERTEX;
	v.xz = r * v.xz;
	v.x += sin(TIME * 1.8 + p.x * 0.7 + p.y * 0.4) * 0.018 * UV.y;
	tip = UV.y;
	// Same mown bands as the turf below.
	tone = smoothstep(0.22, 0.28, abs(fract((p.y + 52.5) / 12.0) - 0.5)) * 0.35 + INSTANCE_CUSTOM.w * 0.35;
	VERTEX = v * grow + vec3(p.x, 0.0, p.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(low, high, tip * (0.45 + tone));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""

var _bowl: ShaderMaterial
var _smoke: Array[ShaderMaterial] = []
var _motes: MultiMeshInstance3D
var _mote_material: ShaderMaterial
var _tufts: MultiMeshInstance3D
var _tuft_material: ShaderMaterial
var _closed := Node3D.new()

func build(field: Texture2D) -> void:
	add_child(_closed)
	_bowl = Atmosphere.material(BOWL_SHADER)
	_bowl.set_shader_parameter("field", field)
	_mesh_node(_bowl_mesh(), _bowl, _closed)
	var quad := QuadMesh.new()
	quad.size = Vector2(30, 17)
	for i in range(6):
		var m := Atmosphere.material(SMOKE_SHADER)
		m.set_shader_parameter("field", field)
		m.set_shader_parameter("offset", i * 0.37)
		_smoke.append(m)
		var end := -1.0 if i % 2 == 0 else 1.0
		_mesh_node(quad, m, _closed).position = Vector3([-30.0, 28.0, -46.0][i >> 1], 14.0 + (i % 3) * 2.0, end * [74.0, 76.0, 30.0][i >> 1])
	quad = QuadMesh.new()
	_mote_material = Atmosphere.material(MOTE_SHADER)
	_motes = _scatter(quad, _mote_material, 160, 11, _closed)
	_tuft_material = Atmosphere.material(TUFT_SHADER)
	_tufts = _scatter(_tuft_mesh(), _tuft_material, 9000, 12, self)

func _mesh_node(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func _scatter(mesh: Mesh, mat: Material, count: int, seed_value: int, parent: Node3D) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = count
	for i in range(count):
		multi.set_instance_transform(i, Transform3D.IDENTITY)
		multi.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-400, -50, -400), Vector3(800, 200, 800))
	parent.add_child(node)
	return node

## Three leaning blades per tuft.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(3):
		var x := (k - 1) * 0.045
		var lean := (k - 1) * 0.035
		for c in [[Vector3(x - 0.013, 0, k * 0.012), 0.0], [Vector3(x + 0.013, 0, k * 0.012), 0.0], [Vector3(x + lean, 0.075 - absf(lean) * 0.5, 0.02), 1.0]]:
			st.set_uv(Vector2(0, c[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(c[0])
	return st.commit()

## Rounded rectangle swept along a stepped profile. UV = metres along and up.
func _bowl_mesh() -> ArrayMesh:
	var profile := [[0.0, 0.0], [0.0, 10.4], [-1.2, 10.4], [-1.2, TIER_BASE], [15.0, TIER_TOP], [15.0, WALL_TOP], [17.0, WALL_TOP]]
	var half := Vector2(61.2, 82.2)
	var radius := 17.0
	var outline: Array[Vector2] = []
	var normals: Array[Vector2] = []
	for corner in range(4):
		var centre: Vector2 = Vector2(half.x - radius, half.y - radius) * [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)][corner]
		for k in range(9):
			var n := Vector2.from_angle(PI * 0.5 * (corner + k / 8.0))
			outline.append(centre + n * radius)
			normals.append(n)
	outline.append(outline[0])
	normals.append(normals[0])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	var total := 0.0
	for i in range(outline.size() - 1):
		total += outline[i].distance_to(outline[i + 1])
	# A whole number of arches closes the loop without a seam.
	var stretch := roundf(total / 14.0) * 14.0 / total
	for i in range(outline.size() - 1):
		var next := along + outline[i].distance_to(outline[i + 1]) * stretch
		for k in range(profile.size() - 1):
			var quad := []
			for c in [[i, k, along], [i + 1, k, next], [i, k + 1, along], [i + 1, k + 1, next]]:
				var p: Vector2 = outline[c[0]] + normals[c[0]] * profile[c[1]][0]
				# Nudge shared heights so that each band samples its own side.
				var v: float = profile[c[1]][1] + (0.01 if c[1] == k else -0.01)
				quad.append([Vector3(p.x, profile[c[1]][1], p.y), Vector2(c[2], v)])
			for j in [0, 1, 2, 1, 3, 2]:
				st.set_uv(quad[j][1])
				st.add_vertex(quad[j][0])
		along = next
	return st.commit()

func apply(p: Dictionary) -> void:
	_closed.visible = p.arena
	_bowl.set_shader_parameter("shade", p.arena_shade)
	_bowl.set_shader_parameter("mist", p.arena_mist)
	_bowl.set_shader_parameter("arch_low", p.arch_low)
	_bowl.set_shader_parameter("arch_high", p.arch_high)
	_tuft_material.set_shader_parameter("low", p.turf_dark)
	_tuft_material.set_shader_parameter("high", (p.turf_light as Color).lightened(0.12))

func set_quality(level: int) -> void:
	_tufts.visible = level > 0
	_tufts.multimesh.visible_instance_count = [0, 3000, 9000][level]
	_motes.multimesh.visible_instance_count = [40, 90, 160][level]
	for i in range(_smoke.size()):
		(_closed.get_child(i + 1) as Node3D).visible = level > 0

func set_teams(colors: Array) -> void:
	_bowl.set_shader_parameter("team_a", colors[0])
	_bowl.set_shader_parameter("team_b", colors[1])
	for i in range(_smoke.size()):
		_smoke[i].set_shader_parameter("tint", (colors[1 if i % 2 == 0 else 0] as Color).lerp(Color("#58d6e8"), 0.45))

func follow(camera: Camera3D, focus: Vector3, excitement: float) -> void:
	_bowl.set_shader_parameter("excitement", excitement)
	if _closed.visible:
		_mote_material.set_shader_parameter("around", camera.global_position - camera.global_basis.z * 18.0)
	# Tufts matter only near the lens: centre them between camera and play.
	var here := camera.global_position
	var ahead := Vector3(focus.x - here.x, 0, focus.z - here.z).limit_length(11.0)
	_tuft_material.set_shader_parameter("around", Vector3(here.x, 0, here.z) + ahead)
