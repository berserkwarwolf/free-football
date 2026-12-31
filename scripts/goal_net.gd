class_name GoalNet
extends MeshInstance3D
## Goal net as a Verlet cloth. It sleeps, costing nothing, until a ball hits it.

const COLUMNS := 17
const TOP_ROWS := 4
const BACK_ROWS := 7
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.9, 0.93, 0.95);
void fragment() {
	// Antialiased mesh pattern; dissolves into a veil when cells are subpixel.
	vec2 g = UV;
	vec2 w = fwidth(g);
	vec2 d = abs(fract(g - 0.5) - 0.5);
	vec2 line = 1.0 - smoothstep(vec2(0.045), vec2(0.045) + w * 1.2, d);
	float pattern = max(line.x, line.y);
	float far = clamp(max(w.x, w.y) * 1.6 - 0.35, 0.0, 1.0);
	ALBEDO = tint;
	ALPHA = mix(pattern * 0.80, 0.24, far);
}
"""

var side := 1.0
var awake := 0.0
var _points := PackedVector3Array()
var _previous := PackedVector3Array()
var _rest := PackedVector3Array()
var _fixed := PackedByteArray()
var _links := PackedInt32Array()
var _lengths := PackedFloat32Array()
var _uv := PackedVector2Array()
var _index := PackedInt32Array()
var _accumulator := 0.0

func setup(goal_side: float, mat: Material) -> void:
	side = goal_side
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var z := side * 52.5
	var rows := TOP_ROWS + BACK_ROWS
	# Roof and back form one sheet hanging from the crossbar.
	for r in range(rows + 1):
		for c in range(COLUMNS):
			var x := lerpf(-3.66, 3.66, float(c) / (COLUMNS - 1))
			var p: Vector3
			var v: float
			if r <= TOP_ROWS:
				var t := float(r) / TOP_ROWS
				p = Vector3(x, 2.44, z + side * 2.15 * t)
				v = 2.15 * t
			else:
				var t := float(r - TOP_ROWS) / BACK_ROWS
				p = Vector3(x, lerpf(2.44, 0.04, t), z + side * lerpf(2.15, 2.75, t))
				v = 2.15 + 2.47 * t
			_point(p, r == 0 or r == TOP_ROWS or r == rows or c == 0 or c == COLUMNS - 1, Vector2(x, v))
	_grid(0, COLUMNS, rows + 1)
	for sx in [-1.0, 1.0]:
		var base := _points.size()
		for r in range(5):
			for c in range(5):
				var t := float(c) / 4.0
				var h := float(r) / 4.0
				var depth := lerpf(2.75, 2.15, h) * t
				_point(Vector3(sx * 3.66, lerpf(0.04, 2.44, h), z + side * depth), true, Vector2(depth, h * 2.4))
		_grid(base, 5, 5)
	_rest = _points.duplicate()
	_previous = _points.duplicate()
	_commit()

func _point(p: Vector3, pinned: bool, metres: Vector2) -> void:
	_points.append(p)
	_fixed.append(1 if pinned else 0)
	_uv.append(metres / 0.16)

func _grid(base: int, columns: int, rows: int) -> void:
	for r in range(rows):
		for c in range(columns):
			var i := base + r * columns + c
			if c + 1 < columns:
				_link(i, i + 1)
			if r + 1 < rows:
				_link(i, i + columns)
			if c + 1 < columns and r + 1 < rows:
				_index.append_array(PackedInt32Array([i, i + 1, i + columns, i + 1, i + columns + 1, i + columns]))

func _link(a: int, b: int) -> void:
	if _fixed[a] and _fixed[b]:
		return
	_links.append(a)
	_links.append(b)
	# A little slack lets the net bulge.
	_lengths.append(_points[a].distance_to(_points[b]) * 1.07)

func _commit() -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_INDEX] = _index
	var m := mesh as ArrayMesh
	if m == null:
		m = ArrayMesh.new()
		mesh = m
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func reset() -> void:
	awake = 0.0
	_points = _rest.duplicate()
	_previous = _rest.duplicate()
	_commit()

## Advance cloth against a ball. Returns how strongly the net is holding it, 0..1.
func step(delta: float, ball: Vector3, velocity: Vector3) -> float:
	_accumulator = minf(_accumulator + delta, 0.05)
	var hold := 0.0
	var moved := false
	while _accumulator >= 1.0 / 60.0:
		_accumulator -= 1.0 / 60.0
		hold = maxf(hold, _substep(1.0 / 60.0, ball, velocity))
		moved = true
	if moved:
		_commit()
	return hold

func _substep(dt: float, ball: Vector3, velocity: Vector3) -> float:
	var hold := 0.0
	var gravity := Vector3(0, -3.0, 0) * dt * dt
	var push := velocity * dt
	for i in range(_points.size()):
		if _fixed[i]:
			continue
		var p := _points[i]
		var next := p + (p - _previous[i]) * 0.965 + gravity + (_rest[i] - p) * 0.012
		var reach := next.distance_to(ball)
		if reach < 0.75:
			var grip := 1.0 - reach / 0.75
			next += push * grip
			hold = maxf(hold, grip)
		_previous[i] = p
		_points[i] = next
	for iteration in range(3):
		for k in range(_lengths.size()):
			var a := _links[k * 2]
			var b := _links[k * 2 + 1]
			var gap := _points[b] - _points[a]
			var length := gap.length()
			if length <= _lengths[k] or length < 0.0001:
				continue
			var fix := gap * ((length - _lengths[k]) / length)
			if _fixed[a]:
				_points[b] -= fix
			elif _fixed[b]:
				_points[a] += fix
			else:
				_points[a] += fix * 0.5
				_points[b] -= fix * 0.5
	return hold
