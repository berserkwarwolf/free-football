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
var _shirt: Array[StandardMaterial3D] = []
var _shorts: Array[StandardMaterial3D] = []
var _socks: Array[StandardMaterial3D] = []
var _skin: Array[StandardMaterial3D] = []
var _hair: Array[StandardMaterial3D] = []
var _boots: StandardMaterial3D
var _white: StandardMaterial3D
var _dark: StandardMaterial3D
var _goal_metal: StandardMaterial3D
var _unit_sphere: SphereMesh
var _unit_box: BoxMesh
var _shirt_mesh: ArrayMesh
var _shorts_mesh: ArrayMesh
var _cap_mesh: CapsuleMesh
var _limb_mesh: CylinderMesh
var _boot_mesh: SphereMesh
var _camera_target := Vector3.ZERO

const HALF_WIDTH := 34.0
const HALF_LENGTH := 52.5

func _ready() -> void:
	build()

func build() -> void:
	if _initialized:
		return
	_initialized = true
	_unit_sphere = SphereMesh.new()
	_unit_sphere.radius = 0.5
	_unit_sphere.height = 1.0
	_unit_sphere.radial_segments = 12
	_unit_sphere.rings = 8
	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE
	_cap_mesh = CapsuleMesh.new()
	_cap_mesh.radius = 0.5
	_cap_mesh.height = 2.0
	_cap_mesh.radial_segments = 10
	_cap_mesh.rings = 4
	_limb_mesh = CylinderMesh.new()
	_limb_mesh.top_radius = 0.5
	_limb_mesh.bottom_radius = 0.42
	_limb_mesh.height = 1.0
	_limb_mesh.radial_segments = 10
	_limb_mesh.rings = 1
	_boot_mesh = SphereMesh.new()
	_boot_mesh.radius = 0.5
	_boot_mesh.height = 1.0
	_boot_mesh.radial_segments = 10
	_boot_mesh.rings = 5
	_shirt_mesh = _garment_mesh([
		Vector3(0.18, 0.0, 0.12), 
		Vector3(0.195, 0.17, 0.134),
		Vector3(0.225, 0.37, 0.143),
		Vector3(0.225, 0.45, 0.112),
		Vector3(0.125, 0.5, 0.092),
		Vector3(0.078, 0.518, 0.064)
	])
	_shorts_mesh = _garment_mesh([
		Vector3(0.205, 0.0, 0.12), Vector3(0.218, 0.09, 0.139),
		Vector3(0.206, 0.165, 0.13), Vector3(0.19, 0.19, 0.12)
	])
	_white = _mat(Color("#f6f5e8"), 0.86)
	_dark = _mat(Color("#242a2b"), 0.9)
	_goal_metal = _mat(Color("#efefea"), 0.62)
	_boots = _mat(Color("#172126"), 0.82)
	for shade in ["#d5a27f", "#a76a49", "#70432e", "#e1b18d", "#ad7859", "#563424"]:
		_skin.append(_mat(Color(shade), 0.91))
	for shade in ["#27231f", "#101716", "#5d3c25", "#574631", "#30231e"]:
		_hair.append(_mat(Color(shade), 0.88))
	_make_team_mats()
	_environment()
	_pitch()
	_stadium()
	_goals()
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
	camera.fov = 58.0
	camera.near = 0.2
	camera.far = 280.0
	camera.position = Vector3(0, 9, 16)
	add_child(camera)
	camera.look_at(Vector3(0, 0.6, -10))
	camera.current = true

func _make_team_mats() -> void:
	_shirt.clear()
	_shorts.clear()
	_socks.clear()
	_old_team_colors = team_colors.duplicate()
	for i in range(2):
		var color: Color = team_colors[i]
		_shirt.append(_mat(color, 0.87))
		_shorts.append(_mat(color.darkened(0.38), 0.91))
		_socks.append(_mat(color.lightened(0.08), 0.89))
	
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

func _garment_mesh(rings: Array) -> ArrayMesh:
	# Ring entries are (horizontal radius, height, sagittal radius).
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 18
	for r in range(rings.size() - 1):
		var a: Vector3 = rings[r]
		var b: Vector3 = rings[r + 1]
		for i in range(count):
			var phi := float(i) * TAU / count
			var psi := float(i + 1) * TAU / count
			var p := Vector3(a.x*cos(phi), a.y, a.z*sin(phi))
			var q := Vector3(a.x*cos(psi), a.y, a.z*sin(psi))
			var s := Vector3(b.x*cos(phi), b.y, b.z*sin(phi))
			var t := Vector3(b.x*cos(psi), b.y, b.z*sin(psi))
			for v in [p, q, s, q, t, s]:
				surface.add_vertex(v)
	surface.generate_normals()
	return surface.commit()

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

func _ellipsoid(pos: Vector3, size: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := _instance(_unit_sphere, mat, pos, parent)
	mi.scale = size
	return mi

func _tube(a: Vector3, b: Vector3, diameter: float, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := _instance(_limb_mesh, mat, (a + b)*0.5, parent)
	var diff := b - a
	mi.scale = Vector3(diameter, diff.length(), diameter)
	mi.quaternion = Quaternion(Vector3.UP, diff.normalized())
	return mi

func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#5b9bd5")
	sm.sky_horizon_color = Color("#c3d7e6")
	sm.ground_bottom_color = Color("#62727b")
	sm.ground_horizon_color = Color("#a5bcc9")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d6e4f5")
	env.ambient_light_energy = 0.70
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var e := WorldEnvironment.new()
	e.environment = env
	add_child(e)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#fff1d8")
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-57, 31, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 85.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)

func _pitch() -> void:
	# World-space mowing bands and fine diffuse grass variation. No texture downloads.
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
varying vec3 p;
float hash(vec2 n) { return fract(sin(dot(n, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 s) {
    vec2 i = floor(s), f = fract(s); f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex(){ p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
    float stripe = smoothstep(0.47, 0.53, fract((p.z + 52.5)/12.0));
    vec3 turf = mix(vec3(0.115,0.305,0.082),vec3(0.155,0.366,0.103),stripe);
    float grain = noise(p.xz*30.0) - 0.5;
    float broad = noise(p.xz*0.62) - 0.5;
    float detail = grain*0.064 + broad*0.024;
    ALBEDO = turf + vec3(detail*0.8,detail,detail*0.42);
    ROUGHNESS = 0.98;
}"""
	var grass := ShaderMaterial.new()
	grass.shader = shader
	_box(Vector3(0, -0.1, 0), Vector3(83, 0.2, 121), grass).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var concrete := _mat(Color("#78847e"))
	_box(Vector3(0,-0.31,0),Vector3(175,0.4,201),concrete)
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
			var flag := _box(flag_base+Vector3(-sx*0.16,1.37,0),Vector3(0.32,0.23,0.025),_mat(Color("#efba35")))
			flag.rotation.y = 0.22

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
	var net := _shadow_mat(Color(0.92,0.95,0.96,0.63))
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
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINES,net)
		for j in range(25):
			var t := float(j)/24.0
			_net_line(im,e.lerp(f,t),g.lerp(h,t))
			_net_line(im,c.lerp(d,t),g.lerp(h,t))
		for k in range(9):
			var t := float(k)/8.0
			_net_line(im,e.lerp(g,t),f.lerp(h,t))
			_net_line(im,a.lerp(c,t),e.lerp(g,t))
			_net_line(im,b.lerp(d,t),f.lerp(h,t))
		for k in range(10):
			var t := float(k)/9.0
			_net_line(im,c.lerp(g,t),d.lerp(h,t))
			_net_line(im,a.lerp(e,t),c.lerp(g,t))
			_net_line(im,b.lerp(f,t),d.lerp(h,t))
		im.surface_end()
		_instance(im,net,Vector3.ZERO)

func _net_line(mesh: ImmediateMesh,a: Vector3,b: Vector3) -> void:
	mesh.surface_add_vertex(a)
	mesh.surface_add_vertex(b)

func _stadium() -> void:
	var structure := _mat(Color("#65747c"))
	var treads := _mat(Color("#a1a8ab"))
	var blue := _mat(Color("#244b6e"))
	var fascia := _mat(Color("#263b46"))
	var steel := _mat(Color("#d1d7d8"))
	var board := _mat(Color("#07594e"))
	var board_alt := _mat(Color("#193449"))
	var crowd_material := _mat(Color.WHITE)
	crowd_material.vertex_color_use_as_albedo = true
	var r := RandomNumberGenerator.new()
	r.seed = 9341
	var crowd_palette: Array[Color] = [
		Color("#2b3841"),Color("#344b64"),Color("#8a9ca4"),Color("#d1d9db"),Color("#315e87"),
		Color("#825448"),Color("#aba07c"),Color("#416e70"),Color("#a1b1ba"),Color("#40515a")
	]
	var seat_mesh := BoxMesh.new()
	seat_mesh.size = Vector3(0.50,0.30,0.46)
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.19
	torso_mesh.height = 0.52
	torso_mesh.radial_segments = 5
	torso_mesh.rings = 2
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.105
	head_mesh.height = 0.21
	head_mesh.radial_segments = 5
	head_mesh.rings = 3
	var person_trans: Array[Transform3D] = []
	var person_colors: Array[Color] = []
	var head_trans: Array[Transform3D] = []
	var head_colors: Array[Color] = []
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
				seat_colors.append(Color("#285575") if row<7 else Color("#3b6684"))
				if r.randf()>0.67:
					continue
				var t := pos+Vector3(0,0.39,0)
				var height := r.randf_range(0.94,1.08)
				var person_basis := basis.scaled(Vector3(height,height,height))
				person_trans.append(Transform3D(person_basis,t))
				person_colors.append(crowd_palette[r.randi_range(0,crowd_palette.size()-1)])
				head_trans.append(Transform3D(person_basis,t+Vector3(0,0.34*height,0)))
				head_colors.append(Color(["#cdaa92","#a77552","#74513b","#dfbfa3","#4e3930"][r.randi_range(0,4)]))
		var back := 14.0
		_box(Vector3(0,8.0,back),Vector3(length,1.2,0.65),blue,stand_root)
		_box(Vector3(0,10.0,back+0.4),Vector3(length,0.5,0.85),fascia,stand_root)
		_box(Vector3(0,11.1,back-2.0),Vector3(length,0.26,5.5),steel,stand_root)
		for c in range(0,int(length),12):
			var x := c-length*0.5
			_box(Vector3(x,9.45,back),Vector3(0.18,3.2,0.32),steel,stand_root)
	_multi(seat_mesh,crowd_material,seat_trans,seat_colors)
	_multi(torso_mesh,crowd_material,person_trans,person_colors)
	_multi(head_mesh,crowd_material,head_trans,head_colors)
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

func _multi(mesh: Mesh, mat: Material, transforms: Array[Transform3D], colors: Array[Color]) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		multi.set_instance_transform(i,transforms[i])
		multi.set_instance_color(i,colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _light_tower(pos: Vector3, mat: Material) -> void:
	var p := Node3D.new()
	p.position = pos
	add_child(p)
	p.rotation.y = atan2(pos.x,pos.z)
	_box(Vector3(0,9,0),Vector3(0.42,18,0.42),mat,p)
	_box(Vector3(0,19,0),Vector3(4.2,2.4,0.48),_dark,p)
	var lamp := _unlit(Color("#f5f8ed"))
	for x in range(6):
		for y in range(3):
			_box(Vector3(-1.65+x*0.66,18.3+y*0.7,-0.26),Vector3(0.5,0.53,0.06),lamp,p)

func _build_player(index: int, team: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Player%d"%index
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	var skin := _skin[(index*5+int(index/3.0))%_skin.size()]
	var hair := _hair[(index*3+1)%_hair.size()]
	var shirt := _shirt[team]
	var shorts := _shorts[team]
	var socks := _socks[team]
	var torso := _instance(_shirt_mesh,shirt,Vector3(0,0.98,0),body)
	_instance(_shorts_mesh,shorts,Vector3(0,0.80,0),body)
	_ellipsoid(Vector3(0,1.52,0),Vector3(0.132,0.13,0.126),skin,body)
	_ellipsoid(Vector3(0,1.67,-0.012),Vector3(0.205,0.252,0.22),skin,body)
	_ellipsoid(Vector3(0,1.745,0.004),Vector3(0.21,0.145,0.225),hair,body)
	_ellipsoid(Vector3(0,1.665,-0.12),Vector3(0.049,0.056,0.05),skin,body)
	# Kit collar and back number.
	_ellipsoid(Vector3(0,1.488,0),Vector3(0.188,0.04,0.15),_white,body)
	var label := Label3D.new()
	label.text = str(index%11+1)
	label.font_size = 96
	label.pixel_size = 0.00195
	label.outline_size = 5
	label.modulate = Color("#f7f8ee")
	label.outline_modulate = Color(0,0,0,0.38)
	label.position = Vector3(0,1.27,0.146)
	label.no_depth_test = false
	body.add_child(label)
	var upper: Array[Node3D] = []
	var lower: Array[Node3D] = []
	var arms: Array[Node3D] = []
	var elbows: Array[Node3D] = []
	var shirt_pieces: Array[MeshInstance3D] = [torso]
	var sock_pieces: Array[MeshInstance3D] = []
	var short_pieces: Array[MeshInstance3D] = []
	short_pieces.append(body.get_child(1) as MeshInstance3D)
	for side in [-1.0,1.0]:
		var sg: float = side
		var hip := Node3D.new()
		hip.position = Vector3(sg*0.105,0.90,0)
		body.add_child(hip)
		upper.append(hip)
		short_pieces.append(_ellipsoid(Vector3(0,-0.10,0),Vector3(0.22,0.34,0.23),shorts,hip))
		_ellipsoid(Vector3(0,-0.26,0),Vector3(0.16,0.18,0.165),skin,hip)
		var knee := Node3D.new()
		knee.position = Vector3(0,-0.39,0)
		hip.add_child(knee)
		lower.append(knee)
		sock_pieces.append(_ellipsoid(Vector3(0,-0.14,0.007),Vector3(0.146,0.34,0.161),socks,knee))
		_ellipsoid(Vector3(0,-0.365,-0.055),Vector3(0.145,0.13,0.30),_boots,knee)
		var shoulder := Node3D.new()
		shoulder.position = Vector3(sg*0.22,1.40,0)
		body.add_child(shoulder)
		arms.append(shoulder)
		shirt_pieces.append(_ellipsoid(Vector3(sg*0.035,-0.07,0),Vector3(0.19,0.23,0.19),shirt,shoulder))
		_ellipsoid(Vector3(sg*0.062,-0.19,0),Vector3(0.104,0.18,0.114),skin,shoulder)
		var elbow := Node3D.new()
		elbow.position = Vector3(sg*0.065,-0.27,0)
		shoulder.add_child(elbow)
		elbows.append(elbow)
		_ellipsoid(Vector3(0,-0.117,0),Vector3(0.105,0.265,0.105),skin,elbow)
	# Fake soft contact shadow stays under the model in mobile low-shadow settings.
	var contact := _instance(_disk_mesh(0.38,24),_shadow_mat(Color(0.005,0.025,0.012,0.24)),Vector3(0,0.022,0),root)
	contact.scale = Vector3(0.82,1,1.3)
	return {"root":root,"body":body,"upper":upper,"lower":lower,"arms":arms,"elbows":elbows,
		"shirt_pieces":shirt_pieces,"sock_pieces":sock_pieces,"short_pieces":short_pieces,"label":label,
		"last":Vector2.ZERO,"gait":float(index)*0.7,"team":team,"index":index,"first":true}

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
	_instance(st.commit(),_dark,Vector3.ZERO,_ball)

func set_team_colors(colors: Array[Color]) -> void:
	if colors.size() != 2:
		return
	team_colors = colors.duplicate()
	if _initialized:
		_resolve_team_colors()

func _resolve_team_colors() -> void:
	if _old_team_colors == team_colors:
		return
	_make_team_mats()
	for model in _players:
		var team: int = model["team"]
		for piece in model["shirt_pieces"]:
			piece.material_override = _shirt[team]
		for piece in model["short_pieces"]:
			piece.material_override = _shorts[team]
		for piece in model["sock_pieces"]:
			piece.material_override = _socks[team]

func sync(match_data, delta: float) -> void:
	if not _initialized:
		build()
	_resolve_team_colors()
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
			for piece in model["shirt_pieces"]:
				piece.material_override = _shirt[team]
			for piece in model["short_pieces"]:
				piece.material_override = _shorts[team]
			for piece in model["sock_pieces"]:
				piece.material_override = _socks[team]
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
		model["gait"] = float(model["gait"])+delta*(2.5+_velocities[i]*1.45)
		var gait: float = model["gait"]
		var body: Node3D = model["body"]
		body.position.y = 0.008+absf(sin(gait*2))*0.024*stride
		body.rotation.x = -0.09*stride
		for j in range(2):
			var offset := j*PI
			var wave := sin(gait+offset)
			var upper: Node3D = model["upper"][j]
			var lower: Node3D = model["lower"][j]
			var arm: Node3D = model["arms"][j]
			var elbow: Node3D = model["elbows"][j]
			upper.rotation.x = 0.07 + wave*stride*0.73
			lower.rotation.x = -0.06-maxf(0,-wave)*stride*1.05
			arm.rotation.x = -wave*stride*0.65
			arm.rotation.z = (1 if j==1 else -1)*(-0.055-0.07*stride)
			elbow.rotation.x = 0.14+0.45*stride+maxf(0,wave)*stride*0.3
		model["last"] = p
	# Roll and spin are visual only. Simulation supplies ground coordinates and vertical lift.
	var ball_pos: Vector2 = match_data.ball_pos
	var ball_height: float = maxf(0.0,match_data.ball_height)
	var movement := ball_pos-_last_ball
	if movement.length_squared()>0.00001 and movement.length()<20:
		var axis := Vector3(movement.y,0,-movement.x).normalized()
		_ball.rotate(axis,movement.length()/0.11)
	_ball.position = Vector3(ball_pos.x,0.115+ball_height,ball_pos.y)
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

func _camera_sync(match_data,delta: float,controlled: bool) -> void:
	# Camera always sits behind the play, so a screen gesture reads as a shot
	# toward goal. Blend toward the next player or ball rather than cutting.
	var focus: Vector2 = match_data.ball_pos
	if controlled:
		var owner: int = match_data.owner
		var owner_p: Vector2 = match_data.players[owner].get("pos",focus)
		focus = owner_p.lerp(focus,0.32)
	var dir := float(match_data.direction(match_data.user_team))
	var desired := Vector3(clampf(focus.x,-38.0,38.0),10.4,clampf(focus.y-dir*15.4,-64.0,64.0))
	var target := Vector3(focus.x*0.89,0.7,clampf(focus.y+dir*15.8,-54.0,54.0))
	# At a corner, a conventional goal-facing camera looks into the stands
	# and cuts off the penalty area. Stay inside the stadium safety margin
	# and look diagonally inwards, behind the corner kicker's facing.
	var at_corner: bool = match_data.phase == "corner"
	if at_corner:
		var side := signf(focus.x)
		var end := signf(focus.y)
		desired = Vector3(side*43.0,13.0,end*59.0)
		target = Vector3(side*24.0,0.5,end*48.5)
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

