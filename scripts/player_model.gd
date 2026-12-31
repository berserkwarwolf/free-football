class_name PlayerModel
extends RefCounted
## One skinned, procedurally lofted footballer mesh shared by all 22 players.
## A single surface and material per player replaces about 25 separate nodes.
## Vertex UV2.x stores the region (skin, shirt...), COLOR.r a baked ambient occlusion.

enum Region { SKIN, SHIRT, SHORTS, SOCKS, BOOTS, HAIR, TRIM }
enum Bone { HIPS, SPINE, HEAD, THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R, ARM_L, FOREARM_L, ARM_R, FOREARM_R }

const KICK_TIME := 0.46
const DIVE_TIME := 1.05
const THROW_TIME := 0.40
const SEGMENTS := 12

const SHADER := """
shader_type spatial;
uniform vec3 skin : source_color = vec3(0.7,0.5,0.4);
uniform vec3 hair : source_color = vec3(0.1,0.08,0.06);
uniform vec3 shirt : source_color = vec3(0.1,0.3,0.7);
uniform vec3 shorts : source_color = vec3(0.05,0.15,0.4);
uniform vec3 socks : source_color = vec3(0.1,0.3,0.7);
uniform float hoops = 0.0;
uniform float wet = 0.0;
uniform sampler2D folds : repeat_enable, filter_linear_mipmap;
varying flat float region;
varying vec3 rest;
void vertex() {
	region = UV2.x;
	rest = VERTEX;
}
void fragment() {
	vec3 c = skin;
	float rough = 0.62;
	vec3 through = vec3(0.0);
	float cloth = 0.0;
	if (region < 0.5) {
		// Cheap subsurface scattering: light bleeds red past the terminator.
		through = skin * vec3(0.42, 0.13, 0.08);
	} else if (region < 1.5) {
		float band = smoothstep(0.42, 0.5, abs(fract(UV.x * 7.0) - 0.5) * 2.0);
		c = mix(shirt, mix(shirt * 0.72, shirt, band), hoops);
		c = mix(c, vec3(0.86), step(abs(rest.y - 1.236), 0.006) * step(0.15, abs(rest.x)));
		cloth = 1.0;
	} else if (region < 2.5) {
		c = shorts;
		cloth = 1.0;
	} else if (region < 3.5) {
		c = mix(socks, vec3(0.86), step(abs(rest.y - 0.445), 0.012));
		cloth = 0.4;
	} else if (region < 4.5) {
		c = mix(vec3(0.02, 0.025, 0.03), vec3(0.75, 0.78, 0.8), step(rest.y, 0.022));
		rough = 0.38;
	} else if (region < 5.5) {
		c = hair;
		rough = 0.5;
	} else {
		c = vec3(0.86);
	}
	if (cloth > 0.0) {
		vec3 f = texture(folds, rest.xy * vec2(2.6, 1.7) + rest.z).rgb - 0.5;
		NORMAL = normalize(NORMAL + f * 0.75 * cloth);
		rough = 0.86;
		through = c * 0.10;
	}
	ALBEDO = c * mix(0.62, 1.0, COLOR.r) * mix(1.0, 0.82, wet);
	BACKLIGHT = through;
	AO = COLOR.r;
	ROUGHNESS = mix(rough, rough * 0.55, wet);
	SPECULAR = 0.4;
}
"""

static var _mesh: ArrayMesh
static var _shader: Shader

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _i := PackedInt32Array()

static func joints() -> Array:
	# [bone, parent, joint position in model space]
	return [
		[Bone.HIPS, -1, Vector3(0, 0.95, 0)],
		[Bone.SPINE, Bone.HIPS, Vector3(0, 1.06, 0)],
		[Bone.HEAD, Bone.SPINE, Vector3(0, 1.52, 0.01)],
		[Bone.THIGH_L, Bone.HIPS, Vector3(-0.095, 0.90, 0)],
		[Bone.SHIN_L, Bone.THIGH_L, Vector3(-0.10, 0.50, 0)],
		[Bone.FOOT_L, Bone.SHIN_L, Vector3(-0.10, 0.09, 0.01)],
		[Bone.THIGH_R, Bone.HIPS, Vector3(0.095, 0.90, 0)],
		[Bone.SHIN_R, Bone.THIGH_R, Vector3(0.10, 0.50, 0)],
		[Bone.FOOT_R, Bone.SHIN_R, Vector3(0.10, 0.09, 0.01)],
		[Bone.ARM_L, Bone.SPINE, Vector3(-0.195, 1.41, 0)],
		[Bone.FOREARM_L, Bone.ARM_L, Vector3(-0.235, 1.13, 0)],
		[Bone.ARM_R, Bone.SPINE, Vector3(0.195, 1.41, 0)],
		[Bone.FOREARM_R, Bone.ARM_R, Vector3(0.235, 1.13, 0)],
	]

static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	return _shader

static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = PlayerModel.new()._build()
	return _mesh

static func create_skeleton() -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	var at := {}
	for j in joints():
		var bone := skeleton.add_bone(Bone.keys()[j[0]])
		at[j[0]] = j[2]
		var local: Vector3 = j[2]
		if j[1] >= 0:
			skeleton.set_bone_parent(bone, j[1])
			local -= at[j[1]]
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, local))
	skeleton.reset_bone_poses()
	return skeleton

## Ring: [y, centre x, centre z, radius x, radius z, bone A, bone B, weight of B, occlusion]
func _loft(rings: Array, region: int, front_lift := 0.0) -> void:
	var base := _v.size()
	var count := rings.size()
	var points: Array[PackedVector3Array] = []
	for r in rings:
		var line := PackedVector3Array()
		for s in range(SEGMENTS + 1):
			var a := TAU * float(s) / SEGMENTS
			var lift := front_lift * maxf(0.0, -sin(a))
			line.append(Vector3(r[1] + cos(a) * r[3], r[0] + lift, r[2] + sin(a) * r[4]))
		points.append(line)
	for k in range(count):
		var r: Array = rings[k]
		var centre := Vector3(r[1], r[0], r[2])
		for s in range(SEGMENTS + 1):
			var p := points[k][s]
			var along := points[mini(k + 1, count - 1)][s] - points[maxi(k - 1, 0)][s]
			var around := points[k][(s + 1) % SEGMENTS] - points[k][(s + SEGMENTS - 1) % SEGMENTS]
			var normal := along.cross(around).normalized()
			if normal.length_squared() < 0.5:
				normal = (Vector3.UP if k > 0 else Vector3.DOWN)
			elif normal.dot(p - centre) < 0.0:
				normal = -normal
			_v.append(p)
			_n.append(normal)
			_c.append(Color(r[8], 1, 1))
			_uv.append(Vector2(float(s) / SEGMENTS, r[0]))
			_uv2.append(Vector2(region, 0))
			_b.append_array(PackedInt32Array([r[5], r[6], 0, 0]))
			_w.append_array(PackedFloat32Array([1.0 - r[7], r[7], 0.0, 0.0]))
	for k in range(count - 1):
		for s in range(SEGMENTS):
			var a := base + k * (SEGMENTS + 1) + s
			var b := a + 1
			var c := a + SEGMENTS + 1
			_tri(a, b, c)
			_tri(b, c + 1, c)

func _tri(a: int, b: int, c: int) -> void:
	var face := Plane(_v[a], _v[b], _v[c]).normal
	if face.dot(_n[a] + _n[b] + _n[c]) < 0.0:
		_i.append_array(PackedInt32Array([a, c, b]))
	else:
		_i.append_array(PackedInt32Array([a, b, c]))

func _blob(centre: Vector3, size: Vector3, region: int, bone: int, ao := 1.0) -> void:
	var rings := []
	for k in range(6):
		var t := PI * float(k) / 5.0
		var r := maxf(sin(t), 0.03)
		rings.append([centre.y - cos(t) * size.y, centre.x, centre.z, size.x * r, size.z * r, bone, bone, 0.0, ao])
	_loft(rings, region)

func _build() -> ArrayMesh:
	var hips := Bone.HIPS
	var spine := Bone.SPINE
	var head := Bone.HEAD
	_loft([
		[0.915, 0, 0, 0.168, 0.118, hips, spine, 0.0, 0.62], [0.955, 0, 0, 0.170, 0.120, hips, spine, 0.1, 0.85],
		[1.02, 0, 0, 0.160, 0.112, hips, spine, 0.4, 0.95], [1.10, 0, 0, 0.158, 0.110, hips, spine, 0.8, 0.9],
		[1.20, 0, -0.004, 0.174, 0.118, spine, spine, 0.0, 0.9], [1.30, 0, -0.006, 0.192, 0.124, spine, spine, 0.0, 0.95],
		[1.38, 0, 0, 0.198, 0.116, spine, spine, 0.0, 1.0], [1.435, 0, 0.004, 0.172, 0.098, spine, spine, 0.0, 1.0],
		[1.475, 0, 0.008, 0.108, 0.078, spine, spine, 0.0, 1.0], [1.495, 0, 0.008, 0.070, 0.066, spine, spine, 0.0, 0.9],
	], Region.SHIRT)
	_loft([[1.482, 0, 0.008, 0.074, 0.070, spine, spine, 0.0, 0.95], [1.506, 0, 0.008, 0.066, 0.063, spine, spine, 0.0, 1.0],
		[1.500, 0, 0.008, 0.054, 0.052, spine, spine, 0.0, 0.7]], Region.TRIM)
	_loft([[1.47, 0, 0.01, 0.056, 0.056, spine, head, 0.1, 0.65], [1.52, 0, 0.008, 0.052, 0.054, spine, head, 0.6, 0.7],
		[1.57, 0, 0.012, 0.050, 0.055, head, head, 0.0, 0.7]], Region.SKIN)
	_loft([
		[1.545, 0, -0.030, 0.012, 0.014, head, head, 0.0, 0.8], [1.555, 0, -0.026, 0.040, 0.046, head, head, 0.0, 0.85],
		[1.585, 0, -0.016, 0.058, 0.071, head, head, 0.0, 0.95], [1.625, 0, -0.006, 0.068, 0.086, head, head, 0.0, 1.0],
		[1.670, 0, 0.0, 0.073, 0.092, head, head, 0.0, 1.0], [1.715, 0, 0.002, 0.074, 0.094, head, head, 0.0, 1.0],
		[1.755, 0, 0.004, 0.060, 0.078, head, head, 0.0, 1.0], [1.780, 0, 0.006, 0.010, 0.012, head, head, 0.0, 1.0],
	], Region.SKIN)
	_loft([
		[1.605, 0, 0.022, 0.066, 0.076, head, head, 0.0, 0.7], [1.655, 0, 0.018, 0.078, 0.088, head, head, 0.0, 0.85],
		[1.700, 0, 0.014, 0.081, 0.094, head, head, 0.0, 1.0], [1.745, 0, 0.010, 0.074, 0.090, head, head, 0.0, 1.0],
		[1.785, 0, 0.008, 0.050, 0.062, head, head, 0.0, 1.0], [1.803, 0, 0.008, 0.008, 0.010, head, head, 0.0, 1.0],
	], Region.HAIR, 0.028)
	_blob(Vector3(0, 1.640, -0.094), Vector3(0.013, 0.021, 0.018), Region.SKIN, head)
	for side in [-1.0, 1.0]:
		var left: bool = side < 0.0
		var thigh := Bone.THIGH_L if left else Bone.THIGH_R
		var shin := Bone.SHIN_L if left else Bone.SHIN_R
		var foot := Bone.FOOT_L if left else Bone.FOOT_R
		var arm := Bone.ARM_L if left else Bone.ARM_R
		var fore := Bone.FOREARM_L if left else Bone.FOREARM_R
		var x: float = side * 0.10
		_blob(Vector3(side * 0.074, 1.655, 0.004), Vector3(0.010, 0.024, 0.016), Region.SKIN, head, 0.85)
		_loft([
			[0.955, side * 0.070, 0, 0.100, 0.116, hips, thigh, 0.15, 0.6], [0.88, side * 0.088, 0, 0.100, 0.122, hips, thigh, 0.5, 0.75],
			[0.78, x, 0, 0.096, 0.112, thigh, thigh, 0.0, 0.9], [0.67, x, 0, 0.098, 0.110, thigh, thigh, 0.0, 1.0],
			[0.60, x, 0, 0.101, 0.112, thigh, thigh, 0.0, 1.0], [0.61, x, 0, 0.080, 0.088, thigh, thigh, 0.0, 0.4],
		], Region.SHORTS)
		_loft([
			[0.72, x, 0, 0.072, 0.080, thigh, thigh, 0.0, 0.4], [0.60, x, -0.004, 0.066, 0.073, thigh, thigh, 0.0, 0.65],
			[0.54, x, -0.006, 0.055, 0.061, thigh, shin, 0.15, 1.0], [0.50, x, -0.006, 0.052, 0.058, thigh, shin, 0.5, 1.0],
			[0.46, x, 0, 0.049, 0.054, thigh, shin, 0.85, 0.95], [0.42, x, 0.004, 0.050, 0.055, shin, shin, 0.0, 0.8],
		], Region.SKIN)
		_loft([
			[0.462, x, 0.002, 0.050, 0.055, thigh, shin, 0.85, 0.85], [0.455, x, 0.002, 0.056, 0.062, shin, shin, 0.0, 0.95],
			[0.37, x, 0.012, 0.060, 0.068, shin, shin, 0.0, 1.0], [0.29, x, 0.012, 0.055, 0.062, shin, shin, 0.0, 1.0],
			[0.18, x, 0.008, 0.042, 0.047, shin, shin, 0.0, 0.95], [0.10, x, 0.008, 0.038, 0.044, shin, foot, 0.5, 0.75],
			[0.06, x, 0.008, 0.038, 0.044, foot, foot, 0.0, 0.7],
		], Region.SOCKS)
		_loft([
			[0.004, x, -0.050, 0.030, 0.110, foot, foot, 0.0, 0.5], [0.012, x, -0.055, 0.046, 0.146, foot, foot, 0.0, 0.6],
			[0.045, x, -0.052, 0.049, 0.142, foot, foot, 0.0, 0.9], [0.075, x, -0.030, 0.046, 0.105, foot, foot, 0.0, 1.0],
			[0.105, x, 0.006, 0.043, 0.055, foot, foot, 0.0, 0.9], [0.112, x, 0.008, 0.036, 0.042, foot, foot, 0.0, 0.6],
		], Region.BOOTS)
		_loft([
			[1.462, side * 0.150, 0.004, 0.030, 0.050, spine, arm, 0.4, 1.0], [1.440, side * 0.178, 0.003, 0.058, 0.072, spine, arm, 0.6, 1.0],
			[1.390, side * 0.200, 0, 0.064, 0.076, spine, arm, 0.9, 0.95], [1.320, side * 0.214, 0, 0.062, 0.070, arm, arm, 0.0, 0.9],
			[1.225, side * 0.226, 0, 0.064, 0.070, arm, arm, 0.0, 0.95], [1.232, side * 0.226, 0, 0.048, 0.052, arm, arm, 0.0, 0.45],
		], Region.SHIRT)
		_loft([
			[1.27, side * 0.222, 0, 0.044, 0.048, arm, arm, 0.0, 0.45], [1.19, side * 0.230, 0, 0.041, 0.045, arm, arm, 0.0, 0.9],
			[1.15, side * 0.234, 0, 0.038, 0.041, arm, fore, 0.25, 1.0], [1.11, side * 0.236, 0, 0.039, 0.041, arm, fore, 0.75, 1.0],
			[1.04, side * 0.240, -0.002, 0.038, 0.040, fore, fore, 0.0, 1.0], [0.93, side * 0.246, -0.004, 0.027, 0.029, fore, fore, 0.0, 1.0],
			[0.895, side * 0.247, -0.006, 0.024, 0.030, fore, fore, 0.0, 1.0], [0.855, side * 0.247, -0.010, 0.022, 0.040, fore, fore, 0.0, 1.0],
			[0.800, side * 0.244, -0.012, 0.018, 0.036, fore, fore, 0.0, 0.95], [0.770, side * 0.242, -0.012, 0.006, 0.012, fore, fore, 0.0, 0.9],
		], Region.SKIN)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_BONES] = _b
	arrays[Mesh.ARRAY_WEIGHTS] = _w
	arrays[Mesh.ARRAY_INDEX] = _i
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Dives and kicks leave the rest-pose bounds.
	result.custom_aabb = AABB(Vector3(-1.4, -0.4, -1.4), Vector3(2.8, 3.0, 2.8))
	return result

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
