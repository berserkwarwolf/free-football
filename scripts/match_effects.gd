class_name MatchEffects
extends Node3D
## Short-lived visual feedback: turf kicked up by a strike, confetti, ball streak.

const TRAIL := 14
var _turf: CPUParticles3D
var _confetti: Array[CPUParticles3D] = []
var _trail: MeshInstance3D
var _path: Array[Vector3] = []

func build() -> void:
	var bit := QuadMesh.new()
	bit.size = Vector2(0.055, 0.055)
	_turf = _emitter(bit, 16, 0.65)
	_turf.direction = Vector3.UP
	_turf.spread = 42.0
	_turf.initial_velocity_min = 1.2
	_turf.initial_velocity_max = 3.4
	_turf.gravity = Vector3(0, -9.8, 0)
	_turf.color_initial_ramp = _ramp([Color("#2f5a22"), Color("#4c7a2c"), Color("#5a4327")])
	var paper := QuadMesh.new()
	paper.size = Vector2(0.13, 0.20)
	for i in range(2):
		var c := _emitter(paper, 110, 3.2)
		c.explosiveness = 0.82
		c.direction = Vector3.UP
		c.spread = 34.0
		c.initial_velocity_min = 7.0
		c.initial_velocity_max = 13.0
		c.gravity = Vector3(0, -4.6, 0)
		c.damping_min = 1.2
		c.damping_max = 2.6
		c.angular_velocity_min = -420.0
		c.angular_velocity_max = 420.0
		_confetti.append(c)
	_trail = MeshInstance3D.new()
	_trail.mesh = ImmediateMesh.new()
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	_trail.material_override = m
	add_child(_trail)

func _emitter(mesh: Mesh, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	p.material_override = m
	add_child(p)
	return p

func _ramp(colors: Array) -> Gradient:
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets := PackedFloat32Array()
	for i in range(colors.size()):
		offsets.append(float(i) / colors.size())
	g.offsets = offsets
	g.colors = PackedColorArray(colors)
	return g

func kick(at: Vector3, heading: Vector3) -> void:
	_turf.position = at
	_turf.direction = (heading + Vector3.UP * 1.3).normalized()
	_turf.restart()

func celebrate(goal_side: float, team_color: Color) -> void:
	for i in range(2):
		var c := _confetti[i]
		c.position = Vector3(-8.0 if i == 0 else 8.0, 0.4, goal_side * 56.0)
		c.color_initial_ramp = _ramp([team_color, Color("#f4f4ee"), team_color.lightened(0.35), Color("#f0c64a")])
		c.restart()

func clear_trail() -> void:
	_path.clear()
	(_trail.mesh as ImmediateMesh).clear_surfaces()

## Object motion blur: only fast balls leave a streak, tapered and transparent.
func trail(at: Vector3, speed: float, camera: Camera3D) -> void:
	if not _path.is_empty() and _path[0].distance_to(at) > 6.0:
		_path.clear()
	_path.push_front(at)
	if _path.size() > TRAIL:
		_path.pop_back()
	var im := _trail.mesh as ImmediateMesh
	im.clear_surfaces()
	var strength := clampf((speed - 12.0) / 14.0, 0.0, 1.0)
	if strength <= 0.0 or _path.size() < 3:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(_path.size()):
		var f := 1.0 - float(i) / (_path.size() - 1)
		var along := _path[maxi(i - 1, 0)] - _path[mini(i + 1, _path.size() - 1)]
		var across := along.cross(camera.global_position - _path[i]).normalized() * 0.10 * f
		var c := Color(1, 1, 1, 0.42 * strength * f * f)
		im.surface_set_color(c)
		im.surface_add_vertex(_path[i] + across)
		im.surface_set_color(c)
		im.surface_add_vertex(_path[i] - across)
	im.surface_end()
