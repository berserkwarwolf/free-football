class_name FootballWorld
extends Node3D
## Procedural, original football stadium and animated 3-D player models.
## All geometry, lighting and materials are created locally, without assets or networking.

var camera: Camera3D
var team_colors: Array[Color] = [Color("#1358bb"), Color("#dc4528")]
var _old_team_colors: Array[Color] = []
var _players: Array[Dictionary] = []
var _ball: Node3D
var _ball_shadow: MeshInstance3D
var _owner_ring: MeshInstance3D
var _velocities: Array[float] = []
var _initialized := false
var _camera_initialized := false
var _camera_corner := false
var _last_ball := Vector2.ZERO
var _white: StandardMaterial3D
var _dark: StandardMaterial3D
var _goal_metal: StandardMaterial3D
var _unit_box: BoxMesh
var _limb_mesh: CylinderMesh
var atmosphere: Atmosphere
var arena: Arena
var effects: MatchEffects
var quality := 1
var _nets: Array[GoalNet] = []
var _grass: ShaderMaterial
var _asphalt: StandardMaterial3D
var _lamp: StandardMaterial3D
var _crowd: ShaderMaterial
var _flags: Array[ShaderMaterial] = []
var _contact: ShaderMaterial
var _contacts: MultiMesh
var _excitement := 0.0
var _last_owner := -1
# A goal is shown while the simulation waits: ball in the net, then kick-off.
var _goal_time := -1.0
var _goal_side := 1.0
var _goal_scorer := -1
var _goal_team := 0
var _goal_ball := Vector3.ZERO
var _goal_velocity := Vector3.ZERO
var _camera_target := Vector3.ZERO

const HALF_WIDTH := 34.0
const HALF_LENGTH := 52.5
const FOV := 58.0
## Slightly taller view on upright phones.
const PORTRAIT_FOV := 60.0
var portrait := false
## One per face in arte/jugadores.py.
const SKINS := ["#e0a988", "#7a4a33", "#cf9470", "#643c2b", "#d7a27a", "#9a6244"]
const HAIRS := ["#6b4426", "#1b1413", "#3a2519", "#17110f", "#1d1816", "#231714", "#a8763c", "#241813", "#59331f", "#120e0d", "#2a211d", "#3a2118", "#332019", "#171112", "#8a5a30", "#1f1614", "#16120f", "#1a1210"]
const GRASS_SHADER := """
shader_type spatial;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform sampler2D blades : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wet = 0.0;
uniform vec3 turf_light : source_color = vec3(0.4, 0.6, 0.2);
uniform vec3 turf_dark : source_color = vec3(0.2, 0.4, 0.1);
varying vec3 p;
void vertex(){ p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
float spot(vec2 q, vec2 radius) { return 1.0 - smoothstep(0.25, 1.0, length(q / radius)); }
void fragment(){
    // Noise is precomputed and mipmapped: cheaper than hashing and free of shimmer.
    vec3 blade = texture(blades, p.xz * 0.42).rgb;
    float fine = texture(blades, p.xz * vec2(0.95, 0.80) + 0.37).b;
    float broad = texture(field, p.xz * 0.017).r;
    float mid = texture(field, p.xz * 0.11).r;
    vec2 warped = p.xz + (vec2(broad, mid) - 0.5) * 5.0;
    // Mown bands lean towards or away from the viewer, so they swap with the camera.
    float phase = abs(fract((p.z + 52.5) / 12.0) - 0.5);
    float edge = fwidth(p.z) / 12.0 + 0.004;
    float lean = smoothstep(0.25 - edge, 0.25 + edge, phase) * 2.0 - 1.0;
    vec3 to_eye = normalize(CAMERA_POSITION_WORLD - p);
    float sheen = lean * clamp(to_eye.z * 1.6, -1.0, 1.0);
    // Flat bands of colour broken by long brush strokes.
    float stroke = texture(field, p.xz * vec2(0.52, 0.045) + broad * 0.2).r;
    float dabs = texture(blades, p.xz * vec2(1.10, 0.16)).b;
    vec3 turf = mix(turf_dark, turf_light, clamp(0.5 + 0.42 * sheen + (stroke - 0.5) * 0.7, 0.0, 1.0));
    turf *= 0.80 + 0.40 * dabs;
    turf = mix(turf, turf * vec3(1.18, 1.08, 0.80), smoothstep(0.52, 0.75, broad));
    // Wear follows play: goalmouths, penalty and centre spots, with ragged edges.
    float goalmouth = spot(vec2(warped.x, abs(warped.y) - 50.6), vec2(6.2, 3.0));
    float spots = spot(vec2(warped.x, abs(warped.y) - 41.5), vec2(1.6, 1.4)) + spot(warped, vec2(2.4, 2.0));
    float wear = clamp((goalmouth * 1.15 + spots * 0.7) * smoothstep(0.30, 0.68, mid * 0.6 + fine * 0.4), 0.0, 0.85);
    vec3 soil = mix(vec3(0.20, 0.185, 0.095), vec3(0.29, 0.265, 0.145), fine);
    vec3 c = mix(turf, soil, wear);
    float puddle = wet * smoothstep(0.63, 0.73, broad * 0.65 + mid * 0.35);
    ALBEDO = c * mix(1.0, 0.72, wet);
    vec3 n = vec3(blade.r - 0.5, 0.0, blade.g - 0.5) * mix(0.6, 0.4, wet) * (1.0 - puddle * 0.9);
    n.z += lean * 0.10;
    NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(n.x, 1.0, n.z)), 0.0)).xyz);
    ROUGHNESS = mix(mix(0.88, 0.60, wet), 0.10, puddle);
    SPECULAR = mix(0.22, 0.55, wet);
}"""
const CROWD_SHADER := """
shader_type spatial;
uniform float excitement = 0.0;
uniform float wet = 0.0;
varying float head;
varying vec3 face;
void vertex(){
    // The whole crowd is animated on the GPU from a per-seat phase.
    float beat = TIME * mix(1.1, 9.0 + INSTANCE_CUSTOM.a * 3.0, step(0.05, excitement)) + INSTANCE_CUSTOM.a * 40.0;
    VERTEX.y += abs(sin(beat)) * 0.34 * excitement * step(0.12, INSTANCE_CUSTOM.a);
    VERTEX.x += sin(beat * 0.5) * 0.030 * VERTEX.y;
    head = UV2.x;
    face = INSTANCE_CUSTOM.rgb;
}
void fragment(){
    ALBEDO = mix(COLOR.rgb, face, step(0.5, head)) * UV2.y * 0.82;
    ROUGHNESS = 0.9;
    SPECULAR = 0.2;
}"""
const FLAG_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 first : source_color;
uniform vec3 second : source_color;
uniform float amplitude = 0.16;
varying float fold;
void vertex(){
    // Travelling wave, pinned at the pole and growing towards the free edge.
    float k = UV.x;
    float at = TIME * 5.2 - k * 8.5 + UV.y * 1.3 + MODEL_MATRIX[3].x * 0.7;
    float w = sin(at) + 0.45 * sin(at * 1.7 + 1.0);
    VERTEX.z += w * amplitude * k;
    VERTEX.y -= k * k * amplitude * 0.8;
    float slope = (cos(at) + 0.76 * cos(at * 1.7 + 1.0)) * amplitude * 6.0 * k;
    NORMAL = normalize(vec3(slope, 0.0, 1.0));
    fold = w;
}
void fragment(){
    ALBEDO = mix(first, second, step(0.34, UV.y) * step(UV.y, 0.67)) * (0.88 + 0.12 * fold * 0.6);
    BACKLIGHT = ALBEDO * 0.45;
    ROUGHNESS = 0.85;
}"""
const CONTACT_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
uniform float floodlit = 0.0;
uniform float strength = 0.5;
void fragment(){
    vec2 q = (UV - 0.5) * 2.0;
    float core = pow(max(0.0, 1.0 - length(q) * 3.2), 1.3);
    // Four pylons cast four faint crossed shadows.
    vec2 d = abs(vec2(q.x * 0.80 + q.y * 0.60, -q.x * 0.60 + q.y * 0.80));
    vec2 e = abs(vec2(q.x * 0.80 - q.y * 0.60, q.x * 0.60 + q.y * 0.80));
    float arms = max(smoothstep(0.14, 0.02, d.y) * (1.0 - d.x), smoothstep(0.14, 0.02, e.x) * (1.0 - e.y));
    ALBEDO = vec3(0.004, 0.012, 0.006);
    ALPHA = clamp(core * strength + max(arms, 0.0) * 0.30 * floodlit, 0.0, 0.8);
}"""

func _ready() -> void:
	build()

func build() -> void:
	if _initialized:
		return
	_initialized = true
	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE
	_limb_mesh = CylinderMesh.new()
	_limb_mesh.top_radius = 0.5
	_limb_mesh.bottom_radius = 0.42
	_limb_mesh.height = 1.0
	_limb_mesh.radial_segments = 10
	_limb_mesh.rings = 1
	_white = _mat(Color("#f6f5e8"), 0.86)
	_dark = _mat(Color("#242a2b"), 0.9)
	_lamp = _unlit(Color("#f5f8ed"))
	_goal_metal = _mat(Color("#efefea"), 0.62)
	_old_team_colors = team_colors.duplicate()
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	atmosphere.build()
	arena = Arena.new()
	add_child(arena)
	arena.build(atmosphere.field)
	_pitch()
	_stadium()
	_goals()
	_merge_static()
	_flag_poles()
	_contact_shadows()
	effects = MatchEffects.new()
	add_child(effects)
	effects.build()
	for i in range(22):
		_players.append(_build_player(i, 0 if i < 11 else 1))
		_velocities.append(0.0)
	_ball = Node3D.new()
	_ball.name = "Football"
	add_child(_ball)
	_build_ball()
	_ball_shadow = _instance(_disk_mesh(0.16, 24), _shadow_mat(Color(0.01, 0.04, 0.02, 0.28)), Vector3(0, 0.038, 0))
	_owner_ring = _instance(_arc_mesh(0.64, 0.70, 0, TAU, 48), _unlit(Color("#68e5ec")), Vector3(0, 0.036, 0))
	_owner_ring.visible = false
	camera = Camera3D.new()
	camera.name = "BroadcastCamera"
	camera.fov = FOV
	camera.near = 0.2
	camera.far = 640.0
	camera.position = Vector3(0, 9, 16)
	add_child(camera)
	camera.look_at(Vector3(0, 0.6, -10))
	camera.current = true
	set_ambience(atmosphere.preset)
	set_quality(quality)

## 0 day, 1 sunset, 2 night, 3 rain.
func set_ambience(index: int) -> void:
	if not _initialized:
		return
	atmosphere.apply(index)
	var p := atmosphere.current()
	_grass.set_shader_parameter("wet", p.wet)
	_grass.set_shader_parameter("turf_light", p.turf_light)
	_grass.set_shader_parameter("turf_dark", p.turf_dark)
	arena.apply(p)
	_contact.set_shader_parameter("floodlit", p.stars)
	_asphalt.roughness = 0.35 if p.wet > 0.0 else 0.92
	for model in _players:
		model["material"].set_shader_parameter("wet", p.wet)
		model["material"].set_shader_parameter("rim", p.rim)
		model["material"].set_shader_parameter("rim_power", p.rim_power)

## 0 low, 1 medium, 2 high.
func set_quality(level: int) -> void:
	quality = clampi(level, 0, 2)
	if not _initialized:
		return
	atmosphere.set_quality(quality)
	arena.set_quality(quality)
	_contact.set_shader_parameter("strength", 0.75 if quality == 0 else 0.5)
	var viewport := get_viewport()
	if viewport:
		# Pixels of error allowed before a player drops to a lighter mesh.
		viewport.mesh_lod_threshold = [4.0, 2.0, 1.0][quality]
		viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]

## Join the fixed scenery that shares a material into a single draw call.
func _merge_static() -> void:
	var groups := {}
	for node in find_children("*", "MeshInstance3D", true, false):
		var item := node as MeshInstance3D
		if atmosphere.is_ancestor_of(item) or arena.is_ancestor_of(item) or item is GoalNet or item.mesh is ImmediateMesh or item.material_override == _grass:
			continue
		var place := item.transform
		var parent := item.get_parent()
		while parent != self:
			place = (parent as Node3D).transform * place
			parent = parent.get_parent()
		var key := "%d/%d" % [item.material_override.get_instance_id(), item.cast_shadow]
		if not groups.has(key):
			groups[key] = {"mat": item.material_override, "shadow": item.cast_shadow, "st": SurfaceTool.new()}
			groups[key].st.begin(Mesh.PRIMITIVE_TRIANGLES)
		groups[key].st.append_from(item.mesh, 0, place)
		item.queue_free()
	for key in groups:
		var merged := _instance(groups[key].st.commit(), groups[key].mat, Vector3.ZERO)
		merged.cast_shadow = groups[key].shadow

func _flag_poles() -> void:
	# Corner flags plus team banners along the roofs, all waving in the shader.
	for i in range(3):
		var m := Atmosphere.material(FLAG_SHADER)
		m.set_shader_parameter("amplitude", 0.05 if i == 2 else 0.24)
		_flags.append(m)
	_flags[2].set_shader_parameter("first", Color("#efba35"))
	_flags[2].set_shader_parameter("second", Color("#d8482f"))
	var small := _cloth_mesh(Vector2(0.42, 0.28), 6, 3)
	var large := _cloth_mesh(Vector2(3.0, 1.8), 12, 4)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_instance(small, _flags[2], Vector3(sx * 34.0, 1.22, sz * 52.5)).rotation.y = 0.5
	for team in range(2):
		var sz := -1.0 if team == 1 else 1.0
		for k in range(5):
			var x := -32.0 + k * 16.0
			var foot := Vector3(x, 11.2, sz * 78.5)
			_tube(foot, foot + Vector3(0, 4.6, 0), 0.10, _goal_metal)
			_instance(large, _flags[team], foot + Vector3(0, 2.7, 0))
	_paint_flags()

func _paint_flags() -> void:
	arena.set_teams(team_colors)
	for team in range(2):
		_flags[team].set_shader_parameter("first", team_colors[team])
		_flags[team].set_shader_parameter("second", Color("#f2f2ea"))

func _cloth_mesh(size: Vector2, across: int, down: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in range(down + 1):
		for x in range(across + 1):
			var uv := Vector2(float(x) / across, float(y) / down)
			st.set_uv(uv)
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(uv.x * size.x, (1.0 - uv.y) * size.y, 0))
	for y in range(down):
		for x in range(across):
			var i := y * (across + 1) + x
			for k in [i, i + 1, i + across + 1, i + 1, i + across + 2, i + across + 1]:
				st.add_index(k)
	return st.commit()

func _contact_shadows() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.6, 2.6)
	_contacts = MultiMesh.new()
	_contacts.transform_format = MultiMesh.TRANSFORM_3D
	_contacts.mesh = plane
	_contacts.instance_count = 22
	_contact = Atmosphere.material(CONTACT_SHADER)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _contacts
	node.material_override = _contact
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-40, -1, -60), Vector3(80, 3, 120))
	add_child(node)

func _mat(col: Color, roughness := 0.9) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = col
	material.roughness = roughness
	return material

func _unlit(col: Color) -> StandardMaterial3D:
	var m := _mat(col)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _shadow_mat(col: Color) -> StandardMaterial3D:
	var m := _unlit(col)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m

func _instance(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _box(pos: Vector3, size: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := _instance(_unit_box, mat, pos, parent)
	mi.scale = size
	return mi

func _tube(a: Vector3, b: Vector3, diameter: float, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := _instance(_limb_mesh, mat, (a + b)*0.5, parent)
	var diff := b - a
	mi.scale = Vector3(diameter, diff.length(), diameter)
	mi.quaternion = Quaternion(Vector3.UP, diff.normalized())
	return mi

func _pitch() -> void:
	_grass = Atmosphere.material(GRASS_SHADER)
	var height := Atmosphere.noise_image(256, 0.09, 5, 0.0)
	var relief := height.duplicate() as Image
	relief.convert(Image.FORMAT_RGBA8)
	relief.bump_map_to_normal_map(7.0)
	# Keep the slope in RG and the raw height in B: one fetch, two uses.
	for y in range(256):
		for x in range(256):
			var c := relief.get_pixel(x, y)
			c.b = height.get_pixel(x, y).r
			relief.set_pixel(x, y, c)
	relief.generate_mipmaps()
	_grass.set_shader_parameter("blades", ImageTexture.create_from_image(relief))
	_grass.set_shader_parameter("field", atmosphere.field)
	_box(Vector3(0, -0.1, 0), Vector3(83, 0.2, 121), _grass).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_asphalt = _mat(Color("#3d4447"),0.92)
	_box(Vector3(0,-0.31,0),Vector3(175,0.4,201),_asphalt)
	var white := _mat(Color("#e4e7d7"))
	# Boundary, midfield and areas.
	_mark(Vector2(-34,-52.5),Vector2(34,-52.5),white)
	_mark(Vector2(-34,52.5),Vector2(34,52.5),white)
	_mark(Vector2(-34,-52.5),Vector2(-34,52.5),white)
	_mark(Vector2(34,-52.5),Vector2(34,52.5),white)
	_mark(Vector2(-34,0),Vector2(34,0),white)
	_instance(_arc_mesh(9.09,9.21,0,TAU,80),white,Vector3(0,0.011,0))
	_instance(_disk_mesh(0.105,24),white,Vector3(0,0.012,0))
	for sign_z in [-1.0,1.0]:
		var sz: float = sign_z
		_box_area(20.16,16.5,sz,white)
		_box_area(9.16,5.5,sz,white)
		_instance(_disk_mesh(0.11,24),white,Vector3(0,0.012,sz*41.5))
		var ca := -PI * 0.793 if sz > 0.0 else PI * 0.793
		var cb := -PI * 0.207 if sz > 0.0 else PI * 0.207
		_instance(_arc_mesh(9.09,9.21,minf(ca,cb),maxf(ca,cb),36),white,Vector3(0,0.012,sz*41.5))
		for sign_x in [-1.0,1.0]:
			var sx: float = sign_x
			var begin := atan2(-sz,-sx)-PI/4.0
			_instance(_arc_mesh(0.95,1.05,begin,begin+PI/2.0,20),white,Vector3(sx*34,0.014,sz*52.5))
			var flag_base := Vector3(sx*34,0,sz*52.5)
			_tube(flag_base,flag_base+Vector3(0,1.5,0),0.035,_goal_metal)

func _mark(a: Vector2,b: Vector2,mat: Material,width := 0.12) -> void:
	var diff := b-a
	var c := (a+b)*0.5
	var mesh := _box(Vector3(c.x,0.008,c.y),Vector3(width,0.012,diff.length()+0.04),mat)
	mesh.rotation.y = atan2(diff.x,diff.y)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _box_area(half: float,depth: float,sgn: float,mat: Material) -> void:
	var start := sgn*52.5
	var finish := sgn*(52.5-depth)
	_mark(Vector2(-half,start),Vector2(-half,finish),mat)
	_mark(Vector2(half,start),Vector2(half,finish),mat)
	_mark(Vector2(-half,finish),Vector2(half,finish),mat)

func _arc_mesh(inner: float, outer: float, start: float, end: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a := lerpf(start,end,float(i)/segments)
		var b := lerpf(start,end,float(i+1)/segments)
		var p := Vector3(cos(a)*inner,0,sin(a)*inner)
		var q := Vector3(cos(a)*outer,0,sin(a)*outer)
		var s := Vector3(cos(b)*inner,0,sin(b)*inner)
		var t := Vector3(cos(b)*outer,0,sin(b)*outer)
		for v in [p,q,s,q,t,s]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()

func _disk_mesh(radius: float, segments: int) -> ArrayMesh:
	return _arc_mesh(0,radius,0,TAU,segments)

func _goals() -> void:
	var net := Atmosphere.material(GoalNet.SHADER)
	for sg in [-1.0,1.0]:
		var s: float = sg
		var z := s*HALF_LENGTH
		var rear := z+s*2.75
		var top_rear := z+s*2.15
		var a := Vector3(-3.66,0.04,z)
		var b := Vector3(3.66,0.04,z)
		var c := Vector3(-3.66,2.44,z)
		var d := Vector3(3.66,2.44,z)
		_tube(a,c,0.14,_goal_metal)
		_tube(b,d,0.14,_goal_metal)
		_tube(c,d,0.14,_goal_metal)
		var e := Vector3(-3.66,0.04,rear)
		var f := Vector3(3.66,0.04,rear)
		var g := Vector3(-3.66,2.44,top_rear)
		var h := Vector3(3.66,2.44,top_rear)
		for pair in [[a,e],[b,f],[e,f],[e,g],[f,h],[g,h],[c,g],[d,h]]:
			_tube(pair[0],pair[1],0.04,_goal_metal)
		var cloth := GoalNet.new()
		cloth.setup(s,net)
		add_child(cloth)
		_nets.append(cloth)

func _stadium() -> void:
	var structure := _mat(Color("#2b2d3e"))
	var treads := _mat(Color("#34374a"))
	var blue := _mat(Color("#34406e"))
	var fascia := _mat(Color("#2e3354"))
	var steel := _mat(Color("#9aa3a6"),0.55)
	var board := _mat(Color("#2f4a86"))
	var board_alt := _mat(Color("#7a3038"))
	var crowd_material := _mat(Color.WHITE)
	crowd_material.vertex_color_use_as_albedo = true
	var r := RandomNumberGenerator.new()
	r.seed = 9341
	var crowd_palette: Array[Color] = [
		Color("#39408c"),Color("#4a62b8"),Color("#7f95d8"),Color("#d0d6f2"),Color("#3a6cc0"),
		Color("#a8566a"),Color("#5a4a9c"),Color("#4d92c4"),Color("#8d9ce0"),Color("#2f3470")
	]
	var seat_mesh := BoxMesh.new()
	seat_mesh.size = Vector3(0.50,0.30,0.46)
	var person_trans: Array[Transform3D] = []
	var person_colors: Array[Color] = []
	var person_faces: Array[Color] = []
	var seat_trans: Array[Transform3D] = []
	var seat_colors: Array[Color] = []
	# Four independently constructed stands; rows step upward into a bowl.
	for stand in range(4):
		var side := stand < 2
		var sgn := -1.0 if stand % 2 == 0 else 1.0
		var start := 45.5 if side else 66.5
		var length := 122.0 if side else 82.0
		var columns := int(length/1.05)
		var yaw := PI/2.0*sgn if side else (0.0 if sgn>0 else PI)
		var outward := Vector3(sgn,0,0) if side else Vector3(0,0,sgn)
		var stand_root := Node3D.new()
		stand_root.position = outward*start
		stand_root.rotation.y = yaw
		add_child(stand_root)
		_box(Vector3(0,0.9,0),Vector3(length,1.8,0.65),fascia,stand_root)
		for row in range(13):
			var rz := 1.4+row*1.03
			var ht := 0.95+row*0.53
			_box(Vector3(0,ht*0.5,rz),Vector3(length,ht,1.045),structure,stand_root)
			_box(Vector3(0,ht+0.025,rz),Vector3(length,0.06,1.04),treads,stand_root)
			var basis := Basis(Vector3.UP,yaw)
			for column in range(columns):
				if column%19 in [0,1]:
					continue
				var local := Vector3((float(column)/columns-0.5)*length,ht+0.19,rz+0.12)
				var pos := outward*start + basis*local
				seat_trans.append(Transform3D(basis,pos))
				seat_colors.append(Color("#2c3560") if row<7 else Color("#343d68"))
				if r.randf()>0.90:
					continue
				var t := pos+Vector3(0,0.39,0)
				var height := r.randf_range(0.94,1.08)
				var person_basis := basis.scaled(Vector3(height,height,height))
				person_trans.append(Transform3D(person_basis,t))
				person_colors.append(crowd_palette[r.randi_range(0,crowd_palette.size()-1)])
				var face := Color(["#cdaa92","#a77552","#74513b","#dfbfa3","#4e3930"][r.randi_range(0,4)]).srgb_to_linear()
				face.a = r.randf()
				person_faces.append(face)
		var back := 14.0
		_box(Vector3(0,8.0,back),Vector3(length,1.2,0.65),blue,stand_root)
		_box(Vector3(0,10.0,back+0.4),Vector3(length,0.5,0.85),fascia,stand_root)
		_box(Vector3(0,11.1,back-2.0),Vector3(length,0.26,5.5),steel,stand_root)
		for c in range(0,int(length),12):
			var x := c-length*0.5
			_box(Vector3(x,9.45,back),Vector3(0.18,3.2,0.32),steel,stand_root)
	_multi(seat_mesh,crowd_material,seat_trans,seat_colors)
	_crowd = Atmosphere.material(CROWD_SHADER)
	for i in range(person_colors.size()):
		person_colors[i] = person_colors[i].srgb_to_linear().lerp(person_colors[i],0.45)
	_multi(_spectator_mesh(),_crowd,person_trans,person_colors,person_faces)
	# Perimeter signage (original graphic bars, no trademarks).
	for sg in [-1.0,1.0]:
		var s: float = sg
		for i in range(14):
			var z := -52.0+i*8.0
			var mat := board if i%3 != 1 else board_alt
			_box(Vector3(s*43,0.52,z),Vector3(0.16,1.0,7.88),mat)
			_box(Vector3(s*42.90,0.48,z-2.4),Vector3(0.025,0.115,2.8),_white)
			_box(Vector3(s*42.90,0.71,z+1.4),Vector3(0.025,0.07,4.1),_white)
		for i in range(10):
			var x := -36.0+i*8.0
			var mat := board_alt if i%3 != 0 else board
			_box(Vector3(x,0.52,s*62.5),Vector3(7.88,1.0,0.16),mat)
			_box(Vector3(x-1.6,0.52,s*62.40),Vector3(4.1,0.08,0.025),_white)
		for sx in [-1.0,1.0]:
			_light_tower(Vector3(sx*62.5,0,s*81.0),steel)

func _multi(mesh: Mesh, mat: Material, transforms: Array[Transform3D], colors: Array[Color], custom: Array[Color] = []) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = not custom.is_empty()
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		multi.set_instance_transform(i,transforms[i])
		multi.set_instance_color(i,colors[i])
		if not custom.is_empty():
			multi.set_instance_custom_data(i,custom[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

## Seated fan in 40 triangles, a third of the former capsule and sphere.
## UV2 = (is head, baked occlusion).
func _spectator_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for part in [[[-0.26,0.13,0.45],[0.02,0.20,0.8],[0.20,0.17,1.0],[0.26,0.05,1.0]],[[0.23,0.05,0.7],[0.31,0.10,1.0],[0.40,0.095,1.0],[0.46,0.01,1.0]]]:
		var is_head := 1.0 if part[0][0] > 0.0 else 0.0
		for k in range(3):
			for s in range(5):
				var corners := []
				for c in [[k,s],[k,s+1],[k+1,s],[k+1,s+1]]:
					var ring: Array = part[c[0]]
					var a: float = TAU*c[1]/5.0
					corners.append([Vector3(cos(a)*ring[1],ring[0],sin(a)*ring[1]*(1.0 if is_head > 0.0 else 0.75)),ring[2]])
				for v in [0,1,2,1,3,2]:
					st.set_uv2(Vector2(is_head,corners[v][1]))
					st.add_vertex(corners[v][0])
	st.generate_normals()
	return st.commit()

func _light_tower(pos: Vector3, mat: Material) -> void:
	var p := Node3D.new()
	p.position = pos
	add_child(p)
	p.rotation.y = atan2(pos.x,pos.z)
	_box(Vector3(0,9,0),Vector3(0.42,18,0.42),mat,p)
	_box(Vector3(0,19,0),Vector3(4.2,2.4,0.48),_dark,p)
	for x in range(6):
		for y in range(3):
			_box(Vector3(-1.65+x*0.66,18.3+y*0.7,-0.26),Vector3(0.5,0.53,0.06),_lamp,p)

func _build_player(index: int, team: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Player%d"%index
	add_child(root)
	# Slight height differences keep the squad from looking cloned.
	root.scale = Vector3.ONE*(0.965+0.016*float((index*7)%6))
	var skeleton := PlayerModel.create_skeleton()
	root.add_child(skeleton)
	var material := ShaderMaterial.new()
	material.shader = PlayerModel.shader()
	material.set_shader_parameter("beard",[0.0,0.85,0.35,0.0,0.7,0.2,0.0][index%7])
	material.set_shader_parameter("sleeves",1.0 if index%4==2 or index%11==0 else 0.0)
	material.set_shader_parameter("gloves",1.0 if index%11==0 else 0.0)
	material.set_shader_parameter("boots",Color(["#e8c33c","#d8dce8","#e05a3a","#e8a030"][index%4]))
	material.set_shader_parameter("folds",_grass.get_shader_parameter("blades"))
	var face := (index*5+team*2)%PlayerModel.FACES
	material.set_shader_parameter("skin",Color(SKINS[face]))
	material.set_shader_parameter("hair",Color(HAIRS[(face+(index%3)*6)%HAIRS.size()]))
	material.set_shader_parameter("iris",Color(["#4a6f8f","#3a2114","#5a6a3a","#2f1a10","#4a2c18","#3a2214"][face]))
	var skin := skeleton.create_skin_from_rest_transforms()
	for mesh in [PlayerModel.body(),PlayerModel.head(face)]:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = material
		skeleton.add_child(part)
		part.skin = skin
		part.skeleton = NodePath("..")
	var back := BoneAttachment3D.new()
	skeleton.add_child(back)
	back.bone_name = "SPINE"
	var label := Label3D.new()
	label.text = str(index%11+1)
	label.font_size = 96
	label.pixel_size = 0.00195
	label.outline_size = 5
	label.modulate = Color("#f7f8ee")
	label.outline_modulate = Color(0,0,0,0.38)
	label.position = Vector3(0,0.21,0.150)
	label.no_depth_test = false
	label.visibility_range_end = 48.0
	back.add_child(label)
	var model := {"root":root,"skeleton":skeleton,"material":material,"label":label,
		"last":Vector2.ZERO,"gait":float(index)*0.7,"team":team,"index":index,"first":true,
		"action":"","action_time":0.0,"action_length":1.0,"action_side":1.0}
	_dress(model)
	return model

func _dress(model: Dictionary) -> void:
	var team: int = model["team"]
	var material: ShaderMaterial = model["material"]
	var shirt := team_colors[team]
	# Dyed cloth, not plastic: the flag colour a little deeper.
	shirt = Color.from_hsv(shirt.h,minf(1.0,shirt.s*1.04),shirt.v*0.70)
	var shorts := shirt.darkened(0.42)
	# Warm kits take gold trim, cold ones take sky blue, pale ones a dark tone.
	var warm := shirt.h < 0.17 or shirt.h > 0.85
	var accent := Color("#f6c445") if warm else Color("#5cc0e4")
	if shirt.s < 0.2:
		accent = Color("#3d4a78")
	elif shirt.h > 0.10 and shirt.h < 0.17:
		accent = Color("#2c4a8c")
	if model["index"]%11 == 0:
		# Goalkeepers wear their own colour, as the laws require.
		shirt = Color("#d7dd3c") if team == 0 else Color("#2b2f38")
		shorts = Color("#20252b")
		accent = Color("#3a7f5c") if team == 0 else Color("#e8894a")
	material.set_shader_parameter("shirt",shirt)
	material.set_shader_parameter("shorts",shorts)
	material.set_shader_parameter("socks",shirt.lightened(0.08))
	material.set_shader_parameter("accent",accent)
	material.set_shader_parameter("kit",2.0 if model["index"]%11 == 0 else float(team))

func _act(model: Dictionary, action: String, length: float, side := 1.0) -> void:
	model["action"] = action
	model["action_time"] = 0.0
	model["action_length"] = length
	model["action_side"] = side

## Show the actions both players picked in a one-on-one.
func play_duel(info: Dictionary) -> void:
	var side := 1.0 if randf() < 0.5 else -1.0
	_act(_players[info.attacker],"feint" if info.attack != 2 else "kick",0.7 if info.attack != 2 else PlayerModel.KICK_TIME,side)
	_act(_players[info.defender],["slide","kick","guard"][info.defence],[1.1,PlayerModel.KICK_TIME,0.7][info.defence],side)

func _pose_model(model: Dictionary, delta: float, stride: float) -> void:
	var action: String = model["action"]
	var t := 0.0
	if action != "":
		model["action_time"] += delta
		t = model["action_time"]/model["action_length"]
		if model.get("hold",false):
			# Waiting for the user's first-time finish: just before contact.
			model["action_time"] = 0.22*float(model["action_length"])
			t = 0.22
		if t >= 1.0:
			if action in ["throw_ready","celebrate"]:
				t = fmod(t,1.0)
			else:
				action = ""
				model["action"] = ""
	PlayerModel.pose(model["skeleton"],model["gait"],stride,action,t,model["action_side"])

func _build_ball() -> void:
	# Original geometric pentagon markings on a spherical ball.
	var sphere := SphereMesh.new()
	sphere.radius = 0.11
	sphere.height = 0.22
	sphere.radial_segments = 20
	sphere.rings = 12
	_instance(sphere,_white,Vector3.ZERO,_ball)
	var phi := (1.0+sqrt(5.0))*0.5
	var centers := [
		Vector3(0,1,phi),Vector3(0,1,-phi),Vector3(0,-1,phi),Vector3(0,-1,-phi),
		Vector3(1,phi,0),Vector3(-1,phi,0),Vector3(1,-phi,0),Vector3(-1,-phi,0),
		Vector3(phi,0,1),Vector3(phi,0,-1),Vector3(-phi,0,1),Vector3(-phi,0,-1)
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for center in centers:
		var n: Vector3 = center.normalized()
		var u := n.cross(Vector3.UP).normalized()
		if u.length_squared()<0.01:
			u = n.cross(Vector3.RIGHT).normalized()
		var v := n.cross(u).normalized()
		for i in range(5):
			var a := TAU*i/5.0
			var b := TAU*(i+1)/5.0
			var p := (n+u*cos(a)*0.37+v*sin(a)*0.37).normalized()
			var q := (n+u*cos(b)*0.37+v*sin(b)*0.37).normalized()
			var m := (p+q+n).normalized()
			for tri in [[p,n,m],[n,q,m],[q,p,m]]:
				for vert in tri:
					st.set_normal(vert)
					st.add_vertex(vert*0.1118)
	_instance(st.commit(),_mat(Color("#c08a35"),0.45),Vector3.ZERO,_ball)

func set_team_colors(colors: Array[Color]) -> void:
	if colors.size() != 2:
		return
	team_colors = colors.duplicate()
	if _initialized:
		_resolve_team_colors()

func _resolve_team_colors() -> void:
	if _old_team_colors == team_colors:
		return
	_old_team_colors = team_colors.duplicate()
	for model in _players:
		_dress(model)
	_paint_flags()

func sync(match_data, delta: float) -> void:
	if not _initialized:
		build()
	_resolve_team_colors()
	if _goal_time >= 0.0:
		_play_goal(delta)
		return
	_excitement = move_toward(_excitement,0.0,delta*0.4)
	_crowd.set_shader_parameter("excitement",_excitement)
	_detect_actions(match_data)
	var players_data: Array = match_data.players
	for i in range(mini(players_data.size(),_players.size())):
		var source: Dictionary = players_data[i]
		var model := _players[i]
		var p: Vector2 = source.get("pos",Vector2.ZERO)
		var facing: Vector2 = source.get("facing",Vector2(0,-1))
		var team: int = source.get("team",model["team"])
		var root: Node3D = model["root"]
		if model["team"] != team:
			model["team"] = team
			_dress(model)
		var change: Vector2 = p-model["last"]
		var speed := change.length()/maxf(delta,0.001)
		if model["first"] or change.length()>15:
			speed=0
			model["first"]=false
		if facing.length_squared()<0.02:
			facing=Vector2(0,-1 if team==0 else 1)
		var target_yaw := atan2(-facing.x,-facing.y)
		root.rotation.y = lerp_angle(root.rotation.y,target_yaw,clampf(delta*14,0,1))
		root.position = Vector3(p.x,0,p.y)
		var label: Label3D = model["label"]
		var number_text := str(source.get("number",i%11+1))
		if label.text != number_text:
			label.text = number_text
		_velocities[i] = lerpf(_velocities[i],clampf(speed,0,9),clampf(delta*10,0,1))
		var stride := clampf(_velocities[i]/4.5,0,1)
		model["gait"] = float(model["gait"])+delta*(1.6+_velocities[i]*1.52)
		_pose_model(model,delta,stride)
		_contacts.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(p.x,0.024,p.y)))
		model["last"] = p
	# Roll and spin are visual only. Simulation supplies ground coordinates and vertical lift.
	var ball_pos: Vector2 = match_data.ball_pos
	var ball_height: float = maxf(0.0,match_data.ball_height)
	var movement := ball_pos-_last_ball
	if movement.length_squared()>0.00001 and movement.length()<20:
		var axis := Vector3(movement.y,0,-movement.x).normalized()
		_ball.rotate(axis,movement.length()/0.11)
	_ball.position = Vector3(ball_pos.x,0.115+ball_height,ball_pos.y)
	effects.trail(_ball.position,match_data.ball_velocity.length() if match_data.owner < 0 else 0.0,camera)
	_ball_shadow.position = Vector3(ball_pos.x,0.037,ball_pos.y)
	_ball_shadow.scale = Vector3.ONE*(1.0+minf(1.0,ball_height*0.12))
	_last_ball = ball_pos
	var owner: int = match_data.owner
	var user_team: int = match_data.user_team
	var controlled: bool = owner>=0 and owner<players_data.size() and players_data[owner].get("team",-1)==user_team
	_owner_ring.visible = controlled
	if controlled:
		var p: Vector2 = players_data[owner].get("pos",ball_pos)
		_owner_ring.position = Vector3(p.x,0.034,p.y)
	_camera_sync(match_data,delta,controlled)
	atmosphere.follow(camera)
	arena.follow(camera,_ball.position,_excitement)

## Turn simulation events into gestures. Purely visual: no rule reads them.
func _detect_actions(match_data) -> void:
	var owner: int = match_data.owner
	for i in range(_players.size()):
		if _players[i]["action"] == "throw_ready" and (match_data.phase != "throw_in" or i != owner):
			_act(_players[i],"throw",PlayerModel.THROW_TIME)
	if match_data.phase == "throw_in" and owner >= 0:
		if _players[owner]["action"] != "throw_ready":
			_act(_players[owner],"throw_ready",1.0)
	elif match_data.aerial != "" and owner >= 0:
		if _players[owner]["action"] != match_data.aerial:
			_act(_players[owner],match_data.aerial,0.75)
			_players[owner]["hold"] = true
	elif _last_owner >= 0 and owner < 0 and match_data.phase == "playing":
		var held: bool = _players[_last_owner].get("hold",false)
		_players[_last_owner]["hold"] = false
		if held or _players[_last_owner]["action"] == "":
			if not held:
				_act(_players[_last_owner],"kick",PlayerModel.KICK_TIME)
			var v: Vector2 = match_data.ball_velocity
			effects.kick(Vector3(match_data.ball_pos.x,0.04,match_data.ball_pos.y),Vector3(v.x,0,v.y).normalized())
	if match_data.aerial == "":
		for model in _players:
			model["hold"] = false
	_last_owner = owner
	if owner >= 0 or match_data.ball_velocity.length() < 13.0:
		return
	for i in [0,11]:
		var model: Dictionary = _players[i]
		if model["action"] != "":
			continue
		var keeper: Vector2 = match_data.players[i].pos
		var v: Vector2 = match_data.ball_velocity
		var gap: float = keeper.y-match_data.ball_pos.y
		if absf(keeper.y) < 45.0 or absf(gap) > 9.0 or gap*v.y <= 0.0:
			continue
		# Where the ball will cross the keeper's own line.
		var reach: float = match_data.ball_pos.x+v.x*(gap/v.y)-keeper.x
		if absf(reach) > 0.5 and absf(reach) < 4.5:
			var right: float = cos(model["root"].rotation.y)
			_act(model,"dive",PlayerModel.DIVE_TIME,signf(reach*right))

## Freeze play for the visual aftermath of a goal. The score already counted.
func start_goal(info: Dictionary) -> void:
	_goal_time = 0.0
	_goal_team = info.team
	_goal_scorer = info.scorer
	_goal_side = signf(info.pos.y)
	_goal_ball = Vector3(info.pos.x,0.115+info.height,info.pos.y)
	_goal_velocity = Vector3(info.velocity.x,info.vertical,info.velocity.y)
	_owner_ring.visible = false
	effects.celebrate(_goal_side,team_colors[_goal_team])
	for i in range(_players.size()):
		if _players[i]["team"] == _goal_team:
			_act(_players[i],"celebrate",2.4)

func set_portrait(value: bool) -> void:
	if value == portrait:
		return
	portrait = value
	_camera_initialized = false
	camera.fov = _play_fov()

func _play_fov() -> float:
	return PORTRAIT_FOV if portrait else FOV

func goal_playing() -> bool:
	return _goal_time >= 0.0

func end_goal() -> void:
	if _goal_time < 0.0:
		return
	_goal_time = -1.0
	_excitement = 0.6
	_last_owner = -1
	_camera_initialized = false
	camera.fov = _play_fov()
	effects.clear_trail()
	for net in _nets:
		net.reset()
	for model in _players:
		model["first"] = true
		model["action"] = ""

func _play_goal(delta: float) -> void:
	_goal_time += delta
	_excitement = move_toward(_excitement,1.0,delta*4.0)
	_crowd.set_shader_parameter("excitement",_excitement)
	var net := _nets[0 if _goal_side < 0.0 else 1]
	var hold := net.step(delta,_goal_ball,_goal_velocity)
	# The cloth absorbs the shot; gravity then drops the ball inside the goal.
	_goal_velocity.y -= 9.81*delta
	if hold > 0.0:
		_goal_velocity *= exp(-delta*13.0*hold)
	_goal_ball += _goal_velocity*delta
	var depth := (_goal_ball.z*_goal_side)-HALF_LENGTH
	if depth > 2.75:
		_goal_ball.z = _goal_side*(HALF_LENGTH+2.75)
		_goal_velocity.z *= -0.15
	_goal_ball.x = clampf(_goal_ball.x,-3.5,3.5)
	if _goal_ball.y < 0.115:
		_goal_ball.y = 0.115
		_goal_velocity = Vector3(_goal_velocity.x*0.8,absf(_goal_velocity.y)*0.35,_goal_velocity.z*0.8)
	_ball.position = _goal_ball
	_ball.rotate(Vector3.RIGHT,_goal_velocity.z*delta/0.11*0.4)
	_ball_shadow.position = Vector3(_goal_ball.x,0.037,_goal_ball.z)
	effects.clear_trail()
	for i in range(_players.size()):
		_velocities[i] = move_toward(_velocities[i],0.0,delta*12.0)
		_players[i]["gait"] += delta*(1.6+_velocities[i]*1.52)
		_pose_model(_players[i],delta,clampf(_velocities[i]/4.5,0,1))
	# Long lens from the touchline: compresses goal, net and crowd together.
	var side := -1.0 if _goal_ball.x > 0.0 else 1.0
	var from := Vector3(side*15.0,3.4,_goal_side*(HALF_LENGTH-17.0))
	var to := Vector3(0,1.5,_goal_side*(HALF_LENGTH+1.0))
	camera.position = from+Vector3(-side*_goal_time*0.7,0,0)
	camera.fov = lerpf(31.0,25.0,smoothstep(0.0,2.6,_goal_time))*(1.9 if portrait else 1.0)
	camera.look_at(to)
	atmosphere.follow(camera)
	arena.follow(camera,_ball.position,_excitement)

func _camera_sync(match_data,delta: float,controlled: bool) -> void:
	# Camera always sits behind the play, so a screen gesture reads as a shot
	# toward goal. Blend toward the next player or ball rather than cutting.
	var focus: Vector2 = match_data.ball_pos
	if controlled:
		var owner: int = match_data.owner
		var owner_p: Vector2 = match_data.players[owner].get("pos",focus)
		focus = owner_p.lerp(focus,0.32)
	var dir := float(match_data.direction(match_data.user_team))
	# Low and close behind the player, turned towards goal; nearer as it approaches.
	var goal := Vector2(0,dir*HALF_LENGTH)
	var near := 1.0-clampf((focus.distance_to(goal)-20.0)/32.0,0.0,1.0)
	var turn := clampf(atan2(goal.x-focus.x,maxf(1.0,(goal.y-focus.y)*dir)),-0.62,0.62)
	var ahead := Vector2(sin(turn),cos(turn)*dir)
	var back := lerpf(20.0,11.5,near) if portrait else lerpf(16.0,11.0,near)
	var height := lerpf(10.5,5.5,near) if portrait else lerpf(8.6,5.2,near)
	var look := lerpf(13.0,12.0,near)
	if match_data.duel.size() > 0:
		back = 9.0
		height = 4.2
		look = 5.0 if portrait else 1.0
	var desired := Vector3(clampf(focus.x-ahead.x*back,-38.0,38.0),height,focus.y-ahead.y*back)
	# Stay in front of the stand behind the user's own goal.
	var excess := maxf(0.0,absf(desired.z)-63.0)
	desired.z = clampf(desired.z,-63.0,63.0)
	desired.y += excess*0.35
	var target := Vector3(focus.x+ahead.x*look,0.7,clampf(focus.y+ahead.y*look,-54.0,54.0))
	# At a corner, a conventional goal-facing camera looks into the stands
	# and cuts off the penalty area. Stay inside the stadium safety margin
	# and look diagonally inwards, behind the corner kicker's facing.
	var at_corner: bool = match_data.phase == "corner"
	if at_corner:
		var side := signf(focus.x)
		var end := signf(focus.y)
		desired = Vector3(side*43.0,13.0,end*59.0)
		target = Vector3(side*24.0,0.5,end*48.5)
		if portrait:
			desired = Vector3(side*45.0,17.0,end*58.0)
			target = Vector3(side*18.0,0.5,end*46.0)
	# Snap to the corner composition immediately at this natural stoppage:
	# no delay before a touch gesture can reach the box. Resume smooth
	# tracking on the following live-ball frame.
	if not _camera_initialized or (at_corner and not _camera_corner):
		camera.position=desired
		_camera_target=target
		_camera_initialized=true
	else:
		var blend := 1.0-exp(-delta*(7.0 if controlled else 4.3))
		camera.position = camera.position.lerp(desired,blend)
		_camera_target = _camera_target.lerp(target,blend)
	_camera_corner=at_corner
	camera.look_at(_camera_target)

