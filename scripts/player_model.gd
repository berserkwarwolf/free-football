class_name PlayerModel
extends RefCounted
## Skinned footballers sculpted from the CC0 MakeHuman body: one kit, six heads.
## Vertex UV2.x stores the region (skin, shirt...). COLOR = baked occlusion, lips,
## lash line and stubble zone. UV places the iris on the eyes.

enum Region { SKIN, SHIRT, SHORTS, SOCKS, BOOTS, HAIR, TRIM, EYE }
enum Bone { HIPS, SPINE, HEAD, THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R, ARM_L, FOREARM_L, ARM_R, FOREARM_R }

const KICK_TIME := 0.46
const DIVE_TIME := 1.05
const THROW_TIME := 0.40
## Six faces, each with its own haircut.
const FACES := 6

## Painted look: two-step light with coloured shade, a warm rim and drawn features.
const SHADER := """
shader_type spatial;
uniform vec3 skin : source_color = vec3(0.7,0.5,0.4);
uniform vec3 hair : source_color = vec3(0.1,0.08,0.06);
uniform vec3 shirt : source_color = vec3(0.1,0.3,0.7);
uniform vec3 shorts : source_color = vec3(0.05,0.15,0.4);
uniform vec3 socks : source_color = vec3(0.1,0.3,0.7);
uniform vec3 accent : source_color = vec3(0.4,0.8,0.95);
uniform vec3 boots : source_color = vec3(0.85,0.75,0.3);
uniform vec3 rim : source_color = vec3(1.0,0.72,0.55);
uniform vec3 rim_dir = vec3(0.0, 0.5, 0.8);
uniform float rim_power = 0.7;
uniform vec3 iris : source_color = vec3(0.22, 0.13, 0.07);
uniform float kit = 0.0;
uniform float beard = 0.0;
uniform float sleeves = 0.0;
uniform float gloves = 0.0;
uniform float wet = 0.0;
uniform sampler2D folds : repeat_enable, filter_linear_mipmap;
varying flat float region;
varying vec3 rest;
void vertex() {
	region = UV2.x;
	rest = VERTEX;
}
const float FACET = 12.0;
float cell_hash(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 4375.85); }
// Tilted triangles, each with its own tone.
float facets(vec2 p) {
	vec2 q = vec2(p.x + p.y * 0.577, p.y * 1.155) * FACET;
	vec2 id = floor(q);
	vec2 f = fract(q);
	return cell_hash(id + step(1.0, f.x + f.y) * 17.0);
}
// Centre of the triangle, so that a zone takes or leaves whole pieces.
vec2 facet_centre(vec2 p) {
	vec2 q = vec2(p.x + p.y * 0.577, p.y * 1.155) * FACET;
	vec2 f = fract(q);
	vec2 m = (floor(q) + (f.x + f.y > 1.0 ? vec2(0.667) : vec2(0.333))) / FACET;
	return vec2(m.x - m.y * 0.5, m.y / 1.155);
}
float line(float d, float w) { float e = fwidth(d); return 1.0 - smoothstep(w - e, w + e, abs(d)); }
void fragment() {
	vec3 c = skin;
	float rough = 0.86;
	float cloth = 0.0;
	float ax = abs(rest.x);
	float brush = texture(folds, rest.xy * vec2(1.1, 0.5) + rest.z * 0.7).b - 0.5;
	if (region < 0.5) {
		c = mix(c, c * vec3(1.02, 0.60, 0.56), COLOR.g * 0.75);
		c = mix(c, hair * 0.85 + skin * 0.10, COLOR.a * beard * (0.85 + brush * 0.5));
		c = mix(c, vec3(0.05, 0.03, 0.03), smoothstep(0.25, 0.7, COLOR.b));
		float arm = step(0.20, ax) * step(rest.y, 1.36);
		if (arm > 0.5 && rest.y > 0.945 && sleeves > 0.5) { c = mix(shorts, accent, line(rest.y - 0.965, 0.008)); cloth = 0.5; }
		if (arm > 0.5 && rest.y < 0.955 && gloves > 0.5) { c = mix(vec3(0.86), accent, step(0.5, fract(rest.y * 14.0)) * 0.7); cloth = 0.4; }
	} else if (region < 1.5) {
		float t = facets(rest.xy);
		if (kit < 0.5) {
			// Shaded triangles pour from one shoulder over a plain shirt.
			vec2 m = facet_centre(rest.xy);
			float reach = m.y - 1.300 - m.x * 0.80;
			// The back stays plain behind the number.
			float zone = step(0.0, reach + (t - 0.5) * 0.16) * (1.0 - step(0.0, rest.z - 0.02) * step(ax, 0.155));
			vec3 tone = t < 0.34 ? mix(shirt, accent, 0.30) : (t < 0.7 ? mix(shirt, accent, 0.62) : accent);
			c = mix(shirt, tone, zone);
		} else if (kit < 1.5) {
			// Curved piping from the armpit to the hem.
			float curve = ax - 0.105 - 0.055 * sin((rest.y - 1.00) * 5.2);
			c = mix(shirt * 0.80, shirt, step(0.0, -curve));
			c = mix(c, accent, line(curve, 0.0065) * step(ax, 0.2));
			c = mix(c, accent, line(rest.y - 1.485 + ax * 0.35, 0.006) * step(0.10, ax));
		} else {
			c = mix(shirt, accent, step(0.62, t) * step(1.33, rest.y) * 0.8);
		}
		c = mix(c, accent, step(abs(rest.y - 1.318), 0.008) * step(0.19, ax));
		// Small shield on the chest.
		vec2 b = vec2(rest.x + 0.075, rest.y - 1.405);
		c = mix(c, accent, step(rest.z, -0.05) * step(abs(b.x), 0.017) * step(abs(b.y) + abs(b.x) * 0.6, 0.022));
		cloth = 1.0;
	} else if (region < 2.5) {
		c = shorts;
		float swoop = ax - 0.150 - 0.045 * sin((rest.y - 0.64) * 7.0);
		c = mix(c, mix(shorts, accent, 0.35), step(0.0, swoop));
		c = mix(c, accent, line(swoop, 0.005));
		cloth = 1.0;
	} else if (region < 3.5) {
		c = mix(socks, accent, step(abs(rest.y - 0.462), 0.012));
		c = mix(c, mix(socks, accent, 0.65), step(0.0, -rest.z - 0.045 + (rest.y - 0.28) * 0.12) * step(0.15, rest.y));
		cloth = 0.35;
	} else if (region < 4.5) {
		c = mix(boots * 0.22, boots, step(0.022, rest.y));
		c = mix(c, vec3(0.88), step(abs(rest.z + 0.05 - (rest.y - 0.05) * 0.8), 0.011) * step(0.03, rest.y));
		rough = 0.42;
	} else if (region < 5.5) {
		// Painted locks: broad light and dark strokes.
		float lock = sin(rest.x * 210.0 + rest.z * 95.0 + brush * 9.0);
		c = hair * (1.0 + 0.45 * step(0.35, lock) - 0.35 * step(lock, -0.55));
		rough = 0.80;
	} else if (region < 6.5) {
		c = accent;
	} else {
		float r = length(UV);
		c = vec3(0.80, 0.79, 0.82);
		c = mix(c, iris, 1.0 - smoothstep(0.44, 0.50, r));
		c = mix(c, vec3(0.02), 1.0 - smoothstep(0.19, 0.23, r));
		c = mix(c, vec3(1.0), 1.0 - smoothstep(0.07, 0.10, length(UV - vec2(0.16, 0.20))));
		// The upper lid shades the eyeball.
		c *= mix(0.45, 1.0, smoothstep(0.55, 0.15, UV.y));
		rough = 0.15;
	}
	if (cloth > 0.0) {
		// Broad painted creases, slanting from the armpits and the waist.
		float slant = rest.y + ax * 0.55;
		float crease = texture(folds, vec2(rest.x * 0.55 + slant * 0.12 + rest.z * 0.4, slant * 0.16)).b;
		c *= 1.0 - 0.09 * smoothstep(0.50, 0.58, crease);
		vec3 f = texture(folds, rest.xy * vec2(1.5, 0.9) + rest.z).rgb - 0.5;
		NORMAL = normalize(NORMAL + f * 0.22 * cloth);
		rough = 0.92;
	}
	c *= 1.0 + brush * 0.16;
	ALBEDO = c * mix(vec3(0.62, 0.54, 0.74), vec3(1.0), COLOR.r) * mix(1.0, 0.85, wet);
	AO = mix(0.55, 1.0, COLOR.r);
	ROUGHNESS = mix(rough, rough * 0.55, wet);
	SPECULAR = 0.35;
	// Low sun behind the stands: a crisp warm edge on the side that faces it.
	vec3 world_n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	float faces = smoothstep(-0.15, 0.55, dot(world_n, rim_dir));
	EMISSION = rim * (ALBEDO * 1.6 + 0.10) * smoothstep(0.16, 0.42, edge * faces) * rim_power * COLOR.r;
}
void light() {
	float d = dot(NORMAL, LIGHT);
	float wide = region < 0.5 ? 0.16 : 0.09;
	float ramp = smoothstep(-0.04, wide, d) * 0.66 + smoothstep(0.42, 0.42 + wide * 1.6, d) * 0.34;
	// Skin glows red right at the edge of the shade.
	vec3 blood = region < 0.5 ? vec3(0.30, 0.05, 0.02) * smoothstep(-0.30, 0.0, d) * (1.0 - smoothstep(0.0, 0.25, d)) : vec3(0.0);
	DIFFUSE_LIGHT += (vec3(ramp) * 0.80 + blood) * ATTENUATION * LIGHT_COLOR / PI;
	float h = pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), mix(70.0, 12.0, ROUGHNESS));
	SPECULAR_LIGHT += smoothstep(0.35, 0.6, h) * (1.0 - ROUGHNESS) * 0.45 * ATTENUATION * LIGHT_COLOR / PI;
}
"""

static var _meshes := {}
static var _shader: Shader

## Bone, parent. Joint positions travel with the body mesh (see arte/).
const HIERARCHY := [
	[Bone.HIPS, -1], [Bone.SPINE, Bone.HIPS], [Bone.HEAD, Bone.SPINE],
	[Bone.THIGH_L, Bone.HIPS], [Bone.SHIN_L, Bone.THIGH_L], [Bone.FOOT_L, Bone.SHIN_L],
	[Bone.THIGH_R, Bone.HIPS], [Bone.SHIN_R, Bone.THIGH_R], [Bone.FOOT_R, Bone.SHIN_R],
	[Bone.ARM_L, Bone.SPINE], [Bone.FOREARM_L, Bone.ARM_L], [Bone.ARM_R, Bone.SPINE], [Bone.FOREARM_R, Bone.ARM_R],
]

static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	return _shader

static func body() -> ArrayMesh:
	return _load("cuerpo")

static func head(face: int) -> ArrayMesh:
	return _load("cabeza%d" % posmod(face, FACES))

static func _load(entry: String) -> ArrayMesh:
	if not _meshes.has(entry):
		_meshes[entry] = load("res://models/%s.res" % entry)
	return _meshes[entry]

static func create_skeleton() -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	var at: PackedVector3Array = body().get_meta("joints")
	for link in HIERARCHY:
		var bone := skeleton.add_bone(Bone.keys()[link[0]])
		var local: Vector3 = at[link[0]]
		if link[1] >= 0:
			skeleton.set_bone_parent(bone, link[1])
			local -= at[link[1]]
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, local))
	skeleton.reset_bone_poses()
	return skeleton

static func _turn(skeleton: Skeleton3D, bone: int, x: float, z := 0.0, y := 0.0) -> void:
	skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(x, y, z)))

## Full-body procedural pose. Positive X angles swing a hanging limb forwards.
## action: "", "kick", "throw_ready", "throw", "dive", "celebrate"; t is 0..1.

static func pose(skeleton: Skeleton3D, gait: float, stride: float, action: String, t: float, side: float) -> void:
	var breath := sin(gait * 0.8) * (1.0 - stride)
	var swing := sin(gait)
	var run := stride * stride
	var bob := absf(cos(gait)) * 0.035 * stride - 0.018 * stride
	var pelvis := Vector3(0, 0.95 + bob, 0)
	var lean := -0.05 - 0.17 * run
	var thigh := [0.05 + stride * (swing * 0.72 + 0.12), 0.05 + stride * (-swing * 0.72 + 0.12)]
	# The heel lifts while the thigh travels forwards.
	var lift := cos(gait)
	var knee := [-0.10 - stride * (0.22 + maxf(0.0, lift) * 1.35), -0.10 - stride * (0.22 + maxf(0.0, -lift) * 1.35)]
	var arm := [-swing * 0.72 * stride, swing * 0.72 * stride]
	var elbow := [0.22 + stride * 1.05, 0.22 + stride * 1.05]
	var spread := [0.10 + 0.05 * stride, 0.10 + 0.05 * stride]
	var hip_roll := 0.0
	var twist := swing * 0.16 * stride
	var hip_pitch := 0.0
	match action:
		"kick":
			# Wind-up, strike at a quarter of the clip, then follow through.
			var leg := lerpf(-0.75, 1.25, smoothstep(0.0, 0.42, t)) if t < 0.42 else lerpf(1.25, 0.1, smoothstep(0.42, 1.0, t))
			thigh = [0.12, leg]
			knee = [-0.28, -lerpf(1.35, 0.08, smoothstep(0.02, 0.36, t))]
			arm = [lerpf(0.9, -0.5, t), lerpf(-0.8, 0.3, t)]
			spread = [0.75 * (1.0 - t), 0.35]
			lean = 0.10 - 0.18 * t
			twist = lerpf(-0.35, 0.30, smoothstep(0.0, 0.5, t))
		"throw_ready", "throw":
			var release := smoothstep(0.0, 0.5, t) if action == "throw" else 0.0
			arm = [lerpf(3.0, 1.35, release), lerpf(3.0, 1.35, release)]
			elbow = [lerpf(1.15, 0.1, release), lerpf(1.15, 0.1, release)]
			spread = [-0.10, -0.10]
			lean = lerpf(0.16, -0.28, release)
		"dive":
			var stretch := sin(PI * clampf(t * 1.15, 0.0, 1.0))
			hip_roll = -side * 1.42 * stretch
			pelvis = Vector3(side * 0.75 * stretch, 0.95 - 0.42 * stretch, 0)
			arm = [2.95 * stretch, 2.95 * stretch]
			elbow = [0.15, 0.15]
			thigh = [0.45 * stretch, -0.1]
			knee = [-0.9 * stretch, -0.25]
		"slide":
			# Down on one side, leading leg stretched, then back up.
			var down := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.72, 1.0, t))
			pelvis = Vector3(0, lerpf(0.95, 0.24, down), -0.45 * down)
			hip_pitch = 0.95 * down
			thigh = [0.75 * down, 0.55 * down]
			knee = [-1.7 * down - 0.1, -0.05]
			arm = [-1.0 * down, -0.5 * down]
			spread = [0.35 + 0.5 * down, 0.35 + 0.3 * down]
			lean = -0.35 * down
		"feint":
			# Shoulders one way, hips the other, with a step over the ball.
			var sway := sin(t * TAU) * (1.0 - t * 0.4)
			hip_roll = 0.20 * sway * side
			pelvis.x = 0.22 * sway * side
			pelvis.y -= 0.07 * absf(sway)
			twist = 0.45 * sway * side
			thigh[1] = 0.55 * maxf(0.0, sway) + 0.1
			knee[1] = -0.7 * maxf(0.0, sway) - 0.2
			spread = [0.45, 0.45]
		"guard":
			pelvis.y = 0.84
			lean = -0.28
			thigh = [0.50, 0.40]
			knee = [-0.80, -0.70]
			spread = [0.60, 0.60]
			arm = [0.25, 0.25]
		"header":
			# Arch back, then snap forward through the ball at a third of the clip.
			var rise := sin(PI * clampf(t * 1.25, 0.0, 1.0))
			pelvis.y += 0.34 * rise
			lean = lerpf(0.34, -0.60, smoothstep(0.12, 0.42, t)) * (1.0 - smoothstep(0.7, 1.0, t))
			arm = [0.9 * rise, 0.9 * rise]
			spread = [0.55, 0.55]
			thigh = [-0.25 * rise, 0.25 * rise]
			knee = [-1.0 * rise, -0.6 * rise]
		"volley":
			var strike := smoothstep(0.05, 0.36, t) * (1.0 - smoothstep(0.5, 1.0, t))
			pelvis.y += 0.10 * strike
			lean = 0.42 * strike
			hip_roll = 0.30 * strike
			thigh = [0.05, lerpf(-0.5, 1.45, smoothstep(0.05, 0.36, t)) * (1.0 - smoothstep(0.5, 1.0, t))]
			knee = [-0.2, -lerpf(1.2, 0.1, smoothstep(0.05, 0.36, t))]
			spread = [0.95 * strike + 0.1, 0.7 * strike + 0.1]
		"bicycle":
			# Body falls backwards while the kicking leg scissors overhead.
			var flip := smoothstep(0.0, 0.32, t) * (1.0 - smoothstep(0.75, 1.0, t))
			pelvis = Vector3(0, 0.95 + 0.25 * sin(PI * clampf(t * 1.6, 0.0, 1.0)) - 0.55 * smoothstep(0.45, 0.7, t) * flip, 0)
			hip_pitch = 1.65 * flip
			thigh = [lerpf(1.3, 0.2, smoothstep(0.15, 0.4, t)) * flip, lerpf(0.0, 1.5, smoothstep(0.12, 0.36, t)) * flip]
			knee = [-0.9 * flip, -0.15]
			arm = [-0.6 * flip, -0.6 * flip]
			spread = [0.95 * flip + 0.1, 0.95 * flip + 0.1]
		"celebrate":
			var hop := absf(sin(t * TAU * 2.2))
			pelvis.y += hop * 0.24
			arm = [2.75 + 0.2 * sin(t * 25.0), 2.75 - 0.2 * sin(t * 25.0)]
			elbow = [0.35, 0.35]
			spread = [0.42, 0.42]
			thigh = [0.25 * hop, 0.1]
			knee = [-0.6 * hop, -0.3 * hop]
			lean = 0.08
	skeleton.set_bone_pose_position(Bone.HIPS, pelvis)
	_turn(skeleton, Bone.HIPS, hip_pitch, hip_roll, -twist * 0.6)
	_turn(skeleton, Bone.SPINE, lean + breath * 0.012, 0.0, twist * 1.6)
	_turn(skeleton, Bone.HEAD, -lean * 0.7, 0.0, -twist)
	_turn(skeleton, Bone.THIGH_L, thigh[0])
	_turn(skeleton, Bone.THIGH_R, thigh[1])
	_turn(skeleton, Bone.SHIN_L, knee[0])
	_turn(skeleton, Bone.SHIN_R, knee[1])
	_turn(skeleton, Bone.FOOT_L, clampf(-(thigh[0] + knee[0]) * 0.6, -0.7, 0.5))
	_turn(skeleton, Bone.FOOT_R, clampf(-(thigh[1] + knee[1]) * 0.6, -0.7, 0.5))
	_turn(skeleton, Bone.ARM_L, arm[0], -spread[0])
	_turn(skeleton, Bone.ARM_R, arm[1], spread[1])
	_turn(skeleton, Bone.FOREARM_L, elbow[0])
	_turn(skeleton, Bone.FOREARM_R, elbow[1])
