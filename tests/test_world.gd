extends SceneTree
## Headless structural and camera checks. No GPU rendering is available headlessly.
const World = preload("res://scripts/world.gd")

class FakeMatch:
	var players: Array = []
	var ball_pos := Vector2.ZERO
	var ball_height := 0.0
	var ball_velocity := Vector2.ZERO
	var duel := {}
	var aerial := ""
	var owner := 0
	var user_team := 0
	var sign_dir := -1.0
	var phase := "playing"
	func direction(_team: int) -> float:
		return sign_dir

func _initialize() -> void:
	var m := FakeMatch.new()
	for i in range(22):
		m.players.append({"pos":Vector2((i%11-5)*3,4*(i%2)),"team":int(i/11.0),"facing":Vector2(0,-1),"number":i%11+1})
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child.call_deferred(viewport)
	await process_frame
	var w = World.new()
	viewport.add_child.call_deferred(w)
	await process_frame
	assert(w.camera != null)
	assert(w._players.size() == 22)
	for i in range(60):
		m.ball_pos += Vector2(0,-0.1)
		m.players[0]["pos"] = m.ball_pos
		w.sync(m,1.0/60.0)
	assert(w._owner_ring.visible)
	assert(w.camera.position.z > m.ball_pos.y)
	var world_ball := Vector3(m.ball_pos.x,0.115,m.ball_pos.y)
	assert(not w.camera.is_position_behind(world_ball))
	assert(w._ball.position.distance_to(world_ball)<0.001)
	assert(w._players[0]["root"].position.distance_to(Vector3(m.ball_pos.x,0,m.ball_pos.y))<0.001)
	w.set_team_colors([Color.RED,Color.PURPLE])
	assert(w.team_colors[0] == Color.RED)
	var dyed: Color = w._players[1]["material"].get_shader_parameter("shirt")
	assert(dyed.r > 0.6 and dyed.g < 0.1 and dyed.b < 0.1)
	assert(w._players[12]["material"].get_shader_parameter("shirt").b > 0.3)
	# Opposite attack direction after halftime, ownership indication disappears during a free ball.
	m.sign_dir=1.0
	m.owner=-1
	m.ball_pos=Vector2(10,15)
	for i in range(180):
		w.sync(m,1.0/60.0)
	assert(not w._owner_ring.visible)
	assert(w.camera.position.z < m.ball_pos.y)
	assert(not w.camera.is_position_behind(Vector3(10,0.115,15)))
	# At all four corner locations, the taker and central penalty area are in the touchable viewport.
	for end in [-1.0,1.0]:
		for side in [-1.0,1.0]:
			m.phase="playing"
			w.sync(m,1.0/60.0)
			m.phase="corner"
			m.sign_dir=end
			m.owner=0
			m.ball_pos=Vector2(side*34.0,end*52.5)
			m.players[0]["pos"]=m.ball_pos
			w.sync(m,1.0/60.0)
			for target in [Vector3(side*34,0.115,end*52.5),Vector3(0,0,end*43.0),Vector3(-side*8,0,end*41.5),Vector3(0,0,end*52.5)]:
				var screen: Vector2 = w.camera.unproject_position(target)
				print("Corner ",side,",",end," target ",target," => ",screen)
				assert(not w.camera.is_position_behind(target))
				assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).has_point(screen))
	# A lateral restart and subsequent normal pass remain in-frame after returning to the default camera.
	for side in [-1.0,1.0]:
		m.phase="throw_in"
		m.sign_dir=-1.0
		m.ball_pos=Vector2(side*34.0,0)
		m.players[0]["pos"]=m.ball_pos
		for i in range(90):
			w.sync(m,1.0/60.0)
		for target in [Vector3(side*34,1.8,0),Vector3(side*18,0,-8)]:
			assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).has_point(w.camera.unproject_position(target)))
		m.phase="playing"
		m.ball_pos=Vector2(side*27.0,-8)
		m.players[0]["pos"]=m.ball_pos
		for i in range(90):
			w.sync(m,1.0/60.0)
		assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).has_point(w.camera.unproject_position(Vector3(side*14,0,-25))))
	# Skinned models: valid weights, clockwise (front-facing) triangles and usable LODs.
	var models: Array[ArrayMesh] = [PlayerModel.body()]
	for face in range(PlayerModel.FACES):
		models.append(PlayerModel.head(face))
	for model in models:
		_check_model(model)
	assert(PlayerModel.body().get_meta("joints").size() == PlayerModel.HIERARCHY.size())
	# Fixed scenery is merged: only a handful of nodes may draw the stadium.
	await process_frame
	assert(w.find_children("*","MeshInstance3D",true,false).size() < 110)
	# Every ambience and quality level applies without errors.
	for ambience in range(Atmosphere.PRESETS.size()):
		w.set_ambience(ambience)
		for level in range(3):
			w.set_quality(level)
			w.sync(m,1.0/60.0)
	# A goal stretches the net towards the stands, then everything returns to rest.
	var net = w._nets[0]
	var rest: PackedVector3Array = net._rest
	w.start_goal({"team":0,"scorer":9,"pos":Vector2(1.0,-52.6),"height":1.0,"velocity":Vector2(0,-26),"vertical":1.0})
	var bulge := 0.0
	for i in range(150):
		w.sync(m,1.0/60.0)
		for k in range(rest.size()):
			assert(net._points[k].is_finite())
			bulge = maxf(bulge,net._points[k].distance_to(rest[k]))
	assert(bulge > 0.15 and bulge < 2.0)
	assert(w._goal_ball.z < -52.5 and w._goal_ball.z > -55.6)
	print("Net bulge %.2f m, ball rests at %s" % [bulge,w._goal_ball])
	w.end_goal()
	assert(net._points == rest and is_equal_approx(w.camera.fov,w.FOV))
	print("WORLD SMOKE PASS: 22 players, camera behind both halves, moving ball, kits, possession and geometry normals")
	quit()

func _check_model(model: ArrayMesh) -> void:
	var arrays := model.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var inverted := 0
	for i in range(0,index.size(),3):
		var face := Plane(points[index[i]],points[index[i+1]],points[index[i+2]]).normal
		if face.dot(normals[index[i]]+normals[index[i+1]]+normals[index[i+2]]) < -0.01:
			inverted += 1
	assert(inverted*3.0/index.size() < 0.03)
	for i in range(0,weights.size(),4):
		assert(absf(weights[i]+weights[i+1]+weights[i+2]+weights[i+3]-1.0) < 0.01)
		assert(bones[i] < PlayerModel.HIERARCHY.size())
	assert(index.size()/3 < 18000 and model.get_aabb().end.y < 1.95)
